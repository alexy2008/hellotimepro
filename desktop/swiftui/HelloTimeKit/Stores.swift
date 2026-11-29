// ============================================================
// 状态层（Observation 框架）：对照 react-ts 的 zustand stores 与 hooks。
// - Session      ← stores/auth.ts
// - PlazaStore   ← stores/plaza.ts + hooks/usePlazaHome.ts
// - MyListStore  ← hooks/useAccount.tsx 的 useMyList（加载更多、从实际条数续页）
// - CapsuleLoader← hooks/useCapsule.ts（倒数归零后等服务端确认开启）
// - HealthMonitor← components/shared.tsx 的 useHealth
// 都是 @MainActor：界面直接读，网络在 APIClient actor 上跑。
// ============================================================

import Foundation
import Observation

// MARK: - 登录态

@MainActor @Observable
public final class Session {
    public private(set) var user: User?
    public let api: APIClient
    /// 用户换了（登录 / 登出 / 失效）：(旧, 新)。通知登记、草稿清空等挂在这里
    @ObservationIgnored public var onUserChange: [(User?, User?) -> Void] = []

    public init(api: APIClient, store: TokenStore) {
        self.api = api
        user = store.load()?.user
        Task { [weak self] in
            await api.setAuthLostHandler { [weak self] in
                await MainActor.run { self?.setUser(nil) }
            }
        }
    }

    public var isLoggedIn: Bool { user != nil }

    private func setUser(_ u: User?) {
        let old = user
        user = u
        if old?.id != u?.id { onUserChange.forEach { $0(old, u) } }
    }

    public func login(email: String, password: String) async throws {
        let t = try await api.login(email: email, password: password)
        await api.adopt(t)
        setUser(t.user)
    }

    public func register(email: String, password: String, nickname: String, avatarId: String) async throws {
        let t = try await api.register(email: email, password: password, nickname: nickname, avatarId: avatarId)
        await api.adopt(t)
        setUser(t.user)
    }

    public func logout(callServer: Bool = true) async {
        let rt = await api.currentRefreshToken
        await api.forget()
        setUser(nil)
        if callServer { await api.logout(refreshToken: rt) }
    }

    /// 改完资料后取最新的自己
    public func refreshMe() async {
        guard let u = try? await api.me() else { return }
        await api.rememberUser(u)
        let old = user
        user = u
        if old?.id != u.id { onUserChange.forEach { $0(old, u) } }
    }
}

// MARK: - 表单校验（文案与 react-ts 一致）

public enum Validate {
    public static func email(_ v: String) -> Bool {
        v.trimmingCharacters(in: .whitespaces).wholeMatch(of: /[^\s@]+@[^\s@]+\.[^\s@]+/) != nil
    }
    public static func nickname(_ v: String) -> Bool {
        let t = v.trimmingCharacters(in: .whitespaces)
        let n = t.count
        return (2...20).contains(n) && t.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
    }
    public static func password(_ v: String) -> Bool {
        v.count >= 8 && v.contains(where: { $0.isASCII && $0.isLetter }) && v.contains(where: { $0.isNumber })
    }
    public static let nicknameMsg = "昵称需为 2–20 个字符：字母、数字、下划线或连字符"
    public static let passwordMsg = "密码至少 8 位，且同时包含字母和数字"

    /// 后端的字段错误（422 details / 409）映射到表单字段；没有字段时落到 "form"
    public static func fieldErrors(_ e: Error) -> [String: String] {
        guard let a = e as? ApiError else { return ["form": "网络异常，请稍后再试"] }
        var out: [String: String] = [:]
        for d in a.details { out[d.field] = d.message }
        if out.isEmpty { out["form"] = a.isNetwork ? ApiError.network.message : a.message }
        return out
    }
}

// MARK: - 广场

@MainActor @Observable
public final class PlazaStore {
    public private(set) var sort: PlazaSort = .new
    public private(set) var filter: PlazaFilter = .all
    public private(set) var q = ""
    public private(set) var page = 1
    public let pageSize = 9

