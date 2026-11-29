// 逻辑层单元测试：用 URLProtocol 桩模拟后端，不需要真实服务。
import XCTest
@testable import HelloTimeKit

/// 按路径返回预设响应；记录每次请求
final class StubProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: (@Sendable (URLRequest) -> (Int, String))?
    nonisolated(unsafe) static var log: [URLRequest] = []
    static let lock = NSLock()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.withLock { Self.log.append(request) }
        let (status, body) = Self.handler?(request) ?? (500, "{}")
        // 模拟网络耗时，让并发请求真正重叠
        Thread.sleep(forTimeInterval: 0.05)
        let resp = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}

    static func reset() { lock.withLock { log = [] }; handler = nil }
    static func count(_ path: String) -> Int { lock.withLock { log.filter { $0.url?.path == path }.count } }
}

func ok(_ data: String) -> String { #"{"success":true,"data":\#(data),"message":null,"errorCode":null}"# }
let unauthorized = #"{"success":false,"data":null,"message":"未登录","errorCode":"UNAUTHORIZED"}"#
let userJSON = #"{"id":"u1","email":"a@b.c","nickname":"时间旅人","avatarId":"glyph","createdAt":"2026-01-01T00:00:00Z"}"#
let statsJSON = #"{"created":3,"opened":1,"unopened":2,"inPlaza":2,"favoritesReceived":5,"favoritesGiven":1}"#

func makeClient(refresh: String? = "R0") -> (APIClient, MemoryTokenStore) {
    let cfg = URLSessionConfiguration.ephemeral
    cfg.protocolClasses = [StubProtocol.self]
    let store = MemoryTokenStore(refresh.map { PersistedAuth(user: nil, refreshToken: $0) })
    return (APIClient(baseURL: URL(string: "http://stub.local")!, store: store, session: URLSession(configuration: cfg)), store)
}

final class APIClientTests: XCTestCase {
    override func setUp() { StubProtocol.reset() }

    func testUnwrapsEnvelope() async throws {
        StubProtocol.handler = { _ in (200, ok(#"{"status":"ok","service":"hellotime-pro","version":"2.0.0","uptimeSeconds":1,"stack":{"kind":"backend","summary":"s","items":[{"role":"framework","name":"FastAPI","version":"0.1","iconUrl":null}]}}"#)) }
        let (api, _) = makeClient()
        let h = try await api.health()
        XCTAssertEqual(h.version, "2.0.0")
        XCTAssertEqual(h.stack.items.first?.name, "FastAPI")
    }

    func testErrorCarriesStatusAndCode() async {
        StubProtocol.handler = { _ in (404, #"{"success":false,"data":null,"message":"胶囊不存在","errorCode":"NOT_FOUND"}"#) }
        let (api, _) = makeClient(refresh: nil)
        do {
            _ = try await api.capsule(code: "AAAA1111")
            XCTFail("应当抛错")
        } catch let e as ApiError {
            XCTAssertTrue(e.isNotFound)
            XCTAssertEqual(e.code, .notFound)
            XCTAssertEqual(e.message, "胶囊不存在")
        } catch { XCTFail("\(error)") }
    }

    /// 没有 access token、只有 refresh token：先刷新再带新令牌请求
    func testRefreshesWhenAccessTokenMissing() async throws {
        StubProtocol.handler = { req in
            if req.url!.path == "/api/v1/auth/refresh" { return (200, ok(#"{"accessToken":"A1","refreshToken":"R1"}"#)) }
            XCTAssertEqual(req.value(forHTTPHeaderField: "Authorization"), "Bearer A1")
            return (200, ok(statsJSON))
        }
        let (api, store) = makeClient()
        let s = try await api.myStats()
        XCTAssertEqual(s.created, 3)
        XCTAssertEqual(store.load()?.refreshToken, "R1", "轮换后的 refresh token 要持久化")
    }

    /// 并发的多个 401 只刷新一次（单飞），之后全部用新令牌重放成功
    func testConcurrent401sShareOneRefresh() async throws {
        StubProtocol.handler = { req in
            if req.url!.path == "/api/v1/auth/refresh" { return (200, ok(#"{"accessToken":"FRESH","refreshToken":"R2"}"#)) }
            return req.value(forHTTPHeaderField: "Authorization") == "Bearer FRESH" ? (200, ok(statsJSON)) : (401, unauthorized)
        }
        let (api, _) = makeClient()
        // 先让客户端拿到一个「过期」的 access token
        await api.adopt(AuthTokens(accessToken: "STALE", refreshToken: "R0", accessTokenExpiresIn: 900, user: try JSON.decoder.decode(User.self, from: Data(userJSON.utf8))))
        try await withThrowingTaskGroup(of: MyStats.self) { g in
            for _ in 0..<5 { g.addTask { try await api.myStats() } }
            for try await s in g { XCTAssertEqual(s.unopened, 2) }
        }
        let calls = await api.refreshCalls
        XCTAssertEqual(calls, 1, "五个并发 401 只应刷新一次")
        XCTAssertEqual(StubProtocol.count("/api/v1/auth/refresh"), 1)
    }

    /// 刷新失败：清空令牌并通知上层登录态失效
    func testRefreshFailureLosesAuth() async {
        StubProtocol.handler = { req in
            req.url!.path == "/api/v1/auth/refresh"
                ? (401, #"{"success":false,"data":null,"message":"refresh 失效","errorCode":"UNAUTHORIZED"}"#)
                : (401, unauthorized)
        }
        let (api, store) = makeClient()
        let lost = expectation(description: "authLost")
        await api.setAuthLostHandler { lost.fulfill() }
        do { _ = try await api.myStats(); XCTFail("应当抛错") } catch {}
        await fulfillment(of: [lost], timeout: 2)
        XCTAssertNil(store.load())
        let has = await api.hasRefreshToken
        XCTAssertFalse(has)
    }

    /// 匿名接口不带令牌、不触发刷新
    func testPublicEndpointDoesNotRefresh() async throws {
        StubProtocol.handler = { req in
            XCTAssertNil(req.value(forHTTPHeaderField: "Authorization"))
            return (200, ok(#"{"counts":{"all":3,"opened":1,"unopened":2},"farthestOpenAt":"2036-01-01T00:00:00Z","nextOpenAt":null}"#))
        }
        let (api, _) = makeClient()
        let s = try await api.plazaStats()
        XCTAssertEqual(s.counts.all, 3)
        XCTAssertNotNil(s.farthestOpenAt)
        XCTAssertEqual(StubProtocol.count("/api/v1/auth/refresh"), 0)
    }

    func testDeleteAccepts204() async throws {
        StubProtocol.handler = { req in
            req.url!.path == "/api/v1/auth/refresh" ? (200, ok(#"{"accessToken":"A","refreshToken":"R"}"#)) : (204, "")
        }
        let (api, _) = makeClient()
        try await api.deleteMine(id: "c1")
    }
}

// MARK: - 「我的」列表续页

func item(_ i: Int) -> String {
    #"{"id":"c\#(i)","code":"CODE\#(String(format: "%04d", i))","title":"t\#(i)","creator":{"nickname":"n","avatarId":"neo"},"openAt":"2030-01-01T00:00:00Z","createdAt":"2026-01-01T00:00:00Z","inPlaza":true,"favoriteCount":0,"isOpened":false,"favoritedByMe":false,"favoritedAt":null,"contentPreview":null}"#
}

@MainActor
final class MyListTests: XCTestCase {
    override func setUp() { StubProtocol.reset() }

    /// 删掉一条后「加载更多」：按已显示条数推算页码，重读边界页并去重
    func testLoadMoreAfterDeleteContinuesFromActualCount() async {
        // 服务端共 45 条，每页 20
        final class Server: @unchecked Sendable { let lock = NSLock(); var ids = Array(0..<45) }
        let server = Server()
        StubProtocol.handler = { req in
            let serverIDs = server.lock.withLock { server.ids }
            if req.url!.path == "/api/v1/auth/refresh" { return (200, ok(#"{"accessToken":"A","refreshToken":"R"}"#)) }
            if req.httpMethod == "DELETE" { return (204, "") }
            let page = Int(URLComponents(url: req.url!, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "page" }!.value!)!
            let slice = serverIDs.dropFirst((page - 1) * 20).prefix(20)
            return (200, ok(#"{"items":[\#(slice.map(item).joined(separator: ","))],"pagination":{"page":\#(page),"pageSize":20,"total":\#(serverIDs.count),"totalPages":3}}"#))
        }
        let (api, _) = makeClient()
        let list = MyListStore(kind: .created, api: api)
        await list.load()
        XCTAssertEqual(list.items?.count, 20)
        // 删掉第 3 条（服务端也删）
        let victim = list.items![2]
        server.lock.withLock { server.ids.removeAll { "c\($0)" == victim.id } }
        try? await list.delete(victim)
        XCTAssertEqual(list.items?.count, 19)
        XCTAssertEqual(list.total, 44)
        XCTAssertEqual(list.nextPage(), 1, "19 条 → 下一条在第 1 页的第 20 位")
        await list.loadMore()
        XCTAssertEqual(list.items?.count, 20, "重读第 1 页，只补上前移的那一条")
        await list.loadMore()
        XCTAssertEqual(list.items?.count, 40)
        XCTAssertEqual(Set(list.items!.map(\.id)).count, 40, "没有重复")
    }
}

// MARK: - 导出与时间说法

final class ExportAndFmtTests: XCTestCase {
    func testJSONKeepsCapsuleVerbatimAndOrder() throws {
        let raw = Data(ok(#"{"id":"x","code":"ABCD1234","title":"标题\n\"引号\"","openAt":"2030-04-30T08:00:00Z","favoriteCount":3,"isOpened":false,"content":null}"#).utf8)
        let out = String(decoding: try CapsuleExport.json(rawResponse: raw, now: Date(timeIntervalSince1970: 0)), as: UTF8.self)
        XCTAssertTrue(out.hasPrefix("{\n  \"exportedAt\": \"1970-01-01T00:00:00.000Z\",\n  \"exportedBy\": \"SwiftUI\",\n  \"capsule\": {\n    \"id\": \"x\",\n    \"code\": \"ABCD1234\""))
        XCTAssertTrue(out.contains(#""title": "标题\n\"引号\"""#))
        XCTAssertTrue(out.contains(#""openAt": "2030-04-30T08:00:00Z""#), "时间字符串原样保留")
        XCTAssertTrue(out.contains(#""content": null"#))
        XCTAssertTrue(out.hasSuffix("}\n"))
    }

    func testMarkdownTemplate() throws {
        let c = try JSON.decoder.decode(CapsuleDetail.self, from: Data(#"{"id":"x","code":"ABCD1234","title":"T","creator":{"nickname":"小明","avatarId":"neo"},"openAt":"2030-04-30T08:00:00Z","createdAt":"2026-04-30T08:00:00Z","inPlaza":false,"favoriteCount":2,"isOpened":false,"content":null,"favoritedByMe":false}"#.utf8))
        let md = CapsuleExport.markdown(c)
        XCTAssertTrue(md.hasPrefix("# T\n\n- 胶囊码：`ABCD1234`\n- 创建者：小明\n"))
        XCTAssertTrue(md.contains("- 状态：未开启\n- 公开到广场：否\n- 收藏数：2\n\n---\n\n（未到开启时间，正文尚未解封。）\n"))
        XCTAssertTrue(md.contains("> 由 HelloTime Pro · SwiftUI 原生端导出于 "))
    }

    func testMarkdownKeepsRawISO() throws {
        let raw = Data(ok(#"{"id":"x","code":"ABCD1234","title":"T","creator":{"nickname":"n","avatarId":"neo"},"openAt":"2030-04-30T08:00:00.505000Z","createdAt":"2026-04-30T08:00:00Z","inPlaza":true,"favoriteCount":0,"isOpened":false,"content":null,"favoritedByMe":false}"#).utf8)
        let md = try CapsuleExport.markdown(rawResponse: raw)
        XCTAssertTrue(md.contains("（2030-04-30T08:00:00.505000Z）"))
        XCTAssertTrue(md.contains("（2026-04-30T08:00:00Z）"))
    }

    func testCodeNormalizeAndClipboard() {
        XCTAssertEqual(CapsuleExport.normalize("ab-cd 12_34xyz"), "ABCD1234")
        XCTAssertEqual(CapsuleExport.code(fromClipboard: "  abcd1234 \n"), "ABCD1234")
        XCTAssertEqual(CapsuleExport.code(fromClipboard: "http://localhost:7174/capsules/PLAZA430?x=1"), "PLAZA430")
        XCTAssertNil(CapsuleExport.code(fromClipboard: "hello world"))
    }

    func testSpanPhrases() {
        XCTAssertEqual(Fmt.span(20), "不到 1 分钟")
        XCTAssertEqual(Fmt.span(5 * 60), "5 分钟")
        XCTAssertEqual(Fmt.span(2 * 3600 + 15 * 60), "2 小时 15 分")
        XCTAssertEqual(Fmt.span(12 * 86400), "12 天")
        XCTAssertEqual(Fmt.span(365.25 * 86400 * 2), "2 年")
    }

    func testAddCalendarYearsClampsFeb29() {
        var c = DateComponents(); c.year = 2028; c.month = 2; c.day = 29; c.hour = 9
        let d = Calendar(identifier: .gregorian).date(from: c)!
        let r = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: Fmt.addCalendarYears(d, 1))
        XCTAssertEqual([r.year, r.month, r.day], [2029, 2, 28])
    }

    func testValidators() {
        XCTAssertTrue(Validate.email("a@b.co"))
        XCTAssertFalse(Validate.email("a@b"))
        XCTAssertTrue(Validate.nickname("时间旅人"))
        XCTAssertFalse(Validate.nickname("a"))
        XCTAssertFalse(Validate.nickname("有 空格"))
        XCTAssertTrue(Validate.password("abc12345"))
        XCTAssertFalse(Validate.password("abcdefgh"))
    }
}
