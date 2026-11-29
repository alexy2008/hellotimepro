// ============================================================
// 共用组件：胶囊卡片、8 位码输入、分页、空态。
// ============================================================

import SwiftUI
import HelloTimeKit

// MARK: - 胶囊卡片

/// 广场 / 首页的卡片。未开启 = 霜面（Metal 着色器，悬停时随光标发亮）；已开启 = 清透 + 暖光描边
struct CapsuleCard: View {
    let c: CapsuleListItem
    var rank = 0
    var mine = false
    var index = 0
    @State private var hover: CGPoint?
    @State private var appeared = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let now = ctx.date
            let opened = c.isOpened || c.openAt <= now
            let near = !opened && c.openAt.timeIntervalSince(now) < 3 * 3600
            ZStack(alignment: .topLeading) {
                if opened { openedFace } else { sealedFace(near: near) }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        Badge(text: opened ? "已开启" : "封存中", kind: opened ? .opened : .sealed)
                        if rank > 0 { Badge(text: "热度 No.\(rank)", kind: .hot) }
                        if !c.inPlaza { Badge(text: "未公开") }
                        Spacer()
                        if !opened { Image(systemName: "snowflake").foregroundStyle(Color.frost).font(.system(size: 15)) }
                    }
                    Text(c.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    HStack(spacing: 6) {
                        AvatarView(id: c.creator.avatarId, size: 18)
                        Text(c.creator.nickname).lineLimit(1)
                        if mine { Badge(text: "我", kind: .mine) }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                    if opened, let p = c.contentPreview, !p.isEmpty {
                        Text(p.replacingOccurrences(of: "\n", with: " "))
                            .font(.serif(13)).foregroundStyle(.secondary).lineSpacing(2).lineLimit(3).padding(.top, 4)
                    }
                    Spacer(minLength: 0)
                    if !opened {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(Text(Fmt.cdShort(c.openAt, now: now)).font(.system(size: 15, weight: .semibold)).foregroundStyle(near ? Color.glow : Color.frost)) 后开启")
                                .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                            ProgressView(value: Fmt.progress(created: c.createdAt, openAt: c.openAt, now: now))
                                .progressViewStyle(.linear).tint(near ? .glow : .frost)
                                .help("从封存到开启，时间已经走过的比例")
                        }
                    }
                    HStack {
                        Text(opened ? "\(Fmt.date(c.openAt)) 开启" : "封存于 \(Fmt.date(c.createdAt))")
                            .foregroundStyle(opened ? Color.glow : .secondary)
                            .fontWeight(opened ? .semibold : .regular)
                        Spacer()
                        Label("\(c.favoriteCount)", systemImage: c.favoritedByMe ? "heart.fill" : "heart")
                            .foregroundStyle(c.favoritedByMe ? Color.heart : .secondary)
                    }
                    .font(.caption)
                }
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(height: 206)
            .clipShape(.rect(cornerRadius: 18))
        }
        .contentShape(.rect(cornerRadius: 18))
        .onContinuousHover { phase in
            switch phase {
            case .active(let p): hover = p
            case .ended: hover = nil
            }
        }
        .scaleEffect(hover != nil ? 1.015 : 1)
        .offset(y: appeared ? 0 : 12)
        .opacity(appeared ? 1 : 0)
        .animation(.spring(duration: 0.35), value: hover != nil)
        .onAppear {
            withAnimation(.spring(duration: 0.5).delay(Double(index) * 0.045)) { appeared = true }
        }
    }

    private func sealedFace(near: Bool) -> some View {
        ZStack {
            Rectangle().fill(LinearGradient(colors: [Color.frost.opacity(0.32), Color.frostDeep.opacity(0.2)],
                                            startPoint: .topLeading, endPoint: .bottomTrailing))
            // 被霜挡住的正文：几道模糊的线
            VStack(alignment: .leading, spacing: 9) {
                ForEach([0.92, 0.78, 0.86, 0.4], id: \.self) { w in
                    GeometryReader { g in Capsule().fill(.secondary.opacity(0.5)).frame(width: g.size.width * w, height: 7) }.frame(height: 7)
                }
            }
            .padding(.horizontal, 16).padding(.top, 104).frame(maxHeight: .infinity, alignment: .top)
        }
        .frost(near ? 0.45 : 0.8, light: hover ?? CGPoint(x: -999, y: -999))
        .glassEffect(.regular.tint(Color.frost.opacity(0.08)), in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder((near ? Color.glow : Color.frost).opacity(0.4), lineWidth: 1))
    }

    private var openedFace: some View {
        // 角落的暖光放在 overlay 里，不参与布局（否则 260 高的圆会把卡片撑高、内容被顶出上沿）
        Rectangle().fill(.clear)
            .overlay(alignment: .topTrailing) {
                Circle().fill(RadialGradient(colors: [Color.glow.opacity(0.3), .clear], center: .center, startRadius: 0, endRadius: 130))
                    .frame(width: 260, height: 260).offset(x: 80, y: -110)
            }
            .clipped()
        .glassEffect(.regular.tint(Color.glow.opacity(0.08)), in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.glow.opacity(0.45), lineWidth: 1))
    }
}

