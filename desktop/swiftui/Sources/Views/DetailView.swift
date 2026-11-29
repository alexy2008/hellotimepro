// ============================================================
// 胶囊详情：倒计时 → 开启 → 一封「光」玻璃信。
// - 倒计时：进度环围着胶囊，数字向下滚动（numericText(countsDown:)）；最后 1 小时环变暖并呼吸，
//   霜随剩余时间变薄、暖光透出；归零那一刻自动开启（以服务端 isOpened 为准，CapsuleLoader.awaitOpened）。
// - 开启四拍：环闪光收起 → 化霜（着色器从中心向外推）+ 水滴 → 盖子弹开、胶囊退场 → 信展开、正文逐行显现。
//   点击任意处跳过；减少动态效果时直接显示全文。
// 对照 react-ts 的 hooks/useCapsule.ts 与 skins/amber/CapsulePages.tsx。
// ============================================================

import SwiftUI
import HelloTimeKit

struct DetailView: View {
    let route: CapsuleRoute
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var loader: CapsuleLoader

    enum Phase { case loading, sealed, opening, opened }
    @State private var phase: Phase = .loading
    // 开启动画的各个量
    @State private var ringOut = false
    @State private var glow = 0.0
    @State private var hole = -0.2
    @State private var lid = 0.0
    @State private var away = false
    @State private var drops = false
    @State private var letterIn = false
    @State private var reveal = 0.0
    @State private var openTask: Task<Void, Never>?
    // 收藏
    @State private var favBusy = false
    @State private var burst = 0

    init(route: CapsuleRoute) {
        self.route = route
        _loader = State(initialValue: CapsuleLoader(code: route.code, api: AppModel.shared.api))
    }

