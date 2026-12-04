import SwiftUI

/// 与 Web 共用胶囊码的 FNV-1a 色相和 OKLCH 色阶。
struct CapsuleColors {
    private let hue: Double
    private let companion: Double

    init(_ code: String?) {
        if let code, !code.isEmpty {
            let hash = code.utf16.reduce(UInt32(0x811c9dc5)) { ($0 ^ UInt32($1)) &* 0x01000193 }
            hue = Double(hash % 360)
            companion = Double((hash % 360 + 40 + ((hash >> 9) % 41)) % 360)
        } else {
            hue = 68
            companion = 300
        }
    }

    var light: Color { color(0.84, 0.14, hue) }
    var deep: Color { color(0.63, 0.19, hue) }
    var accent: Color { color(0.78, 0.13, companion) }
    var glow: Color { color(0.72, 0.17, hue).opacity(0.34) }

    private func color(_ lightness: Double, _ chroma: Double, _ hue: Double) -> Color {
        let angle = hue * .pi / 180
        let a = chroma * cos(angle), b = chroma * sin(angle)
        func cube(_ x: Double) -> Double { x * x * x }
        let l = cube(lightness + 0.3963377774 * a + 0.2158037573 * b)
        let m = cube(lightness - 0.1055613458 * a - 0.0638541728 * b)
        let s = cube(lightness - 0.0894841775 * a - 1.2914855480 * b)
        return Color(.sRGBLinear,
                     red: 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                     green: -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                     blue: -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
    }
}
