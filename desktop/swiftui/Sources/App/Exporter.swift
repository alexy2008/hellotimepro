// ============================================================
// 导出胶囊（spec/desktop/shell.md §3.2–3.3 的原生做法）：
// - Web 壳要借主窗口页面同源取数、在页面里出图；原生端直接调 GET /capsules/{code}，
//   PNG 用 ImageRenderer 把一张详情卡片渲染出来，保存用 NSSavePanel（默认「下载」目录）。
// ============================================================

import SwiftUI
import AppKit
import UniformTypeIdentifiers
import HelloTimeKit

enum ExportOutcome {
    case saved(URL)
    case cancelled
}

@MainActor
enum Exporter {
    static func run(code: String, format: ExportFormat, api: APIClient, scheme: ColorScheme) async throws -> ExportOutcome {
        let raw: Data
        do {
            raw = try await api.capsuleRawResponse(code: code)
        } catch let e as ApiError where e.isNotFound {
            throw ApiError(status: 404, code: .notFound, message: "查无此胶囊")
        }
        let detail = try CapsuleExport.decodeDetail(rawResponse: raw)

        let data: Data
        switch format {
        case .json: data = try CapsuleExport.json(rawResponse: raw)
        case .markdown: data = Data(try CapsuleExport.markdown(rawResponse: raw).utf8)
        case .png: data = try png(detail, scheme: scheme)
        }

        let panel = NSSavePanel()
        panel.title = "导出胶囊"
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        panel.nameFieldStringValue = CapsuleExport.fileName(code: code, format: format)
        panel.allowedContentTypes = [format == .json ? .json : format == .png ? .png : UTType(filenameExtension: "md") ?? .plainText]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return .cancelled }
        try data.write(to: url, options: .atomic)
        return .saved(url)
    }

    /// 卡片图：胶囊码与标题清晰可读，背景用当前明暗的窗口底色
    static func png(_ c: CapsuleDetail, scheme: ColorScheme) throws -> Data {
        let r = ImageRenderer(content: ExportCard(c: c).environment(\.colorScheme, scheme))
        r.scale = 2
        guard let img = r.nsImage, let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else {
            throw ApiError(status: 0, code: nil, message: "出图失败")
        }
        return png
    }
}

/// 出图用的卡片（ImageRenderer 不渲染 Liquid Glass，这里用实色 + 渐变）
struct ExportCard: View {
    let c: CapsuleDetail
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Badge(text: c.isOpened ? "已开启" : "封存中", kind: c.isOpened ? .opened : .sealed)
                Badge(text: c.inPlaza ? "广场公开" : "仅凭码可见")
                Spacer()
                Text("HelloTime Pro").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            Text(c.title).font(.serif(26, weight: .bold))
            HStack(spacing: 8) {
                AvatarView(id: c.creator.avatarId, size: 22)
                Text("来自 \(c.creator.nickname) · 封存于 \(Fmt.date(c.createdAt))").font(.callout).foregroundStyle(.secondary)
            }
            if let text = c.content {
                Text(text).font(.serif(15)).lineSpacing(8).padding(.vertical, 6)
            } else {
                Text("将于 \(Fmt.full(c.openAt)) 开启").font(.serif(15)).foregroundStyle(Color.frost).padding(.vertical, 6)
            }
            Divider()
            HStack {
                Text(c.code).font(.system(size: 22, weight: .semibold, design: .monospaced)).tracking(4)
                Spacer()
                Label("\(c.favoriteCount)", systemImage: "heart.fill").foregroundStyle(Color.heart)
            }
        }
        .padding(28)
        .frame(width: 520, alignment: .leading)
        .background {
            let warm = c.isOpened
            LinearGradient(colors: scheme == .dark
                           ? [Color(hex: warm ? 0x2A2118 : 0x10283A), Color(hex: 0x0B1520)]
                           : [Color(hex: warm ? 0xFBE9D6 : 0xDDEFF7), Color(hex: 0xF4F7FA)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder((c.isOpened ? Color.glow : Color.frost).opacity(0.5), lineWidth: 1.5))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}
