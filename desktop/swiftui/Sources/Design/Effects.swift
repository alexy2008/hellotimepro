// ============================================================
// 动效积木：霜着色器的可动画包装、流动的网格渐变背景、正文逐行显现。
// ============================================================

import SwiftUI

/// 霜：把 Metal 着色器包成可动画的修饰器（withAnimation 时 amount / hole 会被逐帧插值）
struct FrostEffect: ViewModifier, Animatable {
    var amount: Double
    var hole: Double = -0.2
    var light: CGPoint = CGPoint(x: -999, y: -999)

    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(amount, hole) }
        set { amount = newValue.first; hole = newValue.second }
    }

    func body(content: Content) -> some View {
        content.layerEffect(
            ShaderLibrary.frost(.boundingRect, .float(amount), .float2(light), .float(hole)),
            maxSampleOffset: CGSize(width: 24, height: 24),
            isEnabled: amount > 0.001
        )
    }
}

extension View {
    func frost(_ amount: Double, hole: Double = -0.2, light: CGPoint = CGPoint(x: -999, y: -999)) -> some View {
        modifier(FrostEffect(amount: amount, hole: hole, light: light))
    }
}

/// 窗口背景：缓慢流动的 3×3 网格渐变，玻璃才有东西可以折射
struct MeshBackground: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let dark: [Color] = [
        Color(hex: 0x0B1A26), Color(hex: 0x123A52), Color(hex: 0x0D1F3A),
        Color(hex: 0x0F3340), Color(hex: 0x1B4D6B), Color(hex: 0x1A2A55),
        Color(hex: 0x2B2218), Color(hex: 0x3A2A1C), Color(hex: 0x0A1520),
    ]
    private static let light: [Color] = [
        Color(hex: 0xE6F2F8), Color(hex: 0xCFE8F3), Color(hex: 0xE3E8F6),
        Color(hex: 0xD8EEF0), Color(hex: 0xBFE1EE), Color(hex: 0xDCE3F5),
        Color(hex: 0xFBE7D2), Color(hex: 0xF6DCC2), Color(hex: 0xE8EEF3),
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: reduceMotion)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let w = { (period: Double, amp: Double) in Float(amp * sin(t / period)) }
            MeshGradient(width: 3, height: 3, points: [
                [0, 0], [0.5 + w(11, 0.12), 0], [1, 0],
                [0, 0.5 + w(13, 0.1)], [0.5 + w(7, 0.15), 0.5 + w(9, 0.12)], [1, 0.5 + w(10, 0.1)],
                [0, 1], [0.5 + w(12, 0.14), 1], [1, 1],
            ], colors: scheme == .dark ? Self.dark : Self.light)
        }
        .ignoresSafeArea()
    }
}

/// 正文逐行显现：每行由模糊、下沉到清晰、归位，前后错开
struct LineReveal: TextRenderer, Animatable {
    var progress: Double
    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        let n = max(layout.count, 1)
        for (i, line) in layout.enumerated() {
            // 第 i 行在 [i/(n+1), (i+2)/(n+1)] 区间里走完
            let start = Double(i) / Double(n + 1)
            let local = min(1, max(0, (progress - start) * Double(n + 1) / 2))
            var c = ctx
            c.opacity = local
            c.addFilter(.blur(radius: (1 - local) * 6))
            c.translateBy(x: 0, y: (1 - local) * 8)
            c.draw(line)
        }
    }
}