    public private(set) var items: [CapsuleListItem] = []
    public private(set) var pagination: Pagination?
    public private(set) var loading = false
    public private(set) var error: String?
    /// 筛选标签上的数量（随搜索词变化）
    public private(set) var counts: PlazaCounts?
    /// 首页概览（不带 q）
    public private(set) var overview: PlazaStats?
    /// 「广场上最受期待的一枚」：最热的未开启胶囊
    public private(set) var featured: CapsuleListItem?
    /// 首页「广场上的新胶囊」：最新 3 枚
    public private(set) var latest: [CapsuleListItem] = []

    private let api: APIClient
    @ObservationIgnored private var listSeq = 0
    @ObservationIgnored private var countSeq = 0

    public init(api: APIClient) { self.api = api }

    public func setSort(_ s: PlazaSort) { sort = s; page = 1; Task { await fetch() } }
    public func setFilter(_ f: PlazaFilter) { filter = f; page = 1; Task { await fetch() } }
    public func setQ(_ text: String) {
        guard text != q else { return }
        q = text; page = 1
        Task { await fetch() }
        Task { await fetchCounts() }
    }
    public func setPage(_ p: Int) { page = p; Task { await fetch() } }

    /// 热度榜前三（只在最热、第一页、没有搜索词时标出）
    public func rank(of index: Int) -> Int {
        sort == .hot && page == 1 && q.trimmingCharacters(in: .whitespaces).isEmpty && index < 3 ? index + 1 : 0
    }

    public func fetch() async {
        listSeq += 1
        let my = listSeq
        loading = true
        error = nil
        let text = q.trimmingCharacters(in: .whitespaces)
        do {
            let r = try await api.plaza(sort: sort, filter: filter, q: text.isEmpty ? nil : text, page: page, pageSize: pageSize)
            guard my == listSeq else { return }
            items = r.items
            pagination = r.pagination
            loading = false
        } catch {
            guard my == listSeq else { return }
            loading = false
            self.error = (error as? ApiError)?.message ?? "加载失败"
        }
    }

    private func fetchCounts() async {
        countSeq += 1
        let my = countSeq
        let text = q.trimmingCharacters(in: .whitespaces)
        if let s = try? await api.plazaStats(q: text.isEmpty ? nil : text), my == countSeq { counts = s.counts }
    }

    /// 进入页面、登录态变化、有胶囊到点时：列表、数量、概览、精选、最新一起刷新
    public func refreshAll() async {
        async let a: Void = fetch()
        async let b: Void = fetchCounts()
        async let c = try? api.plazaStats()
        async let d = try? api.plaza(sort: .hot, filter: .unopened, q: nil, page: 1, pageSize: 1)
        async let e = try? api.plaza(sort: .new, filter: .all, q: nil, page: 1, pageSize: 3)
        _ = await (a, b)
        if let s = await c { overview = s }
        if let f = await d { featured = f.items.first }
        if let l = await e { latest = l.items }
    }

    /// 页面上有胶囊过了开启时刻（卡片当场「启封」）
    public func hasDue(now: Date = .now) -> Bool {
        (items + latest + (featured.map { [$0] } ?? [])).contains { !$0.isOpened && $0.openAt <= now }
    }

    public func patchFavorited(id: String, favorited: Bool, count: Int) {
        func patch(_ it: inout CapsuleListItem) {
            if it.id == id { it.favoritedByMe = favorited; it.favoriteCount = count }
        }
        for i in items.indices { patch(&items[i]) }
        for i in latest.indices { patch(&latest[i]) }
        if var f = featured { patch(&f); featured = f }
    }
}

// MARK: - 我创建的 / 我收藏的

@MainActor @Observable
public final class MyListStore {
    public enum Kind: Sendable { case created, favorites }
    public let kind: Kind
    public static let pageSize = 20

    public private(set) var items: [CapsuleListItem]?
    public private(set) var total = 0
    public private(set) var error = false
    public private(set) var moreBusy = false
    private var seq = 0
    private let api: APIClient

    public init(kind: Kind, api: APIClient) {
        self.kind = kind
        self.api = api
    }

    public var hasMore: Bool { (items?.count ?? 0) < total }

