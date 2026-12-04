// 胶囊详情（移动版）：徽章/码/标题；已开→正文，未开→翻页时钟倒计时 + 到期自动开启轮询；
// 复制 8 位码 / 分享 / 收藏。返回由 NavigationStack 提供（无自定义返回键）。
// = desktop/swiftui CapsuleDetailView（NSPasteboard→UIPasteboard，布局改竖排适配手机）。
import SwiftUI
import UIKit

struct CapsuleDetailView: View {
    @Environment(\.palette) private var palette
    @Environment(AppStore.self) private var store
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let code: String

    @State private var cap: CapsuleDetail?
    @State private var revealing: CapsuleDetail?
    @State private var err: String?
    @State private var loading = true
    @State private var retry = 0
    @State private var missing = false
    @State private var loadedSession: Int?
    @State private var loadedCode: String?
    private struct Request: Equatable {
        let code: String
        let session: Int
        let retry: Int
        let active: Bool
    }
    private var request: Request {
        Request(code: code, session: store.session, retry: retry, active: phase == .active)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s5) {
                if loading {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 280)
                } else if let cap, loadedSession == store.session, loadedCode == code {
                    if let revealing {
                        VStack(spacing: Space.s4) {
                            CapsuleCeremony(code: code, opening: true) {
                                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) {
                                    self.cap = revealing
                                    self.revealing = nil
                                }
                            }
                            Text("时间到了，胶囊正在开启…").font(.subheadline)
                        }
                        .foregroundStyle(palette.textPrimary).cardStyle()
                        .accessibilityIdentifier("capsule-opening-animation")
                    } else {
                        detail(cap)
                    }
                } else {
                    VStack(spacing: Space.s4) {
                        HTAlert(variant: .danger, text: err ?? "胶囊不存在")
                        if !missing { Button("重试") { retry += 1 }.buttonStyle(.ht(.primary)).accessibilityIdentifier("detail-retry") }
                        Button("去输入码") { store.selectTab(.open) }.buttonStyle(.ht(.ghost, .md))
                    }
                    .frame(maxWidth: .infinity).padding(.top, Space.s12)
                }
            }
            .padding(.horizontal, Space.s4)
            .padding(.vertical, Space.s5)
        }
        .background(palette.surface0)
        .navigationTitle(cap?.code ?? "胶囊")
        .navigationBarTitleDisplayMode(.inline)
        .mobileAppearance()
        .task(id: request) { await loadAndWatch(request) }
    }

    @ViewBuilder
    private func detail(_ c: CapsuleDetail) -> some View {
        let opened = c.isOpened
        VStack(alignment: .leading, spacing: Space.s5) {
            // 徽章行（Wrap 避免溢出）
            HStack(spacing: Space.s2) {
                badge(opened ? "已开启" : "未开启", color: opened ? palette.capsuleOpenedAccent : palette.capsuleSealedAccent)
                badge(c.inPlaza ? "广场公开" : "未公开", color: palette.signalPrimary)
                Text(c.code).font(.system(size: FontSize.sm, weight: .semibold, design: .monospaced)).foregroundStyle(palette.textLink)
            }
            Text("创建于 \(DateUtil.fmtDateTime(c.createdAt))").font(.system(size: FontSize.xs)).foregroundStyle(palette.textMuted)

            Text(c.title).font(palette.display(FontSize.xxxl)).foregroundStyle(palette.textPrimary)
                .accessibilityIdentifier("capsule-detail")

            if opened, let content = c.content {
                openedLetter(c, content: content)
                    .transition(reduceMotion ? .identity : .opacity.combined(with: .offset(y: 16)))
            } else {
                sealed(c)
            }

            footer(c)

            if !opened {
                HTAlert(variant: .info, text: "未开启的胶囊仅显示标题与倒计时，内容将在开启后公开。")
            } else if c.inPlaza {
                HTAlert(variant: .success, text: "这条胶囊已在广场公开，任何人都可以通过广场或 8 位码访问。")
            }
        }
    }

    private func openedLetter(_ capsule: CapsuleDetail, content: String) -> some View {
        let paper = palette.skin == .paper
        return VStack(alignment: .leading, spacing: Space.s4) {
            CapsuleArtwork(palette: palette, code: capsule.code, separation: 1, letter: 1, seal: 0)
                .frame(width: 146).frame(maxWidth: .infinity)
            HStack {
                Text("开启于 \(DateUtil.fmtDateTime(capsule.openAt))")
                    .font(.caption.monospacedDigit()).foregroundStyle(palette.textMuted)
                Spacer()
                Text("启").font(.system(.title3, design: .serif).weight(.semibold))
                    .foregroundStyle(palette.capsuleOpenedAccent)
                    .padding(Space.s2)
                    .overlay { RoundedRectangle(cornerRadius: paper ? 4 : 18).strokeBorder(palette.capsuleOpenedAccent) }
                    .rotationEffect(.degrees(paper ? -8 : -13)).accessibilityHidden(true)
            }
            Divider()
            Text(content)
                .font(paper ? .system(.body, design: .serif) : .body)
                .foregroundStyle(palette.textPrimary).lineSpacing(7)
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("detail-content")
        }
        .padding(Space.s4)
        .background(palette.surface1, in: RoundedRectangle(cornerRadius: palette.radius.lg))
        .overlay(alignment: .top) {
            if !paper {
                Canvas { context, size in
                    for x in stride(from: -10.0, to: size.width, by: 14) {
                        let stripe = Path { p in
                            p.move(to: .init(x: x, y: 5)); p.addLine(to: .init(x: x + 8, y: 0))
                        }
                        context.stroke(stripe, with: .color(palette.accentPrimary.opacity(0.6)), lineWidth: 2)
                    }
                }
                .frame(height: 5).padding(.horizontal, palette.radius.lg)
                .accessibilityHidden(true)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: palette.radius.lg).strokeBorder(palette.borderDefault))
    }

    private func sealed(_ c: CapsuleDetail) -> some View {
        let paper = palette.skin == .paper
        return VStack(spacing: Space.s4) {
            CapsuleArtwork(palette: palette, code: c.code, separation: 0, letter: 0, seal: 1)
                .frame(maxWidth: 244)
            Text("还没到开启的时候")
                .font(palette.display(FontSize.lg)).foregroundStyle(palette.textPrimary)
                .multilineTextAlignment(.center)
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let cd = DateUtil.countdown(toISO: c.openAt, now: ctx.date)
                CapsuleCountdown(countdown: cd)
                if let start = DateUtil.parse(c.createdAt), let end = DateUtil.parse(c.openAt), end > start {
                    let progress = min(1, max(0, ctx.date.timeIntervalSince(start) / end.timeIntervalSince(start)))
                    WaitingProgress(value: progress, paper: paper, ink: palette.capsuleSealedAccent, track: palette.borderDefault)
                }
                if cd.expired { Text("时间到了，胶囊正在开启…").font(.footnote) }
            }
            Text("开启于 \(DateUtil.fmtDateTime(c.openAt))")
                .foregroundStyle(palette.textSecondary).font(.footnote).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(Space.s4)
        .background(palette.surface1, in: RoundedRectangle(cornerRadius: palette.radius.lg))
        .overlay(RoundedRectangle(cornerRadius: palette.radius.lg)
            .strokeBorder(palette.capsuleSealedBorder.opacity(0.4)))
    }

    private func footer(_ c: CapsuleDetail) -> some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            HStack(spacing: Space.s2) {
                Text("来自").font(.system(size: FontSize.sm)).foregroundStyle(palette.textSecondary)
                AvatarView(avatarId: c.creator.avatarId, nickname: c.creator.nickname, size: 28)
                Text(c.creator.nickname).font(.system(size: FontSize.sm, weight: .semibold)).foregroundStyle(palette.textPrimary)
            }
            CapsuleCopyActions(code: c.code)
            FavoriteButton(id: c.id, favoritedByMe: c.favoritedByMe, favoriteCount: c.favoriteCount, size: .md) { fav, count in
                guard let latest = cap, latest.id == c.id else { return }
                cap = CapsuleDetail(id: latest.id, code: latest.code, title: latest.title, creator: latest.creator,
                                    openAt: latest.openAt, createdAt: latest.createdAt, inPlaza: latest.inPlaza,
                                    favoriteCount: count, isOpened: latest.isOpened, favoritedByMe: fav, content: latest.content)
            }

        }
        .padding(.top, Space.s2)
    }

    private func badge(_ text: String, color: Color) -> some View {
        let shape = palette.skin == .paper
            ? AnyShape(RoundedRectangle(cornerRadius: palette.radius.sm))
            : AnyShape(Capsule())
        return Text(text).font(.system(size: FontSize.xs, weight: .semibold)).foregroundStyle(color)
            .padding(.vertical, Space.s1).padding(.horizontal, Space.s2)
            .background(color.opacity(0.12), in: shape)
    }

    private func loadAndWatch(_ selected: Request) async {
        guard selected.active else { return }
        loading = true
        revealing = nil
        err = nil
        missing = false
        var handedOff = store.takeChecked(code.uppercased())
        var attempts = 0
        while !Task.isCancelled {
            do {
                let data: CapsuleDetail
                if let cached = handedOff { data = cached; handedOff = nil }
                else { data = try await store.api.capsule(byCode: code.uppercased()) }
                guard !Task.isCancelled, selected == request else { return }
                let revealed = loadedSession == selected.session && loadedCode == selected.code
                    && cap?.id == data.id && cap?.isOpened == false && data.isOpened
                loadedSession = selected.session
                loadedCode = selected.code
                if revealed && !reduceMotion {
                    revealing = data
                    loading = false
                    return
                }
                cap = data
                loading = false
                guard !data.isOpened, let instant = DateUtil.parse(data.openAt) else { return }
                let wait = instant.timeIntervalSinceNow
                attempts = wait > 0 ? 0 : attempts + 1
                try await Task.sleep(for: .seconds(wait > 0 ? min(wait + 0.2, 86_400) : Double(min(attempts, 5))))
            } catch {
                guard !Task.isCancelled, selected == request else { return }
                cap = nil
                loading = false
                missing = (error as? APIError)?.isMissing == true
                err = missing ? CodeUtil.missingText + "。它也可能已经被作者删除了。" : "读取胶囊失败，请稍后再试"
                return
            }
        }
    }

}
