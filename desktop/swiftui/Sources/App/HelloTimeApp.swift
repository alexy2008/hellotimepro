// ============================================================
// HelloTime Pro · SwiftUI 原生桌面端（macOS 26+）
// 场景：主窗口（WindowGroup）、设置窗口（Settings，⌘,）、菜单栏托盘（MenuBarExtra）。
// 菜单：应用菜单「关于」、「胶囊」菜单（写一枚 ⌘N / 开启胶囊 ⌘O / 导出胶囊 ⌘E）——
// 与 Web 壳的菜单契约（spec/desktop/shell.md §3.1）对应。
// ============================================================

import SwiftUI
import HelloTimeKit

@main
struct HelloTimeApp: App {
    @State private var model = AppModel.shared

    var body: some Scene {
        Window("HelloTime Pro", id: "main") {
            RootView()
                .environment(model)
                .preferredColorScheme(model.colorScheme)
                .frame(minWidth: 1020, minHeight: 700)
        }
        .defaultSize(width: 1240, height: 820)
        .windowToolbarStyle(.unified)
        .commands { AppCommands(model: model) }

        Settings {
            SettingsWindow()
                .environment(model)
                .preferredColorScheme(model.colorScheme)
        }

        MenuBarExtra(isInserted: Binding(get: { model.showTray }, set: { model.showTray = $0 })) {
            TrayView().environment(model)
        } label: {
            Image(systemName: "capsule.portrait.lefthalf.filled")
        }
        .menuBarExtraStyle(.window)
    }
}

struct AppCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("关于 HelloTime Pro") { show(); model.go(.about) }
        }
        // ⌘N 留给「写一枚」
        CommandGroup(replacing: .newItem) {}
        CommandMenu("胶囊") {
            Button("写一枚") { show(); model.go(.create) }.keyboardShortcut("n")
            Button("开启胶囊…") { show(); model.go(.open) }.keyboardShortcut("o")
            Divider()
            Button("导出胶囊…") { show(); model.requestExport() }.keyboardShortcut("e")
        }
    }

    private func show() { openWindow(id: "main") }
}
