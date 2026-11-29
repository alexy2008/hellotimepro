// ============================================================
// 「霜与光」视觉语言：全应用只有两个语义色——
//   霜（冷青）= 封存中；光（暖橙）= 已开启。
// 其余交给系统材质（Liquid Glass）与文字层级（.primary / .secondary），明暗跟随系统。
// ============================================================

import SwiftUI
import AppKit

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

extension Color {
    init(hex: UInt32) { self.init(nsColor: NSColor(hex: hex)) }

    /// 明暗各一份
    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { ap in
            ap.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
    }

    /// 霜：封存中
    static let frost = Color.dynamic(light: 0x2A86B2, dark: 0x8FD0E8)
    static let frostDeep = Color.dynamic(light: 0x2F7FA6, dark: 0x3F8FB4)
    /// 光：已开启
    static let glow = Color.dynamic(light: 0xC26A17, dark: 0xF3B062)
    static let glowDeep = Color.dynamic(light: 0xB9661A, dark: 0xD9822B)
    static let heart = Color(hex: 0xFF5D7A)
    static let danger = Color(hex: 0xFF6B6B)
    static let online = Color(hex: 0x5FD39A)
}

/// 2.0 内置头像：id → 主色（spec/avatars/v2/catalog.json）
enum AvatarCatalog {
    static let all: [(id: String, name: String, color: UInt32)] = [
        ("neo", "新生", 0x4A7C59), ("specter", "幽影", 0x7A6A9C), ("glyph", "符文", 0x2F607F), ("pulse", "心跳", 0xB24A5C),
        ("circuit", "电路", 0x3B7C76), ("nova", "新星", 0xB07F24), ("oracle", "神谕", 0x444F92), ("drift", "漂流", 0x66757F),
        ("echo", "回声", 0xA3613A), ("void", "深渊", 0x3A3944),
    ]
    static func color(_ id: String) -> Color { Color(hex: all.first { $0.id == id }?.color ?? 0x66757F) }
    static func name(_ id: String) -> String { all.first { $0.id == id }?.name ?? id }

    nonisolated(unsafe) private static let cache = NSCache<NSString, NSImage>()   // NSCache 本身线程安全
    /// 单线徽记 SVG（随 app 打包的 spec/avatars/v2），按模板图着色
    static func image(_ id: String) -> NSImage? {
        if let img = cache.object(forKey: id as NSString) { return img }
        guard let url = Bundle.main.url(forResource: id, withExtension: "svg", subdirectory: "v2"),
              let img = NSImage(contentsOf: url) else { return nil }
        img.isTemplate = true
        cache.setObject(img, forKey: id as NSString)
        return img
    }
}

struct AvatarView: View {
    let id: String
    var size: CGFloat = 30
    var body: some View {
        ZStack {
            Circle().fill(AvatarCatalog.color(id).gradient)
            if let img = AvatarCatalog.image(id) {
                Image(nsImage: img).resizable().scaledToFit().foregroundStyle(.white).padding(size * 0.2)
            } else {
                Text(String(AvatarCatalog.name(id).prefix(1))).font(.system(size: size * 0.45, weight: .semibold)).foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
    }
}

/// 状态徽章：封存中 / 已开启 / 广场公开 / 热度 No.n / 我
struct Badge: View {
    enum Kind { case sealed, opened, plain, hot, mine }
    let text: String
    var kind: Kind = .plain
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: kind == .mine ? .bold : .medium))
            .padding(.horizontal, kind == .mine ? 5 : 8).padding(.vertical, 2)
            .foregroundStyle(fg)
            .background(bg, in: .capsule)
            .overlay(Capsule().strokeBorder(fg.opacity(kind == .mine ? 0 : 0.35), lineWidth: 0.8))
    }
    private var fg: Color {
        switch kind {
        case .sealed: .frost
        case .opened: .glow
        case .hot: Color(hex: 0xFF8A6A)
        case .mine: .black.opacity(0.8)
        case .plain: .secondary
        }
    }
    private var bg: AnyShapeStyle {
        kind == .mine ? AnyShapeStyle(Color.frost) : AnyShapeStyle(fg.opacity(0.08))
    }
}

/// 页面里的小标题：英文眉题 + 中文标题 + 说明
struct SectionHead<Trailing: View>: View {
    let eyebrow: String
    let title: String
    var lede: String? = nil
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 3) {
                Text(eyebrow.uppercased()).font(.system(size: 11, weight: .semibold)).tracking(2).foregroundStyle(.tertiary)
                Text(title).font(.system(size: 21, weight: .semibold))
                if let lede { Text(lede).font(.callout).foregroundStyle(.secondary) }
            }
            Spacer()
            trailing
        }
    }
}

extension SectionHead where Trailing == EmptyView {
    init(eyebrow: String, title: String, lede: String? = nil) {
        self.init(eyebrow: eyebrow, title: title, lede: lede) { EmptyView() }
    }
}

extension View {
    /// 标准玻璃面板
    func glassPanel(_ radius: CGFloat = 16, tint: Color? = nil, interactive: Bool = false) -> some View {
        var g = Glass.regular
        if let tint { g = g.tint(tint) }
        if interactive { g = g.interactive() }
        return glassEffect(g, in: .rect(cornerRadius: radius))
    }

    /// 校验失败时横向抖一下（value 每变一次抖一次）
    func shake(_ value: Int) -> some View { modifier(ShakeEffect(animatableData: CGFloat(value))) }
}

struct ShakeEffect: GeometryEffect {
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(animatableData * .pi * 4), y: 0))
    }
}

/// 宋体：信纸与标语用
extension Font {
    static func serif(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .custom("Songti SC", size: size).weight(weight)
    }
}