/// 卡片网格：点卡片进详情
struct CardGrid: View {
    @Environment(AppModel.self) private var model
    let items: [CapsuleListItem]
    var rank: (Int) -> Int = { _ in 0 }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 14)], spacing: 14) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, c in
                Button { model.openCapsule(c.code) } label: {
                    CapsuleCard(c: c, rank: rank(i), mine: model.session.user?.nickname == c.creator.nickname, index: i)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 8 位码输入

/// 8 块玻璃格放在同一个 GlassEffectContainer 里；merged 时间距归零，8 块玻璃融成一条（Liquid Glass 原生的融合）。
/// 实际输入由一个看不见的 TextField 接管：整码粘贴、退格、只收字母数字都交给它。
struct CodeInput: View {
    @Binding var code: String
    var large = true
    var state: CodeState = .idle
    var shake = 0
    var onComplete: (String) -> Void
    @FocusState private var focused: Bool

    enum CodeState { case idle, checking, ok, error }

    private var cell: CGSize { large ? CGSize(width: 58, height: 74) : CGSize(width: 34, height: 42) }

    var body: some View {
        let merged = state == .ok
        ZStack {
            TextField("", text: $code)
                .textFieldStyle(.plain)
                .focused($focused)
                .opacity(0.02)
                .frame(width: 1, height: 1)
                .onChange(of: code) { _, v in
                    let n = CapsuleExport.normalize(v)
                    if n != v { code = n; return }
                    if n.count == 8 { onComplete(n) }
                }
                .onSubmit { onComplete(code) }
            GlassEffectContainer(spacing: merged ? 40 : (large ? 10 : 6)) {
                HStack(spacing: merged ? 0 : (large ? 10 : 6)) {
                    ForEach(0..<8, id: \.self) { i in
                        let ch = i < code.count ? String(Array(code)[i]) : ""
                        let current = focused && i == min(code.count, 7)
                        Text(ch)
                            .font(.system(size: large ? 30 : 17, weight: .semibold, design: .monospaced))
                            .frame(width: cell.width, height: cell.height)
                            .glassEffect(glass(current: current), in: .rect(cornerRadius: merged ? 6 : (large ? 16 : 10)))
                            .overlay {
                                RoundedRectangle(cornerRadius: large ? 16 : 10)
                                    .strokeBorder(state == .error ? Color.danger : (current ? Color.frost : .clear), lineWidth: 1.5)
                                    .opacity(merged ? 0 : 1)
                            }
                            .offset(y: ch.isEmpty || merged ? 0 : -2)
                    }
                }
            }
            .shadow(color: merged ? Color.frost.opacity(0.55) : .clear, radius: 18)
            .shake(shake)
            .animation(.spring(duration: 0.45, bounce: 0.2), value: merged)
            .animation(.default, value: shake)
            .contentShape(.rect)
            .onTapGesture { focused = true }
        }
        .onAppear { if large { focused = true } }
    }

    private func glass(current: Bool) -> Glass {
        switch state {
        case .error: .regular.tint(Color.danger.opacity(0.25))
        case .ok: .regular.tint(Color.frost.opacity(0.35))
        default: current ? .regular.tint(Color.frost.opacity(0.15)).interactive() : .regular.interactive()
        }
    }
}

/// 凭码开启的共用逻辑（首页快速输码与开启页）：对照 react-ts 的 hooks/useCodeOpen.ts
@MainActor @Observable
final class CodeOpener {
    var code = ""
    var state: CodeInput.CodeState = .idle
    var error = ""
    var shake = 0
    private var gen = 0

    static let msgFormat = "胶囊码是 8 位大写字母与数字"
    static let msgNotFound = "没有找到这枚胶囊，请核对胶囊码——留意 O 与 0、I 与 1"

    func edited() {
        if state != .checking { state = .idle; error = "" }
    }

    func go(_ model: AppModel) async {
        let c = code
        guard c.count == 8 else { fail(Self.msgFormat); return }
        gen += 1
        let my = gen
        state = .checking; error = ""
        do {
            async let d = model.api.capsule(code: c)
            try? await Task.sleep(for: .milliseconds(420))
            let detail = try await d
            guard my == gen else { return }
            state = .ok
            try? await Task.sleep(for: .milliseconds(650))
            guard my == gen else { return }
            model.openCapsule(detail.code, play: detail.isOpened)
            code = ""; state = .idle
        } catch {
            guard my == gen else { return }
            fail((error as? ApiError)?.isNotFound == true ? Self.msgNotFound : "查询失败，请稍后再试")
        }
    }

    private func fail(_ m: String) {
        state = .error; error = m; shake += 1
    }
}

// MARK: - 分页与空态

struct Pager: View {
    let page: Int
    let total: Int
    let onSelect: (Int) -> Void

    var body: some View {
        if total > 1 {
            HStack(spacing: 6) {
                pagerButton(Image(systemName: "chevron.left"), disabled: page <= 1) { onSelect(page - 1) }
                ForEach(Array(numbers.enumerated()), id: \.offset) { _, n in
                    if let n {
                        Button("\(n)") { onSelect(n) }
                            .buttonStyle(.glass)
                            .tint(n == page ? .frostDeep : nil)
                            .fontWeight(n == page ? .bold : .regular)
                    } else {
                        Text("…").foregroundStyle(.secondary)
                    }
                }
                pagerButton(Image(systemName: "chevron.right"), disabled: page >= total) { onSelect(page + 1) }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
    }

    private func pagerButton(_ img: Image, disabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { img }.buttonStyle(.glass).disabled(disabled)
    }

    /// 首尾两页 + 当前页前后各一页，中间用省略号
    private var numbers: [Int?] {
        var out: [Int?] = []
        for i in 1...total {
            if i == 1 || i == total || abs(i - page) <= 1 { out.append(i) } else if out.last != Optional<Int?>.some(nil) { out.append(nil) }
        }
        return out
    }
}

struct EmptyState<Action: View>: View {
    let title: String
    let text: String
    @ViewBuilder var action: Action
    var body: some View {
        VStack(spacing: 10) {
            CapsuleArt(width: 64, frost: 0, glow: 0.6).opacity(0.85)
            Text(title).font(.title3.weight(.semibold))
            Text(text).foregroundStyle(.secondary).multilineTextAlignment(.center)
            action
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

extension EmptyState where Action == EmptyView {
    init(title: String, text: String) { self.init(title: title, text: text) { EmptyView() } }
}
