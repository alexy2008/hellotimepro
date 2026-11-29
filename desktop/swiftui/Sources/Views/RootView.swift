// ============================================================
// 主窗口：侧栏是浮在窗口里的 Liquid Glass 面板（自己排版，见 body 里的说明）；
// 收起时不完全隐藏，而是缩成一条图标窄条（悬停浮出名称）。
// 详情区是一个 NavigationStack（胶囊详情从任何页面压栈进来），背后是流动的网格渐变。
// ============================================================

import SwiftUI
import AppKit
import HelloTimeKit

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        @Bindable var model = model
        // 自己排版，不用 NavigationSplitView：系统分栏给侧栏设了 140pt 的最小宽度，缩不成图标窄条；
        // 压栈的详情页也会被它提到自己的详情列里。这里侧栏是一块浮在窗口里的玻璃面板，宽度在 236 / 72 之间动画切换。
        HStack(spacing: 0) {
            Group {
                if model.sidebarRail { SidebarRail().transition(.opacity) } else { Sidebar().transition(.opacity) }
            }
            .frame(width: model.sidebarRail ? 72 : 236)
            .frame(maxHeight: .infinity)
            .padding(.top, 34)   // 让出左上角的红绿灯
            .glassEffect(.regular, in: .rect(cornerRadius: 18))
            .padding(8)
            .ignoresSafeArea(.container, edges: .top)
            NavigationStack(path: $model.path) {
                page(model.section ?? .home)
                    .railToggle()
                    .navigationDestination(for: CapsuleRoute.self) { r in
                        DetailView(route: r).id(r).railToggle()
                    }
            }
        }
        .background { MeshBackground() }
        .overlayPreferenceValue(RailHoverKey.self) { items in
            GeometryReader { g in
                if let h = items.first {
                    let r = g[h.anchor]
                    Text(h.label)
                        .font(.callout.weight(.medium))
                        .fixedSize()
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .glassEffect(.regular, in: .capsule)
                        .offset(x: r.maxX + 18, y: r.midY - 15)
                        .transition(.opacity)
                }
            }
            .allowsHitTesting(false)
        }
        // 工具栏不放页面标题：侧栏面板顶到窗口上沿，标题会压在面板上；各页面内容里有自己的标题（窗口标题仍随页面变）
        .toolbar(removing: .title)
        .overlay(alignment: .bottom) {
            if let t = model.toast {
                Text(t).font(.callout.weight(.medium))
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(item: $model.sheet) { s in
            switch s {
            case .login: LoginSheet()
            case .register: RegisterSheet()
            case .export: ExportSheet()
            }
        }
        .alert(model.loginPrompt?.title ?? "", isPresented: Binding(get: { model.loginPrompt != nil }, set: { if !$0 { model.loginPrompt = nil } }),
               presenting: model.loginPrompt) { p in
            Button("去登录") { model.afterLogin = p.then; model.sheet = .login }
            Button("再逛逛", role: .cancel) {}
        } message: { p in Text(p.text) }
        .task {
            model.create.reducedMotion = reduceMotion
            #if DEBUG
            SnapshotTour.runIfRequested(model)
            #endif
            await model.health.check()
            if model.session.isLoggedIn { await model.notifier.sync(api: model.api) }
        }
        .task {
            // 连接标记：每 30 秒探一次后端
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                await model.health.check()
            }
        }
    }

    @ViewBuilder private func page(_ s: Page) -> some View {
        switch s {
        case .home: HomeView()
        case .plaza: PlazaView()
        case .create: CreateView()
        case .open: OpenView()
        case .about: AboutView()
        case .mine: MyListView(kind: .created)
        case .favs: MyListView(kind: .favorites)
        case .settings: AccountSettingsView()
        }
    }
}

struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let selection = Binding<Page?>(get: { model.section }, set: { if let s = $0 { model.go(s) } })
        List(selection: selection) {
            Section {
                ForEach([Page.home, .plaza, .create, .open, .about], id: \.self) { s in
                    row(s)
                }
            }
            if model.session.isLoggedIn {
                Section("我的") {
                    ForEach([Page.mine, .favs, .settings], id: \.self) { s in row(s) }
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .top) {
            HStack(spacing: 9) {
                BrandMark(size: 26)
                Text("HelloTime").font(.system(size: 15, weight: .bold))
                Text("PRO").font(.system(size: 10, weight: .semibold)).tracking(1).foregroundStyle(.tertiary)
                Spacer()
            }
            .padding(.horizontal, 16).padding(.bottom, 6)
        }
        .safeAreaInset(edge: .bottom) { footer }
    }

    private func row(_ s: Page) -> some View {
        Label(s.title, systemImage: s.symbol)
            .badge(shortcut(s))
            .tag(s)
    }

    private func shortcut(_ s: Page) -> Text? {
        switch s {
        case .create: Text("⌘N")
        case .open: Text("⌘O")
        case .settings: Text("⌘,")
        default: nil
        }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            if let u = model.session.user {
                HStack(spacing: 10) {
                    AvatarView(id: u.avatarId, size: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(u.nickname).font(.system(size: 13, weight: .semibold))
                        Text(u.email).font(.system(size: 11, design: .monospaced)).foregroundStyle(.tertiary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Button {
                        Task { await model.session.logout(); model.say("已登出") }
                    } label: { Image(systemName: "rectangle.portrait.and.arrow.right") }
                        .buttonStyle(.borderless).help("退出登录")
                }
                .padding(8)
            } else {
                HStack(spacing: 8) {
                    Button("登录") { model.sheet = .login }.buttonStyle(.glass).frame(maxWidth: .infinity)
                    Button("注册") { model.sheet = .register }.buttonStyle(.glassProminent).tint(.frostDeep).frame(maxWidth: .infinity)
                }
                .controlSize(.large)
            }
            HStack(spacing: 6) {
                ConnectionChip()
                Button {
                    model.toggleAppearance(current: scheme)
                } label: { Image(systemName: scheme == .dark ? "sun.max" : "moon") }
                    .buttonStyle(.borderless).help("切换明暗")
            }
        }
        .padding(10)
    }
}

/// 工具栏上的「收起 / 展开侧栏」按钮：挂在每个页面上（压栈后返回键会占掉导航位，挂在栈外会被挤掉）
struct RailToggle: ViewModifier {
    @Environment(AppModel.self) private var model
    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .navigation) {
                Button {
                    withAnimation(.snappy) { model.sidebarRail.toggle() }
                } label: { Image(systemName: "sidebar.left") }
                    .help(model.sidebarRail ? "展开侧栏" : "收起侧栏")
            }
        }
    }
}

extension View {
    func railToggle() -> some View { modifier(RailToggle()) }
}

/// 收起后的侧栏：一列图标，悬停时在右侧浮出名称（popover 能越出侧栏的边界）
struct SidebarRail: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 6) {
            BrandMark(size: 30).padding(.bottom, 8)
            ForEach([Page.home, .plaza, .create, .open, .about], id: \.self) { s in item(s) }
            if model.session.isLoggedIn {
                Divider().frame(width: 32).padding(.vertical, 4)
                ForEach([Page.mine, .favs, .settings], id: \.self) { s in item(s) }
            }
            Spacer()
            if let u = model.session.user {
                RailButton(label: "\(u.nickname) · 退出登录") {
                    Task { await model.session.logout(); model.say("已登出") }
                } content: { AvatarView(id: u.avatarId, size: 30) }
            } else {
                RailButton(label: "登录") { model.sheet = .login } content: { Image(systemName: "person.crop.circle").font(.system(size: 19)) }
                RailButton(label: "注册") { model.sheet = .register } content: { Image(systemName: "person.crop.circle.badge.plus").font(.system(size: 19)) }
            }
            RailButton(label: model.health.online == false ? "后端离线 · 点此查看关于" : "SwiftUI × \(model.health.backendName ?? "…") · 后端在线") {
                model.go(.about)
            } content: {
                Circle().fill(model.health.online == false ? Color.danger : Color.online)
                    .frame(width: 9, height: 9)
                    .shadow(color: model.health.online == false ? .danger : .online, radius: 4)
            }
            RailButton(label: "切换明暗") { model.toggleAppearance(current: scheme) } content: {
                Image(systemName: scheme == .dark ? "sun.max" : "moon").font(.system(size: 16))
            }
        }
        .padding(.top, 12).padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func item(_ s: Page) -> some View {
        let shortcut = [Page.create: "⌘N", .open: "⌘O", .settings: "⌘,"][s]
        return RailButton(label: s.title + (shortcut.map { "  \($0)" } ?? ""), selected: model.section == s) {
            model.go(s)
        } content: {
            Image(systemName: s.symbol).font(.system(size: 17))
        }
    }
}

