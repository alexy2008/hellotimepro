// ============================================================
// API 客户端：拼 URL、解信封、带令牌、401 时单飞刷新并重放。
// 对照 frontends/react-ts/src/api/client.ts：
// - React 用模块级 `refreshing: Promise | null` 做单飞；这里用 actor 隔离 + 一个共享的 Task，
//   并发的多个 401 都 await 同一个刷新任务，只打一次 /auth/refresh。
// - access token 只在内存；refresh token 与用户信息交给 TokenStore（app 里是钥匙串）。
// ============================================================

import Foundation

/// 持久化的登录态：与 Web 的 localStorage「hellotime.auth」同形
public struct PersistedAuth: Codable, Sendable, Equatable {
    public var user: User?
    public var refreshToken: String?
    public init(user: User?, refreshToken: String?) {
        self.user = user
        self.refreshToken = refreshToken
    }
}

public protocol TokenStore: Sendable {
    func load() -> PersistedAuth?
    func save(_ auth: PersistedAuth)
    func clear()
}

/// 测试与预览用：只放内存
public final class MemoryTokenStore: TokenStore, @unchecked Sendable {
    private let lock = NSLock()
    private var value: PersistedAuth?
    public init(_ value: PersistedAuth? = nil) { self.value = value }
    public func load() -> PersistedAuth? { lock.withLock { value } }
    public func save(_ auth: PersistedAuth) { lock.withLock { value = auth } }
    public func clear() { lock.withLock { value = nil } }
}

