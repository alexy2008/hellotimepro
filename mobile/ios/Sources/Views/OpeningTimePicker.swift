import SwiftUI

struct OpeningTimePicker: View {
    @Environment(\.palette) private var palette
    @Binding var value: Date
    @State private var expanded = false
    @State private var hint: String?
    @State private var minuteHand = false
    @State private var previousMinute: Int?

    private var calendar: Calendar { .current }
    private var bounds: ClosedRange<Date> { DateUtil.openBounds() }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            Button {
                expanded.toggle()
                hint = nil
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: Space.s1) {
                        Text(DateUtil.fmtDateTime(DateUtil.iso(from: value))).fontWeight(.semibold)
                        let cd = DateUtil.countdown(toDate: value)
                        Text("还有 \(cd.days) 天 \(cd.hours) 小时 \(cd.minutes) 分钟")
                            .font(.footnote).foregroundStyle(palette.textMuted)
                    }
                    Spacer()
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                }
                .padding(Space.s3).background(palette.surface3, in: RoundedRectangle(cornerRadius: palette.radius.md))
                .foregroundStyle(palette.textPrimary)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("create-openat")

            if expanded {
                timeline
                DatePicker("日历", selection: Binding(get: { DateUtil.clampOpen(value) }, set: chooseDay),
                           in: bounds, displayedComponents: .date)
                    .datePickerStyle(.graphical).labelsHidden()
                    .accessibilityIdentifier("openat-calendar")
                if palette.skin == .amber { clock }
                HStack {
                    adjust("hourglass", "提前一小时", -3600)
                    adjust("minus", "提前一分钟", -60)
                    Text(value, format: .dateTime.hour().minute()).monospacedDigit().frame(maxWidth: .infinity)
                    adjust("plus", "推后一分钟", 60)
                    adjust("clock.arrow.circlepath", "推后一小时", 3600)
                }
                if let hint { Text(hint).font(.footnote).foregroundStyle(palette.signalPrimary) }
                Button("就这一刻") { expanded = false }.buttonStyle(.ht(.primary, .md, fullWidth: true))
                    .accessibilityIdentifier("openat-confirm")
            }
        }
    }

    private var timeline: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text(palette.skin == .paper ? "时间标尺" : "十年星轨")
                .font(.footnote.weight(.semibold)).foregroundStyle(palette.signalPrimary)
            let lower = bounds.lowerBound
            let upper = bounds.upperBound
            GeometryReader { geometry in
                let width = max(1, geometry.size.width - 16)
                let fraction = min(1, max(0, value.timeIntervalSince(lower) / upper.timeIntervalSince(lower)))
                ZStack(alignment: .leading) {
                    if palette.skin == .amber {
                        Path { path in
                            path.move(to: CGPoint(x: 8, y: 20))
                            path.addQuadCurve(to: CGPoint(x: width + 8, y: 20), control: CGPoint(x: width / 2, y: 0))
                        }
                        .stroke(palette.accentPrimary.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
                    } else {
                        HStack {
                            ForEach(0..<21) { index in
                                Rectangle().fill(palette.borderDefault).frame(width: 1, height: index.isMultiple(of: 5) ? 14 : 7)
                                if index < 20 { Spacer(minLength: 0) }
                            }
                        }.padding(.horizontal, 8)
                    }
                    Circle().fill(palette.accentPrimary).frame(width: 16, height: 16).offset(x: width * fraction)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { event in
                    let fraction = min(1, max(0, (event.location.x - 8) / width))
                    chooseDay(lower.addingTimeInterval(upper.timeIntervalSince(lower) * fraction))
                })
            }
            .frame(height: 35)
            .accessibilityHidden(true)

            let first = calendar.component(.year, from: lower)
            let last = calendar.component(.year, from: upper)
            ScrollView(.horizontal) {
                HStack(spacing: Space.s2) {
                    ForEach(first...last, id: \.self) { year in
                        let current = calendar.component(.year, from: value)
                        Button(String(year)) {
                            if let date = calendar.date(byAdding: .year, value: year - current, to: value) { choose(date) }
                        }
                        .buttonStyle(.ht(current == year ? .primary : .ghost, .sm))
                    }
                }
            }.scrollIndicators(.hidden)
        }
        .accessibilityIdentifier(palette.skin == .paper ? "paper-ruler" : "amber-orbit")
    }

    private var clock: some View {
        let hour = calendar.component(.hour, from: value)
        let minute = calendar.component(.minute, from: value)
        return VStack(spacing: Space.s2) {
            HStack {
                Button("时 \(DateUtil.pad2(hour))") { minuteHand = false }
                    .buttonStyle(.ht(minuteHand ? .ghost : .primary, .sm))
                Button("分 \(DateUtil.pad2(minute))") { minuteHand = true }
                    .buttonStyle(.ht(minuteHand ? .primary : .ghost, .sm))
                Button(hour < 12 ? "上午" : "下午") {
                    choose(calendar.date(bySettingHour: (hour + 12) % 24, minute: minute, second: 0, of: value) ?? value)
                }.buttonStyle(.ht(.ghost, .sm))
            }
            GeometryReader { proxy in
                let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
                ZStack {
                    Circle().fill(palette.surface3).overlay { Circle().stroke(palette.accentPrimary, lineWidth: 1) }
                    ForEach(1...12, id: \.self) { digit in
                        Text(String(digit)).font(.caption).foregroundStyle(palette.textSecondary)
                            .position(point(Double(digit) / 12, radius: 77, center: center))
                    }
                    Path { p in
                        p.move(to: center)
                        p.addLine(to: point((Double(hour) + Double(minute) / 60) / 12, radius: 45, center: center))
                    }.stroke(palette.accentPrimary, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    Path { p in
                        p.move(to: center)
                        p.addLine(to: point(Double(minute) / 60, radius: 64, center: center))
                    }.stroke(palette.textSecondary, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    Circle().fill(palette.accentPrimary).frame(width: 8, height: 8).position(center)
                    Text(value.formatted(.dateTime.day())).font(.caption2)
                        .foregroundStyle(palette.textMuted).position(x: center.x + 45, y: center.y)
                }
                .contentShape(Circle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { event in
                    let a = atan2(event.location.x - center.x, center.y - event.location.y)
                    let turns = (a / (2 * .pi) + 1).truncatingRemainder(dividingBy: 1)
                    if minuteHand {
                        let target = Int((turns * 60).rounded()) % 60
                        if let previousMinute {
                            var delta = target - previousMinute
                            if delta > 30 { delta -= 60 }
                            if delta < -30 { delta += 60 }
                            choose(value.addingTimeInterval(Double(delta) * 60))
                        } else {
                            choose(calendar.date(bySettingHour: hour, minute: target, second: 0, of: value) ?? value)
                        }
                        previousMinute = target
                    } else {
                        let target = Int((turns * 12).rounded()) % 12 + (hour >= 12 ? 12 : 0)
                        choose(calendar.date(bySettingHour: target, minute: minute, second: 0, of: value) ?? value)
                    }
                }.onEnded { _ in minuteHand = true; previousMinute = nil })
            }
            .frame(width: 184, height: 184)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("琥珀时钟表盘")
            .accessibilityIdentifier("amber-clock")
        }
        .frame(maxWidth: .infinity)
    }

    private func point(_ turns: Double, radius: CGFloat, center: CGPoint) -> CGPoint {
        let angle = turns * 2 * Double.pi
        return CGPoint(x: center.x + sin(angle) * radius, y: center.y - cos(angle) * radius)
    }

    private func adjust(_ icon: String, _ label: String, _ seconds: TimeInterval) -> some View {
        Button { choose(value.addingTimeInterval(seconds)) } label: {
            Image(systemName: icon).frame(minWidth: 40, minHeight: 40)
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }

    private func chooseDay(_ date: Date) {
        let time = calendar.dateComponents([.hour, .minute, .second], from: value)
        choose(calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0,
                             second: time.second ?? 0, of: date) ?? date)
    }

    private func choose(_ date: Date) {
        hint = date < bounds.lowerBound ? "已到最早开启时间" : date > bounds.upperBound ? "已到最晚开启时间" : nil
        value = DateUtil.clampOpen(date)
    }
}
