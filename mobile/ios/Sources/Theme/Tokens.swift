import SwiftUI

enum Skin: String, CaseIterable {
    case paper, amber
    var label: String { self == .paper ? "时笺" : "琥珀" }
}

struct Theme {
    private struct Source: Decodable {
        struct SkinTokens: Decodable { let light: [String: String]; let dark: [String: String] }
        let base: [String: String]
        let skins: [String: SkinTokens]
    }

    private static let source: Source = {
        guard let resource = Bundle.main.url(forResource: "skins", withExtension: "json"),
              let data = try? Data(contentsOf: resource),
              let value = try? JSONDecoder().decode(Source.self, from: data) else {
            preconditionFailure("应用缺少 spec/tokens/skins.json")
        }
        return value
    }()

    let skin: Skin
    private let tokens: [String: String]
    init(_ skin: Skin = .paper, _ mode: AppTheme = .light) {
        self.skin = skin
        let source = Self.source.skins[skin.rawValue]!
        tokens = mode == .dark ? source.dark : source.light
    }

    private func color(_ key: String) -> Color { Self.parseColor(tokens[key]!) }
    private static func parseColor(_ raw: String) -> Color {
        if raw.hasPrefix("#"), let value = UInt32(raw.dropFirst(), radix: 16) {
            return Color(red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255,
                         blue: Double(value & 255) / 255)
        }
        let numbers = raw.split(whereSeparator: { "(), ".contains($0) }).compactMap { Double($0) }
        precondition(numbers.count == 4, "无法解析色值 \(raw)")
        return Color(red: numbers[0] / 255, green: numbers[1] / 255, blue: numbers[2] / 255, opacity: numbers[3])
    }
    static func size(_ key: String) -> CGFloat {
        CGFloat(Double(source.base[key]!.replacingOccurrences(of: "px", with: ""))!)
    }
    private var primaryColors: [Color] {
        let value = tokens["bg-primary"]!
        if value.hasPrefix("#") { return [Self.parseColor(value), Self.parseColor(value)] }
        let regex = try! NSRegularExpression(pattern: "#[0-9a-fA-F]{6}")
        return regex.matches(in: value, range: NSRange(value.startIndex..., in: value)).map {
            Self.parseColor(String(value[Range($0.range, in: value)!]))
        }
    }

    var surface0: Color { color("color-bg") }
    var surface1: Color { color("color-surface") }
    var surface2: Color { color("color-surface-hover") }
    var surface3: Color { color("color-field") }
    var borderSubtle: Color { color("color-border") }
    var borderDefault: Color { color("color-border-strong") }
    var borderFocus: Color { color("color-ring") }
    var textPrimary: Color { color("color-text") }
    var textSecondary: Color { color("color-text-2") }
    var textMuted: Color { color("color-text-3") }
    var textDisabled: Color { textMuted }
    var textLink: Color { color("color-info") }
    var brandPrimary: Color { primaryColors[0] }
    var brandOn: Color { color("color-on-primary") }
    var brandSubtle: Color { color("color-accent-soft") }
    var accentPrimary: Color { color("color-accent") }
    var signalPrimary: Color { color("color-accent-text") }
    var signalOn: Color { color("color-on-accent") }
    var signalGlow: Color { skin == .amber ? brandSubtle : .clear }
    var successOn: Color { surface1 }
    var successSolid: Color { color("color-success") }
    var successFg: Color { color("color-success") }
    var successBg: Color { color("color-success-soft") }
    var successGlow: Color { successBg }
    var warningFg: Color { color("color-highlight") }
    var dangerFg: Color { color("color-danger") }
    var dangerBg: Color { color("color-danger-soft") }
    var infoBg: Color { color("color-info-soft") }
    var capsuleSealedBorder: Color { color("color-sealed") }
    var capsuleSealedAccent: Color { capsuleSealedBorder }
    var capsuleOpenedAccent: Color { color("color-opened") }
    var favoriteActive: Color { color("color-favorite") }
    var favoriteInactive: Color { textMuted }
    var brandGradient: LinearGradient { gradient(primaryColors) }
    var gradientSuccessFlow: LinearGradient { gradient([successSolid, capsuleOpenedAccent]) }
    var gradientBrandSubtle: LinearGradient { gradient([brandSubtle, surface1]) }
    var heroGlow: Color { color("color-highlight-soft") }
    var sealedOutline: LinearGradient { gradient([capsuleSealedAccent, borderSubtle]) }
    var openedOutline: LinearGradient { gradient([capsuleOpenedAccent, borderSubtle]) }
    var capsuleSealedGlow: Color { skin == .amber ? brandSubtle : .clear }
    var capsuleOpenedGlow: Color { skin == .amber ? successBg : .clear }

    private func gradient(_ colors: [Color]) -> LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: skin == .paper ? .medium : .bold, design: skin == .paper ? .serif : .rounded)
    }

    var radius: Radii {
        func value(_ key: String) -> CGFloat {
            CGFloat(Double(tokens[key]!.replacingOccurrences(of: "px", with: ""))!)
        }
        return Radii(sm: value("radius-sm"), md: value("radius-md"), lg: value("radius-lg"), full: value("radius-pill"))
    }
    struct Radii {
        let sm: CGFloat, md: CGFloat, lg: CGFloat, full: CGFloat
        var xl: CGFloat { lg }
        var xxl: CGFloat { lg }
    }
}

private struct PaletteKey: EnvironmentKey { static let defaultValue = Theme() }
extension EnvironmentValues {
    var palette: Theme {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

enum Space {
    static let s1 = Theme.size("space-1"), s2 = Theme.size("space-2"), s3 = Theme.size("space-3")
    static let s4 = Theme.size("space-4"), s5 = Theme.size("space-5"), s6 = Theme.size("space-6")
    static let s8 = Theme.size("space-8"), s10 = Theme.size("space-10"), s12 = Theme.size("space-12"), s16 = Theme.size("space-16")
}

enum FontSize {
    static let xs = Theme.size("text-xs"), sm = Theme.size("text-sm"), base = Theme.size("text-base")
    static let lg = Theme.size("text-md"), xl = Theme.size("text-lg"), xxl = Theme.size("text-xl")
    static let xxxl: CGFloat = 30, xxxxl: CGFloat = 36, display: CGFloat = 44
}
