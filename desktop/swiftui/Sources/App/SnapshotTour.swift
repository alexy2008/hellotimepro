// ============================================================
// 截图巡检（仅 Debug 构建）：开发时不需要「屏幕录制」权限就能看一眼各页面的布局。
//   HT_SNAPSHOT_DIR=/tmp/shots ./run            # 走一遍各页面，每页存一张 PNG 后退出
//   可选 HT_SNAPSHOT_EMAIL / HT_SNAPSHOT_PASSWORD：先登录（演示账号见 spec/db/seed_demo.py）
//   可选 HT_SNAPSHOT_APPEARANCE=light|dark
// 用 NSView.cacheDisplay 抓的是视图自己的绘制：Liquid Glass 的背后折射、模糊不会出现在图里，
// 只用来查排版、文字、状态是否对；真实观感以运行时目视为准。
// ============================================================

#if DEBUG
import SwiftUI
import AppKit
import HelloTimeKit

@MainActor
enum SnapshotTour {
    static func runIfRequested(_ model: AppModel) {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["HT_SNAPSHOT_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        if let a = env["HT_SNAPSHOT_APPEARANCE"] { model.appearance = a }
        Task {
            try? await Task.sleep(for: .seconds(4))
            await shoot("01-home", dir) { model.section = .home }
            await shoot("02-plaza", dir) { model.section = .plaza }
            let railBefore = model.sidebarRail   // 巡检完把用户自己的设置放回去
            await shoot("02b-plaza-rail", dir) { model.sidebarRail = true }
            await shoot("02c-rail-detail", dir) { if let c = model.plaza.items.first { model.openCapsule(c.code) } }
            model.path = []
            model.sidebarRail = railBefore
            await shoot("03-open", dir) { model.section = .open }
            await shoot("04-about", dir) { model.section = .about }
            let items = model.plaza.items + model.plaza.latest
            if let sealed = items.first(where: { !$0.isOpened }) {
                await shoot("05-detail-sealed", dir) { model.openCapsule(sealed.code) }
            }
            if let opened = items.first(where: { $0.isOpened }) {
                await shoot("06-detail-opened", dir) { model.path = []; model.openCapsule(opened.code) }
            }
            await shoot("07-login-sheet", dir, sheet: true) { model.path = []; model.section = .home; model.sheet = .login }
            model.sheet = nil
            if let email = env["HT_SNAPSHOT_EMAIL"], let pwd = env["HT_SNAPSHOT_PASSWORD"] {
                try? await model.session.login(email: email, password: pwd)
                await shoot("08-mine", dir) { model.section = .mine }
                await shoot("09-favs", dir) { model.section = .favs }
                await shoot("10-settings", dir) { model.section = .settings }
                await shoot("11-create", dir) { model.section = .create }
                await shoot("12-export-sheet", dir, sheet: true) { model.requestExport() }
                model.sheet = nil
                if env["HT_SNAPSHOT_WRITE"] != nil { await writeTour(model, dir) }
                await model.session.logout()
            }
            await shoot("13-register-sheet", dir, sheet: true) { model.section = .home; model.sheet = .register }
            model.sheet = nil
            if env["HT_SNAPSHOT_KEEP"] == nil { NSApp.terminate(nil) }
        }
    }

    /// 写路径自测（HT_SNAPSHOT_WRITE=1）：封存一枚 65 秒后开启的私密胶囊 → 最后一分钟 → 到点自动开启 →
    /// 收藏 / 取消收藏 → 三种格式导出到截图目录 → 删除。全程走真实接口，结束后不留数据。
    private static func writeTour(_ model: AppModel, _ dir: String) async {
        let api = model.api
        let log = { (s: String) in
            try? (s + "\n").appendToFile(URL(fileURLWithPath: dir).appendingPathComponent("write-tour.txt"))
        }
        guard let c = try? await api.create(title: "[自测] SwiftUI 封存与开启", content: "第一行：这是 SwiftUI 原生端的自测胶囊。\n第二行：到点自动开启。\n第三行：测完即删。",
                                            openAt: Date().addingTimeInterval(65), inPlaza: false) else { log("create failed"); return }
        log("created \(c.code) opened=\(c.isOpened)")
        model.section = .mine
        await shoot("14-detail-final-minute", dir) { model.openCapsule(c.code) }
        if let f = try? await api.favorite(id: c.id) { log("favorite count=\(f.favoriteCount)") }
        if (try? await api.unfavorite(id: c.id)) != nil { log("unfavorite ok") }
        if let raw = try? await api.capsuleRawResponse(code: c.code) {
            try? CapsuleExport.json(rawResponse: raw).write(to: URL(fileURLWithPath: dir).appendingPathComponent(CapsuleExport.fileName(code: c.code, format: .json)))
            if let d = try? CapsuleExport.decodeDetail(rawResponse: raw) {
                try? Data((try? CapsuleExport.markdown(rawResponse: raw))?.utf8 ?? "".utf8).write(to: URL(fileURLWithPath: dir).appendingPathComponent(CapsuleExport.fileName(code: c.code, format: .markdown)))
                try? Exporter.png(d, scheme: .dark).write(to: URL(fileURLWithPath: dir).appendingPathComponent(CapsuleExport.fileName(code: c.code, format: .png)))
            }
            log("exported json/md/png")
        }
        // 等到点：开启动画中途、结束各拍一张
        let wait = c.openAt.timeIntervalSinceNow
        if wait > 0 { try? await Task.sleep(for: .seconds(wait + 0.2)) }
        await shoot("15-detail-opening", dir, delay: 1.3) {}
        await shoot("16-detail-opened-letter", dir, delay: 6) {}
        if (try? await api.deleteMine(id: c.id)) != nil { log("deleted \(c.code)") }
        model.path = []
    }

    private typealias CreateImage = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?

    private static func windowImage(_ w: NSWindow) -> CGImage? {
        guard let h = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_NOW),
              let sym = dlsym(h, "CGWindowListCreateImage") else { return nil }
        let fn = unsafeBitCast(sym, to: CreateImage.self)
        // kCGWindowListOptionIncludingWindow = 8；kCGWindowImageBoundsIgnoreFraming | BestResolution = 1 | 8
        guard let img = fn(.null, 8, UInt32(w.windowNumber), 1 | 8)?.takeRetainedValue(), img.width > 10 else { return nil }
        return img
    }

