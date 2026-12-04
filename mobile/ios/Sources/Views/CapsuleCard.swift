import SwiftUI

struct CapsuleCard<RightSlot: View>: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let capsule: CapsuleListItem
    var showCreator: Bool = true
    @ViewBuilder var rightSlot: () -> RightSlot

    private var opened: Bool { capsule.isOpened }
    private var paper: Bool { palette.skin == .paper }
    private var accent: Color { opened ? palette.capsuleOpenedAccent : palette.capsuleSealedAccent }
    private var colors: CapsuleColors { CapsuleColors(capsule.code) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            NavigationLink(value: capsule.code) {
                VStack(alignment: .leading, spacing: Space.s3) {
                    if paper { paperLead } else { amberLead }
                    if opened { preview } else { countdown }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("capsule-card")
            Divider().overlay(palette.borderSubtle)
            HStack(spacing: Space.s2) {
                if paper { author }
                else {
                    Label(DateUtil.fmtDateTime(capsule.openAt), systemImage: "calendar")
                        .font(.caption).foregroundStyle(palette.textMuted)
                }
                Spacer(minLength: Space.s2)
                rightSlot()
            }
        }
        .padding(Space.s4)
        .background {
            RoundedRectangle(cornerRadius: palette.radius.lg)
                .fill(palette.surface1)
                .overlay {
                    if !paper {
                        RadialGradient(colors: [colors.glow.opacity(opened ? 0.5 : 0.8), .clear],
                                       center: .topLeading, startRadius: 0, endRadius: 205)
                            .clipShape(RoundedRectangle(cornerRadius: palette.radius.lg))
                    }
                }
        }
        .overlay {
            RoundedRectangle(cornerRadius: palette.radius.lg).strokeBorder(
                paper ? palette.borderDefault : colors.accent.opacity(opened ? 0.58 : 0.36), lineWidth: 1)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: opened)
    }

    private var artwork: some View {
        CapsuleArtwork(palette: palette, code: capsule.code, separation: opened ? 1 : 0,
                       letter: opened ? 1 : 0, seal: opened ? 0 : 1)
    }

    private var paperLead: some View {
        HStack(alignment: .center, spacing: Space.s2) {
            VStack(alignment: .leading, spacing: Space.s3) {
                HStack(spacing: Space.s1) {
                    Text(opened ? "启" : "封")
                        .font(.system(.caption, design: .serif).weight(.semibold))
                        .foregroundStyle(opened ? accent : palette.signalOn)
                        .frame(width: 24, height: 24)
                        .background(opened ? Color.clear : accent, in: RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(accent, lineWidth: 1))
                        .accessibilityHidden(true)
                    Text(opened ? "已开启" : "未开启").foregroundStyle(accent)
                }.font(.caption.weight(.semibold))
                title
                metadata
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            artwork.frame(width: 112)
        }
        .accessibilityIdentifier(opened ? "paper-card-opened" : "paper-card-sealed")
    }

    private var amberLead: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            HStack(alignment: .center) {
                artwork.frame(width: 135)
                Spacer(minLength: Space.s1)
                VStack(alignment: .trailing, spacing: Space.s2) {
                    Label(opened ? "已开启" : "封存中", systemImage: opened ? "envelope.open" : "lock")
                        .font(.caption.weight(.semibold)).foregroundStyle(accent)
                        .padding(.horizontal, Space.s2).padding(.vertical, Space.s1)
                        .background(accent.opacity(0.12), in: Capsule())
                    metadata
                }
            }
            title
            author
        }
        .accessibilityIdentifier(opened ? "amber-card-opened" : "amber-card-sealed")
    }

    private var title: some View {
        Text(capsule.title).font(palette.display(FontSize.lg))
            .foregroundStyle(palette.textPrimary).multilineTextAlignment(.leading).lineLimit(2)
    }

    private var metadata: some View {
        VStack(alignment: paper ? .leading : .trailing, spacing: Space.s1) {
            Text(capsule.code).font(.system(.caption, design: .monospaced))
                .foregroundStyle(palette.textMuted)
            if !capsule.inPlaza { Label("未公开", systemImage: "lock").font(.caption2).foregroundStyle(palette.textMuted) }
        }
    }

    private var author: some View {
        HStack(spacing: Space.s2) {
            if showCreator {
                AvatarView(avatarId: capsule.creator.avatarId, nickname: capsule.creator.nickname, size: 22)
                Text(capsule.creator.nickname).lineLimit(1)
            } else { Text("封存于 \(DateUtil.fmtDate(capsule.createdAt))") }
        }.font(.caption).foregroundStyle(palette.textMuted)
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            if let excerpt = capsule.contentPreview, !excerpt.trimmed.isEmpty {
                Text(excerpt).font(.subheadline).foregroundStyle(palette.textSecondary)
                    .lineLimit(2).multilineTextAlignment(.leading)
            }
            if paper {
                Text("启于 \(DateUtil.fmtDate(capsule.openAt))")
                    .font(.caption).foregroundStyle(accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Space.s2)
    }

    private var countdown: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let cd = DateUtil.countdown(toISO: capsule.openAt, now: context.date)
            let time = "\(DateUtil.pad2(cd.hours)):\(DateUtil.pad2(cd.minutes)):\(DateUtil.pad2(cd.seconds))"
            let value = cd.days > 0 ? "\(cd.days) 天  \(time)" : time
            VStack(alignment: .leading, spacing: Space.s2) {
                if paper {
                    VStack(alignment: .leading, spacing: Space.s1) {
                        Capsule().fill(palette.textMuted.opacity(0.18)).frame(width: 124, height: 4)
                        Capsule().fill(palette.textMuted.opacity(0.13)).frame(width: 94, height: 4)
                    }.accessibilityHidden(true)
                }
                HStack {
                    if paper { Text("距启封").font(.caption).foregroundStyle(palette.textMuted) }
                    Text(value).font(.system(.subheadline, design: .monospaced)).foregroundStyle(accent)
                        .contentTransition(.numericText(countsDown: true))
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: value)
                    if !paper { Text("后开启").font(.caption).foregroundStyle(palette.textMuted) }
                }
                WaitingProgress(value: progress(at: context.date), paper: paper,
                                ink: paper ? accent : colors.accent, track: palette.borderDefault)
                if paper {
                    HStack {
                        Text(DateUtil.fmtDate(capsule.createdAt))
                        Spacer()
                        Text(DateUtil.fmtDate(capsule.openAt))
                    }.font(.caption2.monospacedDigit()).foregroundStyle(palette.textMuted)
                }
            }
        }
    }

    private func progress(at date: Date) -> Double {
        guard let start = DateUtil.parse(capsule.createdAt), let end = DateUtil.parse(capsule.openAt), end > start else { return 0 }
        return min(1, max(0, date.timeIntervalSince(start) / end.timeIntervalSince(start)))
    }
}