    private func fetchPage(_ n: Int) async throws -> PaginatedCapsules {
        switch kind {
        case .created: try await api.myCapsules(page: n, pageSize: Self.pageSize)
        case .favorites: try await api.myFavorites(page: n, pageSize: Self.pageSize)
        }
    }

    public func load() async {
        seq += 1
        let my = seq
        do {
            let r = try await fetchPage(1)
            guard my == seq else { return }
            items = r.items
            total = r.pagination.total
            error = false
        } catch {
            if my == seq { self.error = true }
        }
    }

    /// 下一页从已显示的条数推算：删掉几条后，边界页会重读，补上前移的记录（去重）
    public func nextPage() -> Int { (items?.count ?? 0) / Self.pageSize + 1 }

    public func loadMore() async {
        guard !moreBusy else { return }
        let my = seq
        moreBusy = true
        defer { if my == seq { moreBusy = false } }
        do {
            let r = try await fetchPage(nextPage())
            guard my == seq else { return }
            let have = Set((items ?? []).map(\.id))
            items = (items ?? []) + r.items.filter { !have.contains($0.id) }
            total = r.pagination.total
        } catch {}
    }

    /// 本地拿掉一条（删除成功 / 取消收藏后）
    public func drop(_ id: String) {
        seq += 1
        moreBusy = false
        items = (items ?? []).filter { $0.id != id }
        total = max(0, total - 1)
        // 当前页删空但后面还有：重新载入
        if items?.isEmpty == true, total > 0 { Task { await load() } }
    }

    public func delete(_ c: CapsuleListItem) async throws {
        try await api.deleteMine(id: c.id)
        drop(c.id)
    }

    public func unfavorite(_ c: CapsuleListItem) async throws {
        try await api.unfavorite(id: c.id)
        drop(c.id)
    }
}

// MARK: - 「我的」页头统计

@MainActor @Observable
public final class MyStatsStore {
    public private(set) var stats: MyStats?
    private let api: APIClient
    public init(api: APIClient) { self.api = api }
    public func refresh() async { if let s = try? await api.myStats() { stats = s } }
    public func clear() { stats = nil }
}

// MARK: - 单枚胶囊

@MainActor @Observable
public final class CapsuleLoader {
    public enum Status: Equatable, Sendable { case loading, ok, missing, error }
    public let code: String
    public private(set) var capsule: CapsuleDetail?
    public private(set) var status: Status = .loading
    private let api: APIClient
    private var gen = 0

    public init(code: String, api: APIClient) {
        self.code = code
        self.api = api
    }

    public func load() async {
        gen += 1
        let my = gen
        do {
            let d = try await api.capsule(code: code)
            guard my == gen else { return }
            capsule = d
            status = .ok
        } catch {
            guard my == gen else { return }
            status = (error as? ApiError)?.isNotFound == true ? .missing : .error
        }
    }

    public func set(_ c: CapsuleDetail) { capsule = c }

    /// 倒数归零后取正文：以服务端 isOpened 为准，本机时钟快几秒时隔 1s、2s…最多 5s 再问；
    /// 任务取消（离开页面）或 404（已被删除）时返回 nil
    public func awaitOpened() async -> CapsuleDetail? {
        var i = 0
        while !Task.isCancelled {
            do {
                let d = try await api.capsule(code: code)
                if Task.isCancelled { return nil }
                if d.isOpened { capsule = d; return d }
            } catch let e as ApiError where e.isNotFound {
                status = .missing
                return nil
            } catch {}
            i += 1
            try? await Task.sleep(for: .seconds(min(i, 5)))
        }
        return nil
    }
}

// MARK: - 后端连接

@MainActor @Observable
public final class HealthMonitor {
    public private(set) var health: HealthData?
    /// nil = 还没探过
    public private(set) var online: Bool?
    private let api: APIClient
    public init(api: APIClient) { self.api = api }

    public func check() async {
        do {
            health = try await api.health()
            online = true
        } catch {
            online = false
        }
    }

    /// 后端名：stack 里 role=framework 的那一项
    public var backendName: String? {
        health?.stack.items.first(where: { $0.role == "framework" })?.name ?? health?.stack.items.first?.name
    }
}
