// ============================================================
// 自绘开启时间选择器（不用系统 DatePicker）：
// - 时间刻度尺：Canvas 画刻度，DragGesture 拖把手；刻度按对数排布，1 分钟到 10 年都能一手拖到；
//   靠近整刻度时磁吸，并让触控板轻震（NSHapticFeedbackManager）；把手是 Liquid Glass 胶囊，拖动时拉伸。
// - 精确微调：自绘月历 + 时分滚轮（▲▼ 或上下拖动）。
// 边界照契约：≥ 此刻 + 60 秒、≤ 此刻 + 10 个日历年。
// ============================================================

import SwiftUI
import AppKit
import HelloTimeKit

enum RulerScale {
    static let labels = ["1 分", "1 小时", "1 天", "1 周", "1 个月", "半年", "1 年", "3 年", "5 年", "10 年"]
    static var segments: Int { labels.count - 1 }

    static func anchors(_ now: Date = .now) -> [Double] {
        [60, 3600, 86400, 7 * 86400, 30 * 86400, 182 * 86400,
         Fmt.addCalendarYears(now, 1).timeIntervalSince(now), Fmt.addCalendarYears(now, 3).timeIntervalSince(now),
         Fmt.addCalendarYears(now, 5).timeIntervalSince(now), Fmt.addCalendarYears(now, 10).timeIntervalSince(now)]
    }

    static func seconds(at p: Double) -> Double {
        let a = anchors(), n = Double(segments)
        let p = min(1, max(0, p))
        let i = min(segments - 1, Int(p * n))
        let t = p * n - Double(i)
        return exp(log(a[i]) + (log(a[i + 1]) - log(a[i])) * t)
    }

    static func position(of seconds: Double) -> Double {
        let a = anchors()
        let s = min(a[segments], max(a[0], seconds))
        for i in 0..<segments where s <= a[i + 1] {
            return (Double(i) + (log(s) - log(a[i])) / (log(a[i + 1]) - log(a[i]))) / Double(segments)
        }
        return 1
    }

    /// 取整：一小时内到分钟，一天内到 5 分钟，更远到整点
    static func round(_ d: Date, now: Date = .now) -> Date {
        let cal = Calendar.current
        let left = d.timeIntervalSince(now)
        var c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: d)
        if left >= 86400 { c.minute = 0 } else if left >= 3600 { c.minute = (c.minute! + 2) / 5 * 5 }
        return cal.date(from: c) ?? d
    }

    static func clamp(_ d: Date) -> Date { min(CreateModel.maxOpen(), max(CreateModel.minOpen().addingTimeInterval(1), d)) }
}

struct TimeRuler: View {
    @Environment(AppModel.self) private var model
    @State private var dragging = false
    @State private var lastSnap: Int?

    var body: some View {
        let cm = model.create
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            GeometryReader { g in
                let w = g.size.width
                let p = RulerScale.position(of: cm.openAt.timeIntervalSinceNow)
                ZStack(alignment: .topLeading) {
                    Canvas { ctx, size in
                        let segs = RulerScale.segments
                        for i in 0...segs {
                            let x = CGFloat(i) / CGFloat(segs) * size.width
                            ctx.fill(Path(CGRect(x: x - 0.5, y: 18, width: 1, height: 14)), with: .color(.secondary))
                            if i < segs {
                                for k in 1..<5 {
                                    let xx = x + CGFloat(k) / 5 / CGFloat(segs) * size.width
                                    ctx.fill(Path(CGRect(x: xx - 0.5, y: 22, width: 1, height: 8)), with: .color(.secondary.opacity(0.6)))
                                }
                            }
                        }
                    }
                    .frame(height: 40)
                    Capsule().fill(.primary.opacity(0.12)).frame(height: 6).offset(y: 40)
                    Capsule().fill(LinearGradient(colors: [.frost, .frost.mix(with: .glow, by: 0.5), .glow], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(6, w * p), height: 6).offset(y: 40)
                    ForEach(0...RulerScale.segments, id: \.self) { i in
                        let x = CGFloat(i) / CGFloat(RulerScale.segments) * w
                        Text(RulerScale.labels[i])
                            .font(.system(size: 11, weight: abs(Double(i) / Double(RulerScale.segments) - p) < 0.004 ? .semibold : .regular))
                            .foregroundStyle(abs(Double(i) / Double(RulerScale.segments) - p) < 0.004 ? .primary : .tertiary)
                            .fixedSize()
                            .position(x: x, y: 62)
                    }
                    // 把手：玻璃胶囊，拖动时拉伸；上方气泡显示「N 后」
                    ZStack {
                        Capsule().fill(.clear).frame(width: dragging ? 44 : 30, height: 28)
                            .glassEffect(.regular.interactive(), in: .capsule)
                            .scaleEffect(y: dragging ? 0.88 : 1)
                        Text("\(Fmt.span(cm.openAt.timeIntervalSinceNow))后")
                            .font(.caption.weight(.semibold)).fixedSize()
                            .padding(.horizontal, 10).padding(.vertical, 3)
                            .glassEffect(.regular, in: .capsule)
                            .offset(y: -34)
                    }
                    .position(x: w * p, y: 43)
                    .animation(.spring(duration: 0.25), value: dragging)
                }
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        dragging = true
                        var pos = Double(v.location.x / w)
                        var snapped: Int?
                        for i in 0...RulerScale.segments where abs(pos - Double(i) / Double(RulerScale.segments)) < 0.012 {
                            pos = Double(i) / Double(RulerScale.segments)
                            snapped = i
                        }
                        if let s = snapped, s != lastSnap {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        }
                        lastSnap = snapped
                        cm.setOpenAt(RulerScale.clamp(RulerScale.round(Date().addingTimeInterval(RulerScale.seconds(at: pos)))))
                    }
                    .onEnded { _ in dragging = false; lastSnap = nil })
            }
            .frame(height: 76)
        }
        .padding(.top, 40)
        .padding(.horizontal, 6)
        .accessibilityElement()
        .accessibilityLabel("开启时间")
        .accessibilityValue(Fmt.full(cm.openAt))
        .accessibilityAdjustableAction { dir in
            let step: TimeInterval = 86400
            cm.setOpenAt(RulerScale.clamp(cm.openAt.addingTimeInterval(dir == .increment ? step : -step)))
        }
    }
}

