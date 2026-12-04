import SwiftUI

struct CapsuleCountdown: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let countdown: Countdown

    var body: some View {
        let units = [(countdown.days, "天"), (countdown.hours, "时"), (countdown.minutes, "分"), (countdown.seconds, "秒")]
        HStack(alignment: .top, spacing: Space.s1) {
            ForEach(units, id: \.1) { value, label in
                VStack(spacing: Space.s1) {
                    if palette.skin == .paper {
                        Text(DateUtil.pad2(value))
                            .font(.system(.title2, design: .serif).weight(.medium))
                            .contentTransition(.numericText(countsDown: true))
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: value)
                            .foregroundStyle(palette.capsuleSealedAccent)
                            .frame(maxWidth: .infinity, minHeight: 41)
                        Rectangle().fill(palette.borderDefault).frame(height: 1)
                    } else {
                        HStack(spacing: 2) {
                            ForEach(Array(DateUtil.pad2(value).enumerated()), id: \.offset) { _, digit in
                                SplitDigit(digit: digit)
                            }
                        }.frame(maxWidth: .infinity)
                    }
                    Text(label).font(.caption2).foregroundStyle(palette.textMuted)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(value)\(label)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("countdown")
    }
}

private struct SplitDigit: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let digit: Character
    @State private var previous: Character?
    @State private var task: Task<Void, Never>?
    @State private var angle = 0.0
    @State private var completing = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5).fill(palette.surface3)
            number(digit)
            if let previous {
                if !completing { half(previous, top: false) }
                half(completing ? digit : previous, top: !completing)
                    .rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0),
                                      anchor: .center, perspective: 0.55)
            }
            Rectangle().fill(palette.borderDefault).frame(height: 1)
        }
        .frame(minWidth: 14, maxWidth: 27, minHeight: 37, maxHeight: 37)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(palette.borderDefault, lineWidth: 1) }
        .onChange(of: digit) { old, _ in
            task?.cancel()
            previous = nil
            guard !reduceMotion else { return }
            angle = 0
            completing = false
            previous = old
            task = Task {
                do {
                    withAnimation(.easeIn(duration: 0.13)) { angle = -90 }
                    try await Task.sleep(for: .milliseconds(130))
                    completing = true; angle = 86
                    withAnimation(.easeOut(duration: 0.16)) { angle = 0 }
                    try await Task.sleep(for: .milliseconds(160))
                    previous = nil
                } catch { }
            }
        }
        .onDisappear { task?.cancel(); previous = nil }
    }

    private func number(_ value: Character) -> some View {
        Text(String(value))
            .font(.system(.headline, design: .monospaced).weight(.bold))
            .foregroundStyle(palette.signalPrimary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func half(_ value: Character, top: Bool) -> some View {
        number(value).background(palette.surface3)
            .mask(alignment: top ? .top : .bottom) { Rectangle().frame(height: 18.5) }
    }
}
