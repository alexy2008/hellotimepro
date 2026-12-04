// 远程 SVG 渲染：头像（/static/avatars）与技术栈图标（/static/icons）共用。
// iOS 的 UIImage 不认 SVG，用 SVGView（exyte）渲染；按 URL 做内存数据缓存。
// = desktop/swiftui RemoteImage.swift（那边用 NSImage）。

import SwiftUI
import SVGView

actor SVGDataCache {
    static let shared = SVGDataCache()
    private var cache: [String: Data] = [:]

    func data(for url: URL) async -> Data? {
        let key = url.absoluteString
        if let hit = cache[key] { return hit }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        cache[key] = data
        return data
    }
}

/// 加载并渲染远程 SVG；加载中显示 placeholder。
struct RemoteSVGImage<Placeholder: View>: View {
    let url: URL?
    var tint: Color? = nil
    @ViewBuilder var placeholder: () -> Placeholder
    @State private var data: Data?

    var body: some View {
        Group {
            if let data {
                if let tint { tint.mask { SVGView(data: data) } }
                else { SVGView(data: data) }
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            guard let url else { return }
            data = await SVGDataCache.shared.data(for: url)
        }
    }
}

/// 徽记保留各自的目录主色，时笺用票齿，琥珀用圆形渐变。
struct AvatarView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    let avatarId: String
    var nickname: String = ""
    var size: CGFloat = 36

    private struct Catalog: Decodable { let avatars: [Avatar] }
    private static let catalog: [Avatar] = {
        guard let url = Bundle.main.url(forResource: "catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode(Catalog.self, from: data).avatars) ?? []
    }()

    private var identity: Color {
        guard let shade = Self.catalog.first(where: { $0.id == avatarId })?.primaryColor,
              let n = UInt32(shade.dropFirst(), radix: 16) else { return palette.signalPrimary }
        return Color(red: Double(n >> 16 & 255) / 255,
                     green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255)
    }

    var body: some View {
        let paper = palette.skin == .paper
        let ink = paper ? (scheme == .dark ? palette.textPrimary : identity) : .white
        RemoteSVGImage(url: store.api.avatarURL(id: avatarId), tint: ink) {
            Text(String((nickname.isEmpty ? avatarId : nickname).prefix(1)).uppercased())
                .font(.system(size: size * 0.36, weight: .semibold)).foregroundStyle(ink)
        }
        .frame(width: size * (paper ? 0.54 : 0.58), height: size * (paper ? 0.54 : 0.58))
        .frame(width: size, height: size)
        .background {
            if paper {
                Canvas { ctx, dimensions in
                    let bounds = CGRect(origin: .zero, size: dimensions)
                    var paper = Path(bounds)
                    let hole = dimensions.width / 22
                    for i in 0..<7 {
                        let p = dimensions.width * (Double(i) + 0.5) / 7
                        for center in [CGPoint(x: p, y: 0), CGPoint(x: p, y: dimensions.height),
                                       CGPoint(x: 0, y: p), CGPoint(x: dimensions.width, y: p)] {
                            paper.addEllipse(in: CGRect(x: center.x - hole, y: center.y - hole, width: 2 * hole, height: 2 * hole))
                        }
                    }
                    ctx.fill(paper, with: .color(palette.surface3), style: FillStyle(eoFill: true))
                    let frame = Path(bounds.insetBy(dx: size * 0.13, dy: size * 0.13))
                    ctx.fill(frame, with: .color(identity.opacity(0.16)))
                    ctx.stroke(frame, with: .color(identity.opacity(0.55)), lineWidth: 0.8)
                }
            } else {
                Circle().fill(LinearGradient(colors: [identity.opacity(0.75), identity],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
    }
}
