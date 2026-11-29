// ============================================================
// 应用级状态：导航（侧栏 + 详情栈）、需要登录的拦截、弹层、轻提示、导出预填。
// 菜单命令、托盘、通知点击都经由 AppModel.shared 进来，所以它是单例。
// ============================================================

import SwiftUI
import AppKit
import HelloTimeKit

enum Page: String, Hashable, CaseIterable {
    case home, plaza, create, open, about, mine, favs, settings

    var title: String {
        switch self {
        case .home: "首页"
        case .plaza: "胶囊广场"
        case .create: "写一枚"
        case .open: "开启胶囊"
        case .about: "关于"
        case .mine: "我创建的"
        case .favs: "我收藏的"
        case .settings: "账号设置"
        }
    }
    var symbol: String {
        switch self {
        case .home: "house"
        case .plaza: "square.grid.2x2"
        case .create: "pencil.line"
        case .open: "key"
        case .about: "info.circle"
        case .mine: "capsule.portrait"
        case .favs: "heart"
        case .settings: "slider.horizontal.3"
        }
    }
    var needsLogin: Bool { [.create, .mine, .favs, .settings].contains(self) }
}

/// 详情页路由：play = 进入时播放开启动画（通知点开、刚输码开启的已开启胶囊）
struct CapsuleRoute: Hashable {
    let code: String
    var play = false
}

enum Sheet: String, Identifiable {
    case login, register, export
    var id: String { rawValue }
}

struct LoginPrompt: Identifiable {
    let id = UUID()
    let title: String
    let text: String
    var then: Page? = nil
}

@MainActor @Observable
final class AppModel {
    static let shared = AppModel()

    let api: APIClient
    let session: Session
    let plaza: PlazaStore
    let health: HealthMonitor
    let create: CreateModel
    let myStats: MyStatsStore
    let notifier: Notifier
    let tokenStorage: String

    var section: Page? = .home {
        didSet { if section != oldValue { path = [] } }
    }
    var path: [CapsuleRoute] = []
    var sheet: Sheet?
    var loginPrompt: LoginPrompt?
    var toast: String?
    /// 登录成功后要去的地方
    var afterLogin: Page?
    /// 刚封存的回执（导出预填用）
    var lastReceiptCode: String?
    /// 当前打开的详情页（导出预填、通知判断用）
    var viewingCode: String?
    /// 每次「导出胶囊」打开时递增，导出窗重新预填
    var exportRequest = 0

    private init() {
        let base = ProcessInfo.processInfo.environment["HT_API_BASE"].flatMap(URL.init(string:))
            ?? (Bundle.main.object(forInfoDictionaryKey: "HTAPIBase") as? String).flatMap(URL.init(string:))
            ?? URL(string: "http://127.0.0.1:9080")!
        let (store, label) = TokenStores.preferred(bundleID: Bundle.main.bundleIdentifier ?? "pro.hellotime.swiftui")
        tokenStorage = label
        api = APIClient(baseURL: base, store: store)
        session = Session(api: api, store: store)
        plaza = PlazaStore(api: api)
        health = HealthMonitor(api: api)
        create = CreateModel(api: api)
        myStats = MyStatsStore(api: api)
        notifier = Notifier()

        session.onUserChange.append { [weak self] old, new in
            guard let self else { return }
            if old != nil { self.create.reset() }   // 草稿属于写它的人
            self.myStats.clear()
            Task {
                await self.plaza.refreshAll()       // favoritedByMe 随登录态变
                if new == nil {
                    self.notifier.cancelAll()
                    if self.section?.needsLogin == true { self.section = .home }
                } else {
                    await self.notifier.sync(api: self.api)
                }
            }
        }
    }

    // MARK: 导航

    func go(_ s: Page) {
        if s.needsLogin, !session.isLoggedIn {
            if s == .create {
                loginPrompt = LoginPrompt(title: "登录后才能写胶囊", text: "胶囊会存在你的账号下：之后在「我的」里随时能找到它、复制胶囊码，或者删除它。", then: .create)
            } else {
                afterLogin = s
                sheet = .login
            }
            return
        }
        section = s
        bringToFront()
    }

    func openCapsule(_ code: String, play: Bool = false) {
        if section == nil { section = .open }
        path.append(CapsuleRoute(code: code, play: play))
        bringToFront()
    }

    func loginSucceeded() {
        sheet = nil
        if let s = afterLogin { afterLogin = nil; section = s }
    }

    func requestExport() {
        exportRequest += 1
        sheet = .export
        bringToFront()
    }

    func bringToFront() {
        NSApp.activate()
        if let w = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix("main") == true || $0.isMainWindow }) {
            w.makeKeyAndOrderFront(nil)
        }
    }

    // MARK: 轻提示 / 复制

    private var toastTask: Task<Void, Never>?
    func say(_ text: String) {
        toastTask?.cancel()
        withAnimation(.snappy) { toast = text }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) { toast = nil }
        }
    }

    func copy(code: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
        say("已复制胶囊码 \(code)")
    }

    // MARK: 本机设置（只存在本机）

    var notifyEnabled: Bool = UserDefaults.standard.object(forKey: "notifyEnabled") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(notifyEnabled, forKey: "notifyEnabled")
            Task { notifyEnabled ? await notifier.sync(api: api) : notifier.cancelAll() }
        }
    }
    /// 侧栏收起成图标窄条（不完全隐藏）
    var sidebarRail: Bool = UserDefaults.standard.bool(forKey: "sidebarRail") {
        didSet {
            UserDefaults.standard.set(sidebarRail, forKey: "sidebarRail")
        }
    }
    var showTray: Bool = UserDefaults.standard.object(forKey: "showTray") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showTray, forKey: "showTray") }
    }
    var appearance: String = UserDefaults.standard.string(forKey: "appearance") ?? "system" {
        didSet { UserDefaults.standard.set(appearance, forKey: "appearance") }
    }
    var colorScheme: ColorScheme? {
        switch appearance {
        case "light": .light
        case "dark": .dark
        default: nil
        }
    }
    func toggleAppearance(current: ColorScheme) {
        appearance = current == .dark ? "light" : "dark"
    }

    // MARK: 托盘里的「即将开启」

    private(set) var upcoming: [CapsuleListItem] = []
    func refreshUpcoming() async {
        guard session.isLoggedIn else { upcoming = []; return }
        async let mine = try? api.myCapsules(page: 1, pageSize: 20)
        async let favs = try? api.myFavorites(page: 1, pageSize: 20)
        let all = ((await mine)?.items ?? []) + ((await favs)?.items ?? [])
        var seen = Set<String>()
        upcoming = all.filter { !$0.isOpened && $0.openAt > .now && seen.insert($0.id).inserted }
            .sorted { $0.openAt < $1.openAt }
            .prefix(4).map { $0 }
    }
}
