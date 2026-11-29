// ============================================================
// 玻璃胶囊插画：卷起的信 + 火漆 + 霜层 + 内部暖光 + 盖子。
// 首页、开启页、详情倒计时、封存 / 开启动画共用，所有参数都可以动画。
// ============================================================

import SwiftUI

struct CapsuleArt: View {
    var width: CGFloat = 132
    /// 霜的厚度 0…1
    var frost: Double = 0.9
    /// 化霜半径（-0.2 满霜 → 1.3 化尽）
    var hole: Double = -0.2
    /// 内部暖光 0…1
    var glow: Double = 0
    /// 信卷是否可见（封存动画里先空着）
    var scroll: Bool = true
    /// 盖子：0 合上，1 弹开飞走
    var lid: Double = 0
    /// 盖子从上方落下：1 在上方，0 合上（封存动画）
    var lidDrop: Double = 0

    private var height: CGFloat { width * 1.9 }

    var body: some View {
        ZStack {
            // 胶囊里的东西：信卷、暖光——霜着色器作用在这一层
            ZStack {
                Capsule().fill(LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.04), .white.opacity(0.1)],
                                              startPoint: .leading, endPoint: .trailing))
                if scroll { letterRoll.transition(.opacity) }
                Capsule().fill(RadialGradient(colors: [Color(hex: 0xF3B062).opacity(0.85), .clear],
                                              center: UnitPoint(x: 0.5, y: 0.58), startRadius: 0, endRadius: width * 0.75))
                    .opacity(glow)
            }
            .frost(frost, hole: hole)
            .clipShape(Capsule())

            // 玻璃外壳：接缝、高光、描边
            Rectangle().fill(.white.opacity(0.35)).frame(height: 1.5).offset(y: -height * 0.04)
            RoundedRectangle(cornerRadius: 8)
                .fill(LinearGradient(colors: [.white.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom))
                .frame(width: width * 0.12, height: height * 0.45)
                .blur(radius: 1)
                .offset(x: -width * 0.3, y: -height * 0.18)
            Capsule().strokeBorder(.white.opacity(0.38), lineWidth: 1.5)

            // 盖子：上半截的描边
            UnevenRoundedRectangle(topLeadingRadius: width / 2, bottomLeadingRadius: 6, bottomTrailingRadius: 6, topTrailingRadius: width / 2)
                .strokeBorder(.white.opacity(0.42), lineWidth: 1.6)
                .frame(height: height * 0.46)
                .frame(maxHeight: .infinity, alignment: .top)
                .offset(x: -30 * lid, y: -90 * lid - 110 * lidDrop)
                .rotationEffect(.degrees(-18 * lid))
                .opacity(1 - lid - lidDrop * 0.9)
        }
        .frame(width: width, height: height)
        .shadow(color: .black.opacity(0.3), radius: 20, y: 14)
        .accessibilityHidden(true)
    }

    private var letterRoll: some View {
        ZStack {
            RoundedRectangle(cornerRadius: width * 0.08).fill(Color(hex: 0xEFE4CF))
                .shadow(color: .black.opacity(0.25), radius: 5, y: 3)
            VStack(spacing: width * 0.05) {
                ForEach(0..<4, id: \.self) { i in
                    Capsule().fill(Color(hex: 0x3C2814).opacity(0.28)).frame(height: 1.5).padding(.trailing, i == 3 ? width * 0.12 : 0)
                }
                Spacer()
                Circle().fill(RadialGradient(colors: [Color(hex: 0xFFB37A), Color(hex: 0xD9822B)], center: .topLeading, startRadius: 0, endRadius: width * 0.12))
                    .frame(width: width * 0.15)
            }
            .padding(width * 0.1)
        }
        .frame(width: width * 0.48, height: height * 0.5)
        .rotationEffect(.degrees(-3))
        .offset(y: height * 0.06)
    }
}

/// 进度环：从封存到开启走过的比例；最后一小时变暖并随秒呼吸
struct ProgressRing: View {
    var progress: Double
    var warm: Bool
    var size: CGFloat = 360

    var body: some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.18), style: StrokeStyle(lineWidth: 7, dash: [1, 17.1]))
                .padding(-14)
            Circle().stroke(.primary.opacity(0.1), lineWidth: 3)
            Circle().trim(from: 0, to: progress)
                .stroke(LinearGradient(colors: warm ? [.frost, .glow, Color(hex: 0xFF8A3D)] : [Color(hex: 0xBFE8F7), .frostDeep],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: progress)
        }
        .frame(width: size - 28, height: size - 28)
        .phaseAnimator(warm ? [false, true] : [false]) { v, on in
            v.shadow(color: Color.glow.opacity(on ? 0.9 : 0), radius: on ? 12 : 0)
        } animation: { _ in .easeInOut(duration: 0.5) }
    }
}