    var body: some View {
        Group {
            switch loader.status {
            case .loading: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .missing:
                EmptyState(title: "找不到这枚胶囊", text: "这枚胶囊不存在。也许是码抄错了一位，也许它已经被作者删除了。") {
                    Button("换个码试试") { model.go(.open) }.buttonStyle(.glass)
                }
            case .error:
                EmptyState(title: "暂时无法加载这枚胶囊", text: "请稍后重试。") {
                    Button { Task { await loader.load() } } label: { Label("重试", systemImage: "arrow.clockwise") }.buttonStyle(.glass)
                }
            case .ok:
                if let c = loader.capsule { content(c) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { MeshBackground() }
        .navigationTitle(loader.capsule?.title ?? "胶囊")
        .task {
            await loader.load()
            guard let c = loader.capsule else { return }
            if c.isOpened {
                if route.play && !reduceMotion { startOpening(fetch: false) } else { finish() }
            } else {
                phase = .sealed
            }
        }
        .onAppear { model.viewingCode = route.code }
        .onDisappear {
            openTask?.cancel()
            if model.viewingCode == route.code { model.viewingCode = nil }
        }
    }

    // MARK: 布局

    private func content(_ c: CapsuleDetail) -> some View {
        HStack(alignment: .top, spacing: 20) {
            stage(c)
            side(c).frame(width: 320)
        }
        .padding(.horizontal, 22).padding(.vertical, 8)
    }

    private func stage(_ c: CapsuleDetail) -> some View {
        ZStack {
            if !letterIn {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    sealedScene(c, now: ctx.date)
                }
            }
            if drops { DropsView().allowsHitTesting(false) }
            if letterIn {
                GeometryReader { g in
                    ScrollView {
                        LetterView(c: c, reveal: reveal)
                            .padding(28)
                            .frame(maxWidth: .infinity, minHeight: g.size.height)
                    }
                }
                .transition(.asymmetric(insertion: .modifier(active: UnfoldEffect(angle: -88, scale: 0.4, opacity: 0), identity: UnfoldEffect(angle: 0, scale: 1, opacity: 1)),
                                        removal: .opacity))
            }
            if phase == .opening {
                Text("点击任意处跳过").font(.caption).foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(14)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassPanel(22)
        .contentShape(.rect)
        .onTapGesture { if phase == .opening { finish() } }
    }

    private func sealedScene(_ c: CapsuleDetail, now: Date) -> some View {
        let cd = Fmt.countdown(to: c.openAt, now: now)
        let left = c.openAt.timeIntervalSince(now)
        let near = left < 3600 && phase == .sealed
        let progress = phase == .sealed ? Fmt.progress(created: c.createdAt, openAt: c.openAt, now: now) : 1
        let frostAmt = near ? 0.25 + 0.67 * max(0, left) / 3600 : 0.92
        return VStack(spacing: 18) {
            Text("距离开启还有").font(.callout).foregroundStyle(.secondary).opacity(ringOut ? 0 : 1)
            ZStack {
                ProgressRing(progress: progress, warm: near || ringOut)
                    .scaleEffect(ringOut ? 1.15 : 1)
                    .opacity(ringOut ? 0 : 1)
                    .brightness(ringOut ? 0.4 : 0)
                CapsuleArt(width: 132, frost: frostAmt, hole: hole, glow: max(glow, near ? 1 - max(0, left) / 3600 : 0), lid: lid)
                    .scaleEffect(away ? 0.6 : 1)
                    .offset(y: away ? 80 : 0)
                    .opacity(away ? 0 : 1)
            }
            .frame(width: 360, height: 360)
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                digits(cd.d, "天"); sep; digits(cd.h, "时"); sep; digits(cd.m, "分"); sep; digits(cd.s, "秒", pulse: near)
            }
            .foregroundStyle(near ? Color.glow : .primary)
            .animation(.snappy, value: cd.total)
            .opacity(ringOut ? 0 : 1)
            Group {
                if near {
                    Text("\(Text("最后 \(Int(ceil(max(0, left) / 60))) 分钟").bold()) · 霜正在化开")
                } else {
                    Text("时间已经走过 \(Text(String(format: "%.1f%%", floor(progress * 1000) / 10)).bold()) · 不用刷新——倒计时归零的那一刻，它会自己打开。")
                }
            }
            .font(.callout).foregroundStyle(.secondary).opacity(ringOut ? 0 : 1)
        }
        .onChange(of: cd.expired) { _, expired in
            if expired && phase == .sealed { startOpening(fetch: true) }
        }
        .onAppear { if cd.expired && phase == .sealed { startOpening(fetch: true) } }
    }

    private var sep: some View { Text(":").font(.system(size: 38, weight: .ultraLight)).foregroundStyle(.tertiary) }

    private func digits(_ n: Int, _ unit: String, pulse: Bool = false) -> some View {
        VStack(spacing: 6) {
            Text(Fmt.pad2(n))
                .font(.system(size: 46, weight: .light, design: .rounded)).monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .shadow(color: pulse ? Color.glow.opacity(0.8) : .clear, radius: 10)
            Text(unit).font(.caption).foregroundStyle(.tertiary)
        }
    }

    private func side(_ c: CapsuleDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 5) {
                    Badge(text: c.isOpened ? "已开启" : "封存中", kind: c.isOpened ? .opened : .sealed)
                    Badge(text: c.inPlaza ? "广场公开" : "仅凭码可见")
                }
                Text(c.title).font(.system(size: 21, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    AvatarView(id: c.creator.avatarId, size: 26)
                    Text("来自 \(Text(c.creator.nickname).bold())")
                }
                .font(.callout).foregroundStyle(.secondary)
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                    GridRow { Text("封存于").foregroundStyle(.tertiary); Text(Fmt.full(c.createdAt)) }
                    GridRow { Text("开启时间").foregroundStyle(.tertiary); Text(Fmt.full(c.openAt)) }
                    GridRow { Text("沉睡时长").foregroundStyle(.tertiary); Text(Fmt.span(c.openAt.timeIntervalSince(c.createdAt))) }
                }
                .font(.callout)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .glassPanel(16)

            VStack(alignment: .leading, spacing: 4) {
                Text("胶囊码").font(.caption).foregroundStyle(.tertiary)
                Text(c.code).font(.system(size: 20, weight: .medium, design: .monospaced)).tracking(3).textSelection(.enabled)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .glassPanel(16)

            Button { Task { await toggleFavorite(c) } } label: {
                HStack {
                    Image(systemName: c.favoritedByMe ? "heart.fill" : "heart")
                        .foregroundStyle(c.favoritedByMe ? Color.heart : .primary)
                        .symbolEffect(.bounce, value: burst)
                        .overlay { SparkBurst(trigger: burst) }
                    Text(c.favoritedByMe ? "已收藏" : "收藏")
                    Text("\(c.favoriteCount)").monospacedDigit().contentTransition(.numericText())
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass).controlSize(.large).disabled(favBusy)

            HStack(spacing: 8) {
                Button { model.copy(code: c.code) } label: { Label("复制胶囊码", systemImage: "doc.on.doc").frame(maxWidth: .infinity) }
                Button { model.requestExport() } label: { Label("导出胶囊", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                    .help("⌘E")
            }
            .buttonStyle(.glass).controlSize(.large)

            VStack(alignment: .leading, spacing: 4) {
                if !c.inPlaza { Text("这枚胶囊没有发布到广场，只有持有胶囊码的人能读到它。") }
                if !c.isOpened, model.notifyEnabled, model.session.isLoggedIn,
                   c.favoritedByMe || c.creator.nickname == model.session.user?.nickname {
                    Label("到点时会发系统通知提醒你", systemImage: "bell.badge")
                }
            }
            .font(.caption).foregroundStyle(.tertiary)
            Spacer()
        }
    }

    // MARK: 开启

    private func startOpening(fetch: Bool) {
        guard phase != .opening, openTask == nil else { return }
        phase = .opening
        openTask = Task { @MainActor in
            if reduceMotion {
                if fetch { _ = await loader.awaitOpened() }
                finish(); return
            }
            withAnimation(.easeOut(duration: 0.5)) { ringOut = true; glow = 1 }
            let fetching = Task { fetch ? await loader.awaitOpened() : loader.capsule }
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(.easeInOut(duration: 1.0)) { hole = 1.3 }
            drops = true
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation(.spring(duration: 0.6, bounce: 0.3)) { lid = 1 }
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.easeIn(duration: 0.6)) { away = true }
            guard let opened = await fetching.value, !Task.isCancelled else { return }
            model.plaza.patchFavorited(id: opened.id, favorited: opened.favoritedByMe, count: opened.favoriteCount)
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.spring(duration: 0.9, bounce: 0.15)) { letterIn = true }
            try? await Task.sleep(for: .milliseconds(500))
            let lines = Double((opened.content ?? "").split(separator: "\n").count + 2)
            withAnimation(.linear(duration: max(1.6, lines * 0.32))) { reveal = 1 }
            try? await Task.sleep(for: .seconds(max(1.6, lines * 0.32)))
            phase = .opened
            drops = false
        }
    }

    /// 跳过 / 减少动态效果：直接到终态
    private func finish() {
        openTask?.cancel()
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            ringOut = true; glow = 1; hole = 1.3; lid = 1; away = true; drops = false
            letterIn = true; reveal = 1
        }
        phase = .opened
        // 跳过时正文可能还没到（本机时钟快于服务端）：接着等
        if loader.capsule?.isOpened != true { Task { _ = await loader.awaitOpened() } }
    }

    // MARK: 收藏

    private func toggleFavorite(_ c: CapsuleDetail) async {
        guard model.session.isLoggedIn else {
            model.loginPrompt = LoginPrompt(title: "登录后才能收藏", text: "收藏的胶囊会出现在「我收藏的」里——等它启封的那天，你不会错过。")
            return
        }
        favBusy = true
        defer { favBusy = false }
        var next = c
        do {
            if c.favoritedByMe {
                try await model.api.unfavorite(id: c.id)
                next.favoritedByMe = false
                next.favoriteCount = max(0, c.favoriteCount - 1)
                if c.creator.nickname != model.session.user?.nickname { model.notifier.cancel(id: c.id) }
            } else {
                let r = try await model.api.favorite(id: c.id)
                next.favoritedByMe = true
                next.favoriteCount = r.favoriteCount
                if !reduceMotion { burst += 1 }
                if !c.isOpened { model.notifier.schedule(c) }
            }
            withAnimation(.snappy) { loader.set(next) }
            model.plaza.patchFavorited(id: c.id, favorited: next.favoritedByMe, count: next.favoriteCount)
        } catch {
            model.say((error as? ApiError)?.message ?? "操作失败，请稍后再试")
        }
    }
}

/// 开启后的信：一块「光」玻璃（暖橙色调、顶部透光），正文逐行显现
struct LetterView: View {
    let c: CapsuleDetail
    var reveal: Double = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("胶囊已开启").foregroundStyle(Color.glow)
                Spacer()
                Text(c.code).font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
            }
            .font(.caption)
            Text(c.title).font(.serif(23, weight: .bold)).padding(.top, 8)
            Text("来自 \(c.creator.nickname) · 封存于 \(Fmt.date(c.createdAt))").font(.caption).foregroundStyle(.secondary).padding(.top, 4)
            Text(c.content ?? "")
                .font(.serif(16)).lineSpacing(12)
                .textRenderer(LineReveal(progress: reveal))
                .textSelection(.enabled)
                .padding(.top, 20)
            Rectangle().fill(Color.glow.opacity(0.3)).frame(height: 1).padding(.top, 22)
            HStack(alignment: .bottom) {
                Text("时间已经走过 \(Fmt.span(c.openAt.timeIntervalSince(c.createdAt)))\n\(Fmt.date(c.createdAt)) → \(Fmt.date(c.openAt))")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("—— \(c.creator.nickname)").font(.serif(14))
            }
            .padding(.top, 12)
            .opacity(reveal)
        }
        .padding(.horizontal, 44).padding(.vertical, 36)
        .frame(maxWidth: 580, alignment: .leading)
        .background {
            RadialGradient(colors: [Color.glow.opacity(0.32), .clear], center: .top, startRadius: 0, endRadius: 360)
                .clipShape(.rect(cornerRadius: 20))
        }
        .glassEffect(.regular.tint(Color.glow.opacity(0.14)), in: .rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.glow.opacity(0.42), lineWidth: 1))
        .shadow(color: Color.glow.opacity(0.18), radius: 30)
    }
}