/// 窄条上的一个按钮：40×40，选中有底色；悬停片刻后浮出名称
struct RailButton<Content: View>: View {
    let label: String
    var selected = false
    let action: () -> Void
    @ViewBuilder var content: Content
    @State private var hover = false
    @State private var showLabel = false

    var body: some View {
        Button(action: action) {
            content
                .frame(width: 40, height: 40)
                .foregroundStyle(selected ? Color.frost : .primary)
                .background(selected ? Color.primary.opacity(0.12) : (hover ? Color.primary.opacity(0.06) : .clear),
                            in: .rect(cornerRadius: 10))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .onHover { h in
            hover = h
            if h {
                Task {
                    try? await Task.sleep(for: .milliseconds(250))
                    if hover { showLabel = true }
                }
            } else {
                showLabel = false
            }
        }
        // 名称不用 popover：popover 弹出后，第一次点击只会先把它关掉，要点两次才切得过去。
        // 这里只上报「悬停的是谁、在哪」，由 RootView 在窗口最上层画一个不接收点击的浮动标签。
        .anchorPreference(key: RailHoverKey.self, value: .bounds) { showLabel ? [RailHover(label: label, anchor: $0)] : [] }
        .onChange(of: selected) { showLabel = false }
    }
}

struct RailHover {
    let label: String
    let anchor: Anchor<CGRect>
}

struct RailHoverKey: PreferenceKey {
    static let defaultValue: [RailHover] = []
    static func reduce(value: inout [RailHover], nextValue: () -> [RailHover]) { value += nextValue() }
}

/// 连接标记 + 前后端技术栈（Web 版在页脚，这里在侧栏底部）；点它进关于
struct ConnectionChip: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Button { model.go(.about) } label: {
            HStack(spacing: 6) {
                Circle().fill(model.health.online == false ? Color.danger : Color.online)
                    .frame(width: 7, height: 7)
                    .shadow(color: model.health.online == false ? .danger : .online, radius: 4)
                Text("SwiftUI").fontWeight(.semibold)
                Text("×").foregroundStyle(.tertiary)
                Text(model.health.online == false ? "未连接" : (model.health.backendName ?? "…")).fontWeight(.semibold)
                Spacer(minLength: 0)
            }
            .font(.system(size: 12))
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(.primary.opacity(0.05), in: .rect(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .help(model.health.online == false ? "后端离线 · GET /api/v1/health" : "后端在线 · GET /api/v1/health")
    }
}

/// 应用标志：霜青圆角方块里一枚半满的胶囊
struct BrandMark: View {
    var size: CGFloat = 26
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.3)
            .fill(LinearGradient(colors: [Color(hex: 0xA8DDF0), .frostDeep], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                Capsule().strokeBorder(.white, lineWidth: size * 0.06)
                    .background(Capsule().fill(LinearGradient(colors: [.clear, .clear, Color(hex: 0xFFC98A), Color(hex: 0xFFC98A)],
                                                              startPoint: .top, endPoint: .bottom)))
                    .frame(width: size * 0.36, height: size * 0.62)
            }
            .frame(width: size, height: size)
    }
}
