import SwiftUI

@main
struct HelloTimeApp: App {
    @State private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            let palette = Theme(store.skin, store.theme)
            RootView()
                .environment(store)
                .environment(\.palette, palette)
                .preferredColorScheme(store.theme == .dark ? .dark : .light)
                .tint(palette.signalPrimary)
        }
    }
}

struct RootView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @State private var keyboardVisible = false
    private var tabBarVisibility: Visibility { palette.skin == .paper ? .hidden : .automatic }

    var body: some View {
        @Bindable var binding = store
        TabView(selection: Binding(get: { store.selectedTab }, set: { store.selectTab($0) })) {
            PlazaView()
                .toolbar(tabBarVisibility, for: .tabBar)
                .tabItem { Tab.plaza.label }.tag(Tab.plaza)
            OpenView()
                .toolbar(tabBarVisibility, for: .tabBar)
                .tabItem { Tab.open.label }.tag(Tab.open)
            Group {
                if let owner = store.currentUser?.id { CreateView(owner: owner).id(store.session) }
                else { Color.clear }
            }
            .toolbar(tabBarVisibility, for: .tabBar)
            .tabItem { Tab.create.label }.tag(Tab.create)
            Group {
                if store.canAccessProtected { MeView().id(store.session) }
                else { Color.clear }
            }
            .toolbar(tabBarVisibility, for: .tabBar)
            .tabItem { Tab.me.label }.tag(Tab.me)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if palette.skin == .paper && !keyboardVisible { PaperTabBar() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
        }
        .background(palette.surface0.ignoresSafeArea())
        .sheet(isPresented: $binding.showAuthSheet) { AuthSheet() }
        .alert(store.loginPrompt ?? "", isPresented: Binding(
            get: { store.loginPrompt != nil }, set: { if !$0 { store.loginPrompt = nil } }
        )) {
            Button("再逛逛", role: .cancel) {}
            Button("去登录") { store.showAuthSheet = true }.accessibilityIdentifier("confirm-ok")
        }
        .overlay(alignment: .top) {
            if let banner = store.banner {
                Button { store.banner = nil } label: {
                    Label(banner, systemImage: "xmark.circle").padding(Space.s3)
                        .foregroundStyle(palette.textPrimary)
                        .background(.regularMaterial, in: palette.skin == .paper
                                    ? AnyShape(RoundedRectangle(cornerRadius: palette.radius.md))
                                    : AnyShape(Capsule()))
                }
                .buttonStyle(.plain).padding(Space.s2)
            }
        }
    }
}

private extension Tab {
    var label: Label<Text, Image> {
        switch self {
        case .plaza: Label("广场", systemImage: "square.grid.2x2")
        case .open: Label("开启", systemImage: "lock.open")
        case .create: Label("创建", systemImage: "plus.circle")
        case .me: Label("我的", systemImage: "person.crop.circle")
        }
    }
}

private struct PaperTabBar: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette

    var body: some View {
        let frame = RoundedRectangle(cornerRadius: palette.radius.sm)
        return HStack(spacing: Space.s1) {
            ForEach([Tab.plaza, .open, .create, .me], id: \.self) { tab in
                let selected = tab == store.selectedTab
                Button { store.selectTab(tab, reselect: true) } label: {
                    tab.label.labelStyle(PaperTabLabelStyle())
                        .foregroundStyle(selected ? palette.signalPrimary : palette.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(selected ? palette.brandSubtle : .clear, in: Capsule())
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(Space.s1)
        .background(.regularMaterial, in: frame)
        .background(palette.surface1.opacity(0.72), in: frame)
        .overlay(frame.strokeBorder(palette.borderDefault))
        .shadow(color: palette.textPrimary.opacity(0.10), radius: 12, y: 4)
        .padding(.horizontal, Space.s4)
        .padding(.bottom, Space.s1)
    }
}

private struct PaperTabLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: Space.s1) {
            configuration.icon.font(.system(size: 20))
            configuration.title.font(.caption2)
        }
    }
}

struct AppearanceControls: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: Space.s1) {
            ForEach(Skin.allCases, id: \.self) { skin in
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.24)) { store.setSkin(skin) }
                } label: {
                    Text(skin.label)
                        .font(.system(size: FontSize.sm, weight: store.skin == skin ? .semibold : .regular))
                        .foregroundStyle(store.skin == skin ? palette.signalPrimary : palette.textSecondary)
                        .padding(.horizontal, Space.s2).frame(minHeight: 38)
                        .background(store.skin == skin ? palette.brandSubtle : Color.clear,
                                    in: RoundedRectangle(cornerRadius: palette.radius.sm))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(store.skin == skin ? .isSelected : [])
                .accessibilityIdentifier("skin-\(skin.rawValue)")
            }
            Button { store.toggleTheme() } label: {
                Image(systemName: store.theme == .light ? "sun.max" : "moon")
                    .foregroundStyle(palette.textPrimary).frame(width: 34, height: 38)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(store.theme == .light ? "切换深色" : "切换浅色")
            .accessibilityIdentifier("theme-toggle")
        }
        .padding(.horizontal, palette.skin == .paper ? Space.s1 : 0)
        .background {
            if palette.skin == .paper {
                RoundedRectangle(cornerRadius: palette.radius.sm)
                    .fill(palette.surface1)
                    .strokeBorder(palette.borderDefault)
            }
        }
    }
}

extension View {
    func mobileAppearance() -> some View {
        modifier(MobileAppearance())
    }
}

private struct MobileAppearance: ViewModifier {
    @Environment(\.palette) private var palette

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .topBarTrailing) { AppearanceControls() }
                .skinToolbarBackground(palette.skin)
        }
    }
}

extension ToolbarContent {
    @ToolbarContentBuilder
    func skinToolbarBackground(_ skin: Skin) -> some ToolbarContent {
        if #available(iOS 26, *) {
            sharedBackgroundVisibility(skin == .paper ? .hidden : .automatic)
        } else {
            self
        }
    }
}