/// 信纸展开：绕上边沿从 -88° 翻下来
struct UnfoldEffect: ViewModifier {
    let angle: Double
    let scale: Double
    let opacity: Double
    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(angle), axis: (1, 0, 0), anchor: .top, perspective: 0.6)
            .scaleEffect(scale, anchor: .top)
            .opacity(opacity)
    }
}

/// 化霜时落下的水滴
struct DropsView: View {
    @State private var fall = false
    private let seeds: [(Double, Double, Double)] = (0..<18).map { _ in
        (Double.random(in: 0...(2 * .pi)), Double.random(in: 80...200), Double.random(in: 0...0.5))
    }
    var body: some View {
        ZStack {
            ForEach(0..<seeds.count, id: \.self) { i in
                let (a, dy, delay) = seeds[i]
                Capsule().fill(Color(hex: 0xC8EBFF).opacity(0.85))
                    .frame(width: 5, height: 8)
                    .offset(x: cos(a) * 40 + (fall ? cos(a) * 60 : 0), y: sin(a) * 70 - 30 + (fall ? dy : 0))
                    .opacity(fall ? 0 : 1)
                    .animation(.easeIn(duration: 1.1).delay(delay), value: fall)
            }
        }
        .onAppear { fall = true }
    }
}

/// 收藏时一圈小粒子
struct SparkBurst: View {
    let trigger: Int
    @State private var t = 1.0
    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { i in
                let a = Double(i) / 8 * 2 * .pi
                Circle().fill(Color.heart).frame(width: 5, height: 5)
                    .offset(x: cos(a) * 22 * t, y: sin(a) * 22 * t)
                    .opacity(1 - t)
                    .scaleEffect(1.2 - t)
            }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) {
            t = 0
            withAnimation(.easeOut(duration: 0.6)) { t = 1 }
        }
    }
}
