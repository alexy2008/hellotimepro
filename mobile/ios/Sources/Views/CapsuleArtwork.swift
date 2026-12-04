import SwiftUI

/// 以 Web 信封和玻璃胶囊的轮廓作图，信纸、封舌和外壳可独立运动。
struct CapsuleArtwork: View, Animatable {
    var palette: Theme
    var code: String?
    var separation: Double
    var letter: Double
    var seal: Double
    var cracked: Bool = false

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { .init(separation, .init(letter, seal)) }
        set { separation = newValue.first; letter = newValue.second.first; seal = newValue.second.second }
    }

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 240, size.height / 142)
            var drawing = context
            drawing.translateBy(x: (size.width - 240 * scale) / 2, y: (size.height - 142 * scale) / 2)
            drawing.scaleBy(x: scale, y: scale)
            if palette.skin == .paper { drawEnvelope(drawing) }
            else { drawCapsule(drawing) }
        }
        .aspectRatio(240.0 / 142, contentMode: .fit)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func drawEnvelope(_ ctx: GraphicsContext) {
        let bounds = CGRect(x: 38, y: 53, width: 164, height: 82)
        let outline = palette.textMuted.opacity(0.56)
        let body = Path(roundedRect: bounds, cornerRadius: 4)
        ctx.fill(body, with: .color(palette.surface3))
        ctx.stroke(body, with: .color(outline), lineWidth: 1.2)

        let tip = 100 - separation * 92
        let flap = line([.init(x: 38, y: 54), .init(x: 120, y: tip), .init(x: 202, y: 54)], closed: true)
        if separation > 0.5 {
            ctx.fill(flap, with: .color(palette.capsuleSealedAccent.opacity(0.44)))
            ctx.stroke(flap, with: .color(outline), lineWidth: 1)
        }
        if letter > 0 {
            var contents = ctx
            contents.opacity = min(1, letter * 2)
            let top = 68 - letter * 49
            let note = Path(roundedRect: CGRect(x: 58, y: top, width: 124, height: 70), cornerRadius: 2)
            contents.fill(note, with: .color(palette.surface1))
            contents.stroke(note, with: .color(outline), lineWidth: 0.9)
            for row in 0..<4 {
                let y = top + 15 + Double(row) * 10
                rule(contents, from: .init(x: 69, y: y), to: .init(x: row == 3 ? 139 : 169, y: y),
                     ink: palette.capsuleSealedAccent.opacity(0.42))
            }
        }

        let pocket = line([.init(x: 38, y: 54), .init(x: 120, y: 103), .init(x: 202, y: 54),
                           .init(x: 202, y: 135), .init(x: 38, y: 135)], closed: true)
        ctx.fill(pocket, with: .color(palette.surface3))
        ctx.stroke(pocket, with: .color(outline), style: StrokeStyle(lineWidth: 1, lineJoin: .round))
        rule(ctx, from: .init(x: 39, y: 134), to: .init(x: 103, y: 94), ink: outline)
        rule(ctx, from: .init(x: 201, y: 134), to: .init(x: 137, y: 94), ink: outline)

        if separation <= 0.5 {
            ctx.fill(flap, with: .color(palette.surface3))
            ctx.stroke(flap, with: .color(outline), style: StrokeStyle(lineWidth: 1, lineJoin: .round))
        }
        if seal > 0 {
            var stamp = ctx
            stamp.opacity = min(1, seal * 2)
            let y = tip - (1 - seal) * 26
            let r = 12 + (1 - seal) * 8
            let wax = Path(ellipseIn: .init(x: 120 - r, y: y - r, width: 2 * r, height: 2 * r))
            stamp.fill(wax, with: .color(palette.capsuleSealedAccent))
            stamp.stroke(Path(ellipseIn: .init(x: 112, y: y - 8, width: 16, height: 16)),
                         with: .color(palette.signalOn.opacity(0.76)), lineWidth: 0.8)
            if cracked {
                stamp.stroke(line([.init(x: 124, y: y - r), .init(x: 117, y: y - 2), .init(x: 122, y: y + 2), .init(x: 116, y: y + r)]),
                             with: .color(palette.surface1), lineWidth: 2)
            }
        }
    }

    private func drawCapsule(_ ctx: GraphicsContext) {
        let colors = CapsuleColors(code)
        let offset = separation * 21
        let seamX = 120.0
        let top = 40 - letter * 29
        let note = Path(roundedRect: .init(x: 100, y: top, width: 40, height: 63), cornerRadius: 4)
        ctx.fill(Path(ellipseIn: .init(x: 49, y: 117, width: 142, height: 11)), with: .color(colors.glow))
        if letter > 0 {
            var contents = ctx
            contents.opacity = min(1, letter * 2)
            contents.fill(note, with: .color(palette.surface1))
            contents.stroke(note, with: .color(colors.accent), lineWidth: 1)
            for row in 0..<3 {
                let y = top + 14 + Double(row) * 9
                rule(contents, from: .init(x: 107, y: y), to: .init(x: row == 2 ? 126 : 133, y: y),
                     ink: palette.textMuted.opacity(0.7))
            }
        }

        let cover = Path { p in
            p.move(to: .init(x: seamX - offset, y: 42)); p.addLine(to: .init(x: 60 - offset, y: 42))
            p.addQuadCurve(to: .init(x: 31 - offset, y: 72), control: .init(x: 31 - offset, y: 42))
            p.addQuadCurve(to: .init(x: 60 - offset, y: 102), control: .init(x: 31 - offset, y: 102))
            p.addLine(to: .init(x: seamX - offset, y: 102)); p.closeSubpath()
        }
        ctx.fill(cover, with: .linearGradient(.init(colors: [colors.light, colors.deep]),
                                              startPoint: .init(x: 0, y: 41), endPoint: .init(x: 0, y: 106)))
        for groove in [103.0, 111.0] {
            rule(ctx, from: .init(x: groove - offset, y: 44), to: .init(x: groove - offset, y: 100), ink: colors.deep.opacity(0.55))
        }
        rule(ctx, from: .init(x: 55 - offset, y: 53), to: .init(x: 92 - offset, y: 53), ink: palette.surface1.opacity(0.58))

        let glass = Path { p in
            p.move(to: .init(x: seamX + offset, y: 42)); p.addLine(to: .init(x: 180 + offset, y: 42))
            p.addQuadCurve(to: .init(x: 209 + offset, y: 72), control: .init(x: 209 + offset, y: 42))
            p.addQuadCurve(to: .init(x: 180 + offset, y: 102), control: .init(x: 209 + offset, y: 102))
            p.addLine(to: .init(x: seamX + offset, y: 102)); p.closeSubpath()
        }
        ctx.fill(glass, with: .linearGradient(.init(colors: [palette.surface1.opacity(0.78), colors.accent.opacity(0.52)]),
                                              startPoint: .init(x: 0, y: 41), endPoint: .init(x: 0, y: 108)))
        ctx.stroke(glass, with: .color(colors.accent), lineWidth: 1.4)
        let scroll = Path(roundedRect: .init(x: 139 + offset, y: 60, width: 44, height: 25), cornerRadius: 5)
        ctx.fill(scroll, with: .color(palette.surface1.opacity(0.8)))
        rule(ctx, from: .init(x: 146 + offset, y: 69), to: .init(x: 176 + offset, y: 69), ink: colors.deep.opacity(0.75))
        rule(ctx, from: .init(x: 146 + offset, y: 76), to: .init(x: 169 + offset, y: 76), ink: colors.deep.opacity(0.65))
        rule(ctx, from: .init(x: 137 + offset, y: 51), to: .init(x: 176 + offset, y: 51), ink: palette.surface1.opacity(0.75))

        var seam = ctx
        seam.opacity = seal
        seam.fill(Path(roundedRect: .init(x: 115, y: 40, width: 10, height: 64), cornerRadius: 5),
                  with: .color(colors.deep))
        seam.fill(Path(ellipseIn: .init(x: 116, y: 68, width: 8, height: 8)), with: .color(palette.surface1))
    }

    private func line(_ points: [CGPoint], closed: Bool = false) -> Path {
        Path { path in
            path.addLines(points)
            if closed { path.closeSubpath() }
        }
    }

    private func rule(_ ctx: GraphicsContext, from: CGPoint, to: CGPoint, ink: Color) {
        ctx.stroke(line([from, to]), with: .color(ink), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
    }
}