public actor APIClient {
    public nonisolated let baseURL: URL
    private let session: URLSession
    private let store: TokenStore

    private var accessToken: String?
    private var refreshToken: String?
    private var refreshTask: Task<String?, Never>?
    private var onAuthLost: (@Sendable () async -> Void)?

    /// 实际发出的 /auth/refresh 次数（单测用来验证单飞）
    public private(set) var refreshCalls = 0

    public init(baseURL: URL, store: TokenStore, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.store = store
        self.session = session
        self.refreshToken = store.load()?.refreshToken
    }

    /// 刷新失败（refresh token 失效）时通知上层清掉登录态
    public func setAuthLostHandler(_ h: @escaping @Sendable () async -> Void) { onAuthLost = h }

    public var hasRefreshToken: Bool { refreshToken != nil }

    // MARK: - 令牌

    public func adopt(_ t: AuthTokens) {
        accessToken = t.accessToken
        refreshToken = t.refreshToken
        store.save(PersistedAuth(user: t.user, refreshToken: t.refreshToken))
    }

    public func rememberUser(_ u: User) {
        store.save(PersistedAuth(user: u, refreshToken: refreshToken))
    }

    public func forget() {
        accessToken = nil
        refreshToken = nil
        store.clear()
    }

    private func lose() async {
        forget()
        await onAuthLost?()
    }

    /// 单飞刷新：已有刷新在跑就等同一个
    private func refresh() async -> String? {
        if let t = refreshTask { return await t.value }
        guard let rt = refreshToken else { return nil }
        let task = Task<String?, Never> { [weak self] in
            guard let self else { return nil }
            return await self.performRefresh(rt)
        }
        refreshTask = task
        let v = await task.value
        refreshTask = nil
        return v
    }

    private func performRefresh(_ rt: String) async -> String? {
        refreshCalls += 1
        do {
            let t: RefreshedTokens = try await raw("POST", "/api/v1/auth/refresh", body: ["refreshToken": rt], token: nil)
            accessToken = t.accessToken
            refreshToken = t.refreshToken
            let user = store.load()?.user
            store.save(PersistedAuth(user: user, refreshToken: t.refreshToken))
            return t.accessToken
        } catch {
            await lose()
            return nil
        }
    }

    // MARK: - 请求

    private func makeRequest(_ method: String, _ path: String, query: [URLQueryItem], body: (any Encodable & Sendable)?, token: String?) throws -> URLRequest {
        var comps = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { comps.queryItems = query }
        var req = URLRequest(url: comps.url!)
        req.httpMethod = method
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            req.httpBody = try JSON.encoder.encode(body)
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return req
    }

    /// 发一次请求、解信封；不做刷新
    private func raw<T: Decodable>(_ method: String, _ path: String, query: [URLQueryItem] = [], body: (any Encodable & Sendable)? = nil, token: String?) async throws -> T {
        let (data, status) = try await fetch(makeRequest(method, path, query: query, body: body, token: token))
        return try unwrap(data, status)
    }

    private func fetch(_ req: URLRequest) async throws -> (Data, Int) {
        do {
            let (data, resp) = try await session.data(for: req)
            return (data, (resp as? HTTPURLResponse)?.statusCode ?? 0)
        } catch {
            throw ApiError.network
        }
    }

    private func unwrap<T: Decodable>(_ data: Data, _ status: Int) throws -> T {
        if status == 204 || (data.isEmpty && (200..<300).contains(status)), let e = Empty() as? T { return e }
        let env: Envelope<T>
        do {
            env = try JSON.decoder.decode(Envelope<T>.self, from: data)
        } catch {
            // 成功但 data 为 null 的接口（如登出）按 Empty 处理
            if (200..<300).contains(status), let e = Empty() as? T { return e }
            throw ApiError(status: status, code: .internalError, message: "响应解析失败")
        }
        guard (200..<300).contains(status), env.success else {
            throw ApiError(status: status, code: env.errorCode.flatMap(ErrorCode.init(rawValue:)),
                           message: env.message ?? "请求失败", details: env.details ?? [])
        }
        if let d = env.data { return d }
        if let e = Empty() as? T { return e }
        throw ApiError(status: status, code: .internalError, message: "响应缺少数据")
    }

    /// 业务请求：auth 时带令牌；没有 access token 先刷新；401 + UNAUTHORIZED 刷新后重放一次
    func send<T: Decodable>(_ method: String, _ path: String, query: [URLQueryItem] = [], body: (any Encodable & Sendable)? = nil, auth: Bool = true) async throws -> T {
        var token: String? = nil
        if auth {
            if let a = accessToken { token = a } else if refreshToken != nil { token = await refresh() }
        }
        let (data, status) = try await fetch(makeRequest(method, path, query: query, body: body, token: token))
        do {
            return try unwrap(data, status)
        } catch let e as ApiError where e.status == 401 && e.code == .unauthorized && auth && refreshToken != nil {
            // 令牌在别处已被刷新过（并发请求先回来的那个），直接用新令牌重放
            let fresh: String?
            if let cur = accessToken, cur != token { fresh = cur } else {
                accessToken = nil
                fresh = await refresh()
            }
            guard let fresh else { throw e }
            let (d2, s2) = try await fetch(makeRequest(method, path, query: query, body: body, token: fresh))
            return try unwrap(d2, s2)
        }
    }

    /// 取原始响应（导出 JSON 时把 data 原样写进文件）
    func sendRaw(_ path: String) async throws -> Data {
        let token = accessToken
        let (data, status) = try await fetch(makeRequest("GET", path, query: [], body: nil, token: token))
        guard (200..<300).contains(status) else {
            let env = try? JSON.decoder.decode(Envelope<Empty>.self, from: data)
            throw ApiError(status: status, code: env?.errorCode.flatMap(ErrorCode.init(rawValue:)), message: env?.message ?? "请求失败")
        }
        return data
    }
}

// MARK: - 端点

private func q(_ pairs: [(String, String?)]) -> [URLQueryItem] {
    pairs.compactMap { k, v in v.map { URLQueryItem(name: k, value: $0) } }
}

public extension APIClient {
    func health() async throws -> HealthData { try await send("GET", "/api/v1/health", auth: false) }
    func avatars() async throws -> [Avatar] { try await send("GET", "/api/v1/avatars", auth: false) }