/// 精确微调：自绘月历 + 时分滚轮
struct FineTunePanel: View {
    @Environment(AppModel.self) private var model
    @State private var month = Date()
    private let cal = Calendar.current

    var body: some View {
        let cm = model.create
        VStack(spacing: 10) {
            HStack {
                Button { month = cal.date(byAdding: .month, value: -1, to: month)! } label: { Image(systemName: "chevron.left") }
                Spacer()
                Text("\(cal.component(.year, from: month)) 年 \(cal.component(.month, from: month)) 月").font(.headline)
                Spacer()
                Button { month = cal.date(byAdding: .month, value: 1, to: month)! } label: { Image(systemName: "chevron.right") }
            }
            .buttonStyle(.borderless)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
                ForEach(["日", "一", "二", "三", "四", "五", "六"], id: \.self) { Text($0).font(.caption).foregroundStyle(.tertiary) }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day { dayButton(day, cm) } else { Color.clear.frame(height: 30) }
                }
            }
            HStack(spacing: 8) {
                Wheel(value: cal.component(.hour, from: cm.openAt), range: 0...23) { set(hour: $0) }
                Text(":").font(.system(size: 28, weight: .light))
                Wheel(value: cal.component(.minute, from: cm.openAt), range: 0...59, step: 5) { set(minute: $0) }
            }
            Text(Fmt.full(cm.openAt)).font(.caption).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 300)
        .onAppear { month = cm.openAt }
    }

    private var cells: [Date?] {
        let first = cal.date(from: cal.dateComponents([.year, .month], from: month))!
        let lead = cal.component(.weekday, from: first) - 1
        let days = cal.range(of: .day, in: .month, for: first)!.count
        return Array(repeating: nil, count: lead) + (0..<days).map { cal.date(byAdding: .day, value: $0, to: first)! }
    }

    private func dayButton(_ day: Date, _ cm: CreateModel) -> some View {
        let selected = cal.isDate(day, inSameDayAs: cm.openAt)
        let end = cal.date(bySettingHour: 23, minute: 59, second: 0, of: day)!
        let disabled = end < CreateModel.minOpen() || day > CreateModel.maxOpen()
        return Button {
            let c = cal.dateComponents([.hour, .minute], from: cm.openAt)
            let d = cal.date(bySettingHour: c.hour!, minute: c.minute!, second: 0, of: day)!
            cm.setOpenAt(RulerScale.clamp(d))
        } label: {
            Text("\(cal.component(.day, from: day))").monospacedDigit()
                .frame(maxWidth: .infinity, minHeight: 30)
                .background(selected ? Color.frost : .clear, in: .rect(cornerRadius: 8))
                .foregroundStyle(selected ? AnyShapeStyle(Color.black.opacity(0.85)) : (disabled ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary)))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(cal.isDateInToday(day) ? Color.secondary : .clear))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    private func set(hour: Int? = nil, minute: Int? = nil) {
        let cm = model.create
        let c = cal.dateComponents([.hour, .minute], from: cm.openAt)
        let d = cal.date(bySettingHour: hour ?? c.hour!, minute: minute ?? c.minute!, second: 0, of: cm.openAt)!
        cm.setOpenAt(RulerScale.clamp(d))
    }
}

/// 时分滚轮：▲▼ 或上下拖动
struct Wheel: View {
    let value: Int
    let range: ClosedRange<Int>
    var step = 1
    let onChange: (Int) -> Void
    @State private var dragBase: Int?

    var body: some View {
        VStack(spacing: 0) {
            Button { bump(1) } label: { Image(systemName: "chevron.up") }.buttonStyle(.borderless)
            Text(Fmt.pad2(value)).font(.system(size: 30, weight: .light)).monospacedDigit()
                .contentTransition(.numericText()).animation(.snappy, value: value)
            Button { bump(-1) } label: { Image(systemName: "chevron.down") }.buttonStyle(.borderless)
        }
        .padding(.horizontal, 10)
        .background(.primary.opacity(0.05), in: .rect(cornerRadius: 12))
        .gesture(DragGesture(minimumDistance: 4)
            .onChanged { v in
                let base = dragBase ?? value
                dragBase = base
                let n = base - Int(v.translation.height / 12) * step
                let span = range.count
                onChange(((n - range.lowerBound) % span + span) % span + range.lowerBound)
            }
            .onEnded { _ in dragBase = nil })
        .help("点 ▲▼ 或上下拖动")
    }

    private func bump(_ d: Int) {
        let span = range.count
        let n = value - value % step + d * step
        onChange(((n - range.lowerBound) % span + span) % span + range.lowerBound)
    }
}