struct CapsuleCeremony: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let code: String
    let opening: Bool
    let onFinish: () -> Void
    @State private var separation = 0.0
    @State private var letter = 0.0
    @State private var seal = 1.0
    @State private var cracked = false
    @State private var tilt = 0.0
    @State private var pulse = false

    var body: some View {
        ZStack {
            if palette.skin == .amber {
                Circle().stroke(CapsuleColors(code).accent.opacity(pulse ? 0 : 0.72), lineWidth: 2)
                    .frame(width: 72, height: 72).scaleEffect(pulse ? 2.9 : 0.65).opacity(pulse ? 1 : 0)
            }
            CapsuleArtwork(palette: palette, code: code, separation: separation,
                           letter: letter, seal: seal, cracked: cracked)
                .rotationEffect(.degrees(tilt)).frame(maxWidth: 252)
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
        .task(id: [palette.skin.rawValue, String(reduceMotion)]) { await animate() }
    }

    private func animate() async {
        separation = opening ? 0 : 1
        letter = opening ? 0 : 1
        seal = opening ? 1 : 0
        cracked = false; tilt = 0; pulse = false
        if reduceMotion {
            separation = opening ? 1 : 0
            letter = opening ? 1 : 0
            seal = opening ? 0 : 1
            onFinish()
            return
        }
        do {
            if opening {
                if palette.skin == .paper { cracked = true }
                else {
                    for angle in [-4.0, 4.0, -2.0, 0.0] {
                        withAnimation(.easeInOut(duration: 0.065)) { tilt = angle }
                        try await Task.sleep(for: .milliseconds(65))
                    }
                }
                try await Task.sleep(for: .milliseconds(140))
                withAnimation(.easeInOut(duration: 0.38)) { separation = 1; seal = 0; pulse = true }
                try await Task.sleep(for: .milliseconds(225))
                withAnimation(.easeOut(duration: 0.45)) { letter = 1 }
                try await Task.sleep(for: .milliseconds(445))
            } else {
                try await Task.sleep(for: .milliseconds(120))
                withAnimation(.easeInOut(duration: 0.32)) { letter = 0 }
                try await Task.sleep(for: .milliseconds(295))
                withAnimation(.easeInOut(duration: 0.4)) { separation = 0 }
                try await Task.sleep(for: .milliseconds(360))
                withAnimation(.spring(response: 0.33, dampingFraction: 0.66)) { seal = 1; pulse = true }
                try await Task.sleep(for: .milliseconds(360))
            }
            try Task.checkCancellation()
            onFinish()
        } catch { }
    }
}