    func suggest(title: String?) async throws -> CapsuleSuggestion {
        struct B: Encodable, Sendable { let title: String?; let locale: String }
        return try await send("POST", "/api/v1/capsule-suggestion", body: B(title: title, locale: "zh-CN"), auth: false)
    }

    func recommendations(count: Int = 4) async throws -> CapsuleRecommendationList {
        try await send("GET", "/api/v1/capsule-recommendations", query: q([("count", String(count))]), auth: false)
    }

    // 鉴权
    func register(email: String, password: String, nickname: String, avatarId: String) async throws -> AuthTokens {
        try await send("POST", "/api/v1/auth/register",
                       body: ["email": email, "password": password, "nickname": nickname, "avatarId": avatarId], auth: false)
    }
    func login(email: String, password: String) async throws -> AuthTokens {
        try await send("POST", "/api/v1/auth/login", body: ["email": email, "password": password], auth: false)
    }
    func logout(refreshToken rt: String?) async {
        let body: [String: String] = rt.map { ["refreshToken": $0] } ?? [:]
        let _: Empty? = try? await send("POST", "/api/v1/auth/logout", body: body, auth: false)
    }
    var currentRefreshToken: String? { get async { refreshToken } }

    // 当前用户
    func me() async throws -> User { try await send("GET", "/api/v1/me") }
    func updateProfile(nickname: String?, avatarId: String?) async throws -> User {
        struct B: Encodable, Sendable { let nickname: String?; let avatarId: String? }
        return try await send("PATCH", "/api/v1/me", body: B(nickname: nickname, avatarId: avatarId))
    }
    func changePassword(current: String, new: String) async throws {
        let _: Empty = try await send("POST", "/api/v1/me/password", body: ["currentPassword": current, "newPassword": new])
    }
    func myStats() async throws -> MyStats { try await send("GET", "/api/v1/me/stats") }

    // 胶囊
    func create(title: String, content: String, openAt: Date, inPlaza: Bool) async throws -> CapsuleDetail {
        struct B: Encodable, Sendable { let title: String; let content: String; let openAt: String; let inPlaza: Bool }
        return try await send("POST", "/api/v1/capsules", body: B(title: title, content: content, openAt: JSON.iso(openAt), inPlaza: inPlaza))
    }
    func capsule(code: String) async throws -> CapsuleDetail {
        try await send("GET", "/api/v1/capsules/\(code)")
    }
    /// 导出用：原始响应体
    func capsuleRawResponse(code: String) async throws -> Data { try await sendRaw("/api/v1/capsules/\(code)") }

    // 广场
    func plaza(sort: PlazaSort, filter: PlazaFilter, q text: String?, page: Int, pageSize: Int) async throws -> PaginatedCapsules {
        try await send("GET", "/api/v1/plaza/capsules", query: q([
            ("sort", sort.rawValue), ("filter", filter.rawValue), ("q", text),
            ("page", String(page)), ("pageSize", String(pageSize)),
        ]))
    }
    func plazaStats(q text: String? = nil) async throws -> PlazaStats {
        try await send("GET", "/api/v1/plaza/stats", query: q([("q", text)]), auth: false)
    }

    // 我创建的 / 我收藏的
    func myCapsules(page: Int, pageSize: Int) async throws -> PaginatedCapsules {
        try await send("GET", "/api/v1/me/capsules", query: q([("page", String(page)), ("pageSize", String(pageSize))]))
    }
    func deleteMine(id: String) async throws {
        let _: Empty = try await send("DELETE", "/api/v1/me/capsules/\(id)")
    }
    func myFavorites(page: Int, pageSize: Int) async throws -> PaginatedCapsules {
        try await send("GET", "/api/v1/me/favorites", query: q([("page", String(page)), ("pageSize", String(pageSize))]))
    }
    func favorite(id: String) async throws -> FavoriteResult {
        try await send("POST", "/api/v1/me/favorites", body: ["capsuleId": id])
    }
    func unfavorite(id: String) async throws {
        let _: Empty = try await send("DELETE", "/api/v1/me/favorites/\(id)")
    }
}