struct WaitingProgress: View {
    let value: Double
    let paper: Bool
    let ink: Color
    let track: Color

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                if paper {
                    Canvas { context, size in
                        for tick in 0...30 {
                            let x = size.width * Double(tick) / 30
                            let line = Path { path in
                                path.move(to: .init(x: x, y: 2))
                                path.addLine(to: .init(x: x, y: tick.isMultiple(of: 5) ? 10 : 7))
                            }
                            context.stroke(line, with: .color(Double(tick) / 30 <= value ? ink : track))
                        }
                    }
                    Circle().fill(ink).frame(width: 6, height: 6).offset(x: max(0, min(width - 6, width * value - 3)))
                } else {
                    Capsule().fill(track)
                    Capsule().fill(ink).frame(width: max(4, width * value)).shadow(color: ink.opacity(0.4), radius: 3)
                }
            }
        }.frame(height: paper ? 12 : 4)
        .accessibilityHidden(true)
    }
}

extension CapsuleCard where RightSlot == FavoriteButton {
    init(capsule: CapsuleListItem, showCreator: Bool = true) {
        self.init(capsule: capsule, showCreator: showCreator,
                  rightSlot: { FavoriteButton(id: capsule.id, favoritedByMe: capsule.favoritedByMe, favoriteCount: capsule.favoriteCount) })
    }
}