    private static func shoot(_ name: String, _ dir: String, sheet: Bool = false, delay: Double = 3, _ act: () -> Void) async {
        act()
        try? await Task.sleep(for: .seconds(delay))
        guard let main = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix("main") == true }) ?? NSApp.mainWindow else { return }
        let win = sheet ? (main.attachedSheet ?? main) : main
        // 首选窗口服务器的真实合成结果（含玻璃、着色器）：抓自己的窗口不需要录屏权限。
        // CGWindowListCreateImage 在新 SDK 里标为过时，运行时按符号取用；取不到再退回 cacheDisplay。
        if let cg = windowImage(win) {
            let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")
            try? NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?.write(to: url)
            return
        }
        guard let view = win.contentView?.superview ?? win.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        // 玻璃与背景抓不到：垫一层窗口底色，白字（深色模式）才看得清
        let dark = win.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let img = NSImage(size: view.bounds.size)
        img.lockFocus()
        NSColor(hex: dark ? 0x10283A : 0xE6F0F6).setFill()
        view.bounds.fill()
        rep.draw(in: view.bounds)
        img.unlockFocus()
        let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")
        if let tiff = img.tiffRepresentation, let out = NSBitmapImageRep(data: tiff) {
            try? out.representation(using: .png, properties: [:])?.write(to: url)
        }
    }
}

private extension String {
    func appendToFile(_ url: URL) throws {
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile(); h.write(Data(utf8)); try h.close()
        } else {
            try Data(utf8).write(to: url)
        }
    }
}
#endif
