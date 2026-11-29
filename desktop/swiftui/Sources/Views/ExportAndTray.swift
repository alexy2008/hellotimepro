// ============================================================
// 导出对话框（spec/desktop/shell.md §3.2）与菜单栏托盘（MenuBarExtra）。
// ============================================================

import SwiftUI
import AppKit
import HelloTimeKit

struct ExportSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var code = ""
    @State private var source = ""
    @State private var format: ExportFormat = .json
    @State private var busy = false
    @State private var result: (ok: Bool, text: String)?

    /// 写信页有未封存的内容：导出会离开写信页
    private var draftWarning: Bool {
        model.section == .create && model.path.isEmpty &&
            !(model.create.title.trimmingCharacters(in: .whitespaces).isEmpty && model.create.content.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("EXPORT").font(.system(size: 11, weight: .semibold)).tracking(2).foregroundStyle(.tertiary)
                Text("导出胶囊").font(.title.weight(.semibold))
                Text("把一枚胶囊存成文件。未开启的胶囊只导出公开信息。").foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("胶囊码").font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                TextField("8 位字母或数字", text: $code)
                    .font(.system(size: 20, weight: .semibold, design: .monospaced))
                    .textFieldStyle(.roundedBorder).controlSize(.large)
                    .onChange(of: code) { _, v in
                        let n = CapsuleExport.normalize(v)
                        if n != v { code = n }
                        result = nil
                    }
                if !source.isEmpty { Text(source).font(.caption).foregroundStyle(Color.frost) }
            }
            Picker("格式", selection: $format) {
                ForEach(ExportFormat.allCases) { f in
                    Text(f.label).tag(f)
                }
            }
            .pickerStyle(.radioGroup)
            .horizontalRadioGroupLayout()
            Text({
                switch format {
                case .json: "接口返回的数据原样保存，附导出时间"
                case .markdown: "可直接阅读的文本：标题、胶囊码、时间、状态与正文"
                case .png: "把这枚胶囊画成一张卡片图"
                }
            }()).font(.caption).foregroundStyle(.secondary).padding(.top, -6)
            if draftWarning {
                Label("导出会离开写信页，未封存的内容将丢失。", systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(Color.glow)
            }
            HStack {
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(busy ? "导出中…" : (draftWarning ? "离开并导出…" : "导出…")) { Task { await run() } }
                    .buttonStyle(.glassProminent).tint(.frostDeep).keyboardShortcut(.defaultAction)
                    .disabled(busy || !CapsuleExport.isValid(code))
            }
            .controlSize(.large)
            if let r = result {
                Text(r.text).font(.caption).foregroundStyle(r.ok ? Color.online : Color.danger).frame(maxWidth: .infinity)
                    .textSelection(.enabled)
            }
        }
        .padding(28)
        .frame(width: 460)
        .onAppear(perform: prefill)
        .onChange(of: model.exportRequest) { prefill() }
    }

    /// 预填优先级：当前胶囊页 → 刚封存的回执 → 剪贴板
    private func prefill() {
        result = nil
        if let c = model.viewingCode, !model.path.isEmpty {
            code = c; source = "已从当前胶囊页带入"
        } else if let r = model.lastReceiptCode, model.section == .create {
            code = r; source = "已从刚封存的回执带入"
        } else if let s = NSPasteboard.general.string(forType: .string), let c = CapsuleExport.code(fromClipboard: s) {
            code = c; source = "已从剪贴板带入"
        } else {
            code = ""; source = ""
        }
        // TextField 的 onChange 会清掉 source，这里延后一拍再设
        let s = source
        DispatchQueue.main.async { source = s }
    }

    private func run() async {
        busy = true
        defer { busy = false }
        do {
            let outcome = try await Exporter.run(code: code, format: format, api: model.api, scheme: scheme)
            if case .saved(let url) = outcome {
                result = (true, "已保存到 \(url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))")
                // 导出结束后主窗口停留在该胶囊页（与 Web 壳一致）
                if model.viewingCode != code {
                    if model.draftWouldBeLost { model.create.reset() }
                    model.openCapsule(code)
                }
            }
        } catch {
            result = (false, (error as? ApiError)?.message ?? "导出失败，请稍后再试")
        }
    }
}

extension AppModel {
    var draftWouldBeLost: Bool { section == .create && path.isEmpty }
}

/// 菜单栏托盘：连接状态、即将开启的胶囊（我创建的 · 我收藏的）、快捷入口
struct TrayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                BrandMark(size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text("HelloTime Pro").font(.headline)
                    HStack(spacing: 5) {
                        Circle().fill(model.health.online == false ? Color.danger : Color.online).frame(width: 6, height: 6)
                        Text(model.health.online == false ? "后端离线" : "后端在线 · \(model.health.backendName ?? "…")")
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(12)
            Divider()
            if model.session.isLoggedIn {
                Text("即将开启（我创建的 · 我收藏的）").font(.caption).foregroundStyle(.tertiary).padding(.horizontal, 12).padding(.top, 8)
                if model.upcoming.isEmpty {
                    Text("没有等待中的胶囊").font(.callout).foregroundStyle(.secondary).padding(12)
                } else {
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        VStack(spacing: 0) {
                            ForEach(model.upcoming) { c in
                                trayButton {
                                    HStack {
                                        MiniCapsule(opened: c.openAt <= ctx.date).scaleEffect(0.7)
                                        Text(c.title).lineLimit(1)
                                        Spacer()
                                        Text(Fmt.cdShort(c.openAt, now: ctx.date)).monospacedDigit().foregroundStyle(Color.frost)
                                    }
                                } action: { open(); model.openCapsule(c.code) }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                Divider()
            }
            VStack(spacing: 0) {
                trayButton { Label("写一枚…", systemImage: "pencil.line"); Spacer(); Text("⌘N").foregroundStyle(.tertiary) } action: { open(); model.go(.create) }
                trayButton { Label("开启胶囊…", systemImage: "key"); Spacer(); Text("⌘O").foregroundStyle(.tertiary) } action: { open(); model.go(.open) }
                trayButton { Label("导出胶囊…", systemImage: "square.and.arrow.up"); Spacer(); Text("⌘E").foregroundStyle(.tertiary) } action: { open(); model.requestExport() }
            }
            .padding(.vertical, 4)
            Divider()
            VStack(spacing: 0) {
                trayButton { Text("打开主窗口") } action: { open() }
                trayButton { Text("退出 HelloTime Pro") } action: { NSApp.terminate(nil) }
            }
            .padding(.vertical, 4)
        }
        .frame(width: 320)
        .task { await model.refreshUpcoming() }
    }

    private func open() {
        openWindow(id: "main")
        NSApp.activate()
    }

    private func trayButton<L: View>(@ViewBuilder _ label: () -> L, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack { label() }
                .font(.callout)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .contentShape(.rect)
        }
        .buttonStyle(TrayButtonStyle())
    }
}

struct TrayButtonStyle: ButtonStyle {
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(hover || configuration.isPressed ? Color.frostDeep.opacity(0.85) : .clear, in: .rect(cornerRadius: 6))
            .foregroundStyle(hover ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, 6)
            .onHover { hover = $0 }
    }
}
