// ============================================================
// 写一枚：左边一块「霜」玻璃信纸（冷青色调、淡横线），右边选开启时刻。
// 封存约 2.5 秒：信纸折起 → 落进胶囊 → 盖子合上 → 霜铺满 → 火漆印 → 回执（码字符滚动后定格）。
// 业务规则对照 react-ts 的 hooks/useCreateCapsule.ts（CreateModel）。
// ============================================================

import SwiftUI
import HelloTimeKit

struct CreateView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fineTune = false
    @State private var receipt: CapsuleDetail?
    @FocusState private var focus: CreateModel.Field?

    var body: some View {
        @Bindable var cm = model.create
        ScrollView {
            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    sheet(cm)
                    HStack(spacing: 10) {
                        Button {
                            Task { if let err = await cm.aiWrite() { model.say(err) } }
                        } label: {
                            Label(cm.aiThinking ? "代笔中…" : (cm.aiNote.isEmpty ? "AI 代笔" : "重新代笔"), systemImage: "sparkles")
                        }
                        .buttonStyle(.glass).tint(.glow)
                        .disabled(cm.aiBusy)
                        .help("让 AI 代写正文并建议开启时间；标题留空时会顺便起个标题")
                        Text(cm.aiNote.isEmpty ? "标题留空时，AI 会顺便起个标题" : cm.aiNote).font(.caption).foregroundStyle(.secondary)
                    }
                    if cm.showRecos { recos(cm) }
                }
                .frame(maxWidth: .infinity)
                panel(cm).frame(width: 440)
            }
            .padding(.horizontal, 22).padding(.vertical, 8)
        }
        .navigationTitle("写一枚胶囊")
        .overlay {
            if let r = receipt {
                SealOverlay(capsule: r, reduceMotion: reduceMotion) { receipt = nil }
                    .transition(.opacity)
            }
        }
        .onAppear { cm.reducedMotion = reduceMotion; cm.onAppear() }
        .onDisappear { cm.onDisappear() }
    }

    // 「霜」玻璃信纸
    private func sheet(_ cm: CreateModel) -> some View {
        @Bindable var cm = cm
        return VStack(alignment: .leading, spacing: 0) {
            TextField("给这枚胶囊起个名字", text: $cm.title)
                .textFieldStyle(.plain)
                .font(.serif(22, weight: .bold))
                .focused($focus, equals: .title)
                .padding(.bottom, 14)
            if let e = cm.errors[.title] { Text(e).font(.caption).foregroundStyle(Color.danger).padding(.top, -10).padding(.bottom, 6) }
            ZStack(alignment: .topLeading) {
                // 横线
                VStack(spacing: 31) {
                    ForEach(0..<13, id: \.self) { _ in Rectangle().fill(Color.frost.opacity(0.16)).frame(height: 1) }
                }
                .padding(.top, 31)
                if cm.content.isEmpty {
                    Text("在这里写下想交给未来的话。\n可以是此刻的天气、正在读的书、一个小小的约定，\n或者只是一句：嘿，你还好吗？")
                        .font(.serif(16)).lineSpacing(13).foregroundStyle(.tertiary).padding(.top, 6).allowsHitTesting(false)
                }
                TextEditor(text: $cm.content)
                    .font(.serif(16)).lineSpacing(13)
                    .scrollContentBackground(.hidden)
                    .focused($focus, equals: .content)
                    .frame(minHeight: 420)
            }
            HStack {
                if let e = cm.errors[.content] { Text(e).foregroundStyle(Color.danger) }
                Spacer()
                Text("\(cm.content.count) / 5000").foregroundStyle(.tertiary).monospacedDigit()
            }
            .font(.caption)
        }
        .padding(.horizontal, 28).padding(.vertical, 24)
        .background {
            LinearGradient(colors: [Color.frost.opacity(0.14), Color.frostDeep.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .clipShape(.rect(cornerRadius: 20))
        }
        .glassEffect(.regular.tint(Color.frost.opacity(0.1)), in: .rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.frost.opacity(0.32), lineWidth: 1))
        .shake(cm.shake)
        .animation(.default, value: cm.shake)
        .onChange(of: cm.content) { _, v in if v.count > 5000 { cm.content = String(v.prefix(5000)) } }
    }

    private func recos(_ cm: CreateModel) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("没有头绪？试试这些").font(.caption).foregroundStyle(.tertiary)
                Spacer()
                Button(cm.recoBusy ? "换一批中…" : "换一批") { Task { await cm.loadRecos() } }
                    .buttonStyle(.borderless).foregroundStyle(Color.frost).font(.caption).disabled(cm.recoBusy)
            }
            ForEach(cm.recos, id: \.self) { r in
                Button {
                    Task { if let err = await cm.aiWrite(forcedTitle: r.title) { model.say(err) } }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(r.title).fontWeight(.semibold)
                        Text(r.hint).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        Text("\(r.openInDays) 天后").font(.caption).foregroundStyle(Color.frost)
                    }
                    .font(.callout)
                    .padding(.vertical, 6).padding(.horizontal, 8)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .glassPanel(14)
    }

    private func panel(_ cm: CreateModel) -> some View {
        @Bindable var cm = cm
        let farOut = RulerScale.position(of: cm.openAt.timeIntervalSinceNow) > 0.7
        return VStack(alignment: .leading, spacing: 0) {
            Text("选一个开启的时刻").font(.headline)
            Text("拖动刻度尺，或点下面的快捷项").font(.caption).foregroundStyle(.tertiary).padding(.bottom, 14)
            Text("沉睡 \(Text(Fmt.span(cm.openAt.timeIntervalSinceNow)).fontWeight(.semibold).foregroundStyle(farOut ? Color.glow : Color.frost)) 后开启")
                .font(.system(size: 28, weight: .light))
                .contentTransition(.numericText())
            HStack(spacing: 10) {
                Text(Fmt.full(cm.openAt)).foregroundStyle(.secondary)
                Button("微调日期时间") { fineTune.toggle() }
                    .buttonStyle(.glass).controlSize(.small)
                    .popover(isPresented: $fineTune, arrowEdge: .bottom) { FineTunePanel().environment(model) }
            }
            TimeRuler()
            if let e = cm.errors[.openAt] { Text(e).font(.caption).foregroundStyle(Color.danger) }
            FlowRow(spacing: 6) {
                ForEach(CreateModel.presets) { p in
                    Button(p.label) { cm.pick(p.id) }
                        .buttonStyle(.glass).controlSize(.small)
                        .tint(cm.preset == p.id ? .frost : nil)
                }
            }
            .padding(.top, 12)
            Text("最早 1 分钟后 · 最晚 10 年内").font(.caption2).foregroundStyle(.tertiary).padding(.top, 6)
            Divider().padding(.vertical, 12)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("发布到胶囊广场")
                    Text(cm.inPlaza ? "标题与昵称公开展示，内容到时间才可见" : "不出现在广场；把胶囊码交给谁，谁才能找到它")
                        .font(.caption).foregroundStyle(.tertiary)
                }
                Spacer()
                Toggle("发布到胶囊广场", isOn: $cm.inPlaza).toggleStyle(.switch).labelsHidden()
            }
            Button {
                Task { await seal() }
            } label: {
                Text(cm.submitting ? "正在封存…" : "封存胶囊").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 4)
            }
            .buttonStyle(.glassProminent).tint(.frostDeep).controlSize(.large)
            .disabled(cm.submitting)
            .padding(.top, 14)
            VStack(alignment: .leading, spacing: 4) {
                Text("· 封存后会得到一串 8 位胶囊码，它是开启胶囊的凭证，也能分享给别人。")
                Text("· 到开启时间之前，内容对所有人不可见——包括写下它的你。")
                Text("· 封存后，内容和开启时间都不能再修改；可以在「我创建的」里删除。")
            }
            .font(.caption2).foregroundStyle(.tertiary).padding(.top, 12)
        }
        .padding(20)
        .glassPanel(20)
    }

    private func seal() async {
        let cm = model.create
        guard let result = await cm.submit() else {
            if let f = [CreateModel.Field.title, .content].first(where: { cm.errors[$0] != nil }) { focus = f }
            return
        }
        switch result {
        case .success(let c):
            model.lastReceiptCode = c.code
            model.notifier.schedule(c)
            withAnimation(.easeOut(duration: 0.25)) { receipt = c }
            Task { await model.plaza.refreshAll() }
        case .failure(let e):
            model.say(e.message)
        }
    }
}

/// 封存动画 + 回执
struct SealOverlay: View {
    @Environment(AppModel.self) private var model
    let capsule: CapsuleDetail
    let reduceMotion: Bool
    let onClose: () -> Void

    @State private var fold = 0.0          // 信纸折起 0→1
    @State private var capIn = false
    @State private var scroll = false
    @State private var lidDrop = 1.0
    @State private var frost = 0.0
    @State private var stamp = false
    @State private var capUp = false
    @State private var showReceipt = false
    @State private var shownCode = String(repeating: "-", count: 8)

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
            ZStack {
                // 信纸：一小块「霜」玻璃，折起后消失
                RoundedRectangle(cornerRadius: 18)
                    .fill(LinearGradient(colors: [Color.frost.opacity(0.2), Color.frostDeep.opacity(0.12)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.frost.opacity(0.35)))
                    .frame(width: 300, height: 380)
                    .rotation3DEffect(.degrees(70 * fold), axis: (1, 0, 0), perspective: 0.5)
                    .scaleEffect(x: 1 - 0.8 * fold, y: 1 - 0.68 * fold)
                    .offset(y: 40 * fold)
                    .opacity(1 - fold)
                CapsuleArt(width: 132, frost: frost, scroll: scroll, lidDrop: lidDrop)
                    .opacity(capIn ? 1 : 0)
                    .scaleEffect(capUp ? 0.38 : (capIn ? 1 : 0.9))
                    .offset(y: capUp ? -200 : 0)
                Circle().fill(RadialGradient(colors: [Color(hex: 0xFFC48C), Color(hex: 0xD9822B)], center: .topLeading, startRadius: 0, endRadius: 50))
                    .frame(width: 64, height: 64)
                    .overlay(Text("SEAL").font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(Color(hex: 0x3A1A05)))
                    .shadow(radius: 8, y: 4)
                    .scaleEffect(stamp ? 1 : 2.2)
                    .opacity(stamp && !capUp ? 1 : 0)
                if showReceipt { receipt.transition(.move(edge: .bottom).combined(with: .opacity)) }
            }
            .frame(width: 560, height: 620)
        }
        .task { await play() }
    }

    private var receipt: some View {
        VStack(spacing: 10) {
            Text("SEALED · 胶囊已封存").font(.caption).foregroundStyle(.tertiary)
            Text(shownCode).font(.system(size: 34, weight: .semibold, design: .monospaced)).tracking(6).contentTransition(.numericText())
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 5) {
                GridRow { Text("标题").foregroundStyle(.tertiary); Text(capsule.title).lineLimit(1) }
                GridRow { Text("开启时间").foregroundStyle(.tertiary); Text(Fmt.full(capsule.openAt)) }
                GridRow { Text("沉睡时长").foregroundStyle(.tertiary); Text(Fmt.span(capsule.openAt.timeIntervalSince(capsule.createdAt))) }
                GridRow { Text("属性").foregroundStyle(.tertiary); Text(capsule.inPlaza ? "广场公开" : "仅凭码可见") }
            }
            .font(.callout)
            Text(capsule.inPlaza ? "它也会出现在胶囊广场上。" : "它不会出现在广场，把码交给谁，谁才能找到它。")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("复制胶囊码") { model.copy(code: capsule.code) }.buttonStyle(.glass)
                Button("查看胶囊") { onClose(); model.openCapsule(capsule.code) }.buttonStyle(.glassProminent).tint(.frostDeep)
                Button("再写一枚") { onClose() }.buttonStyle(.glass)
            }
            .padding(.top, 4)
        }
        .padding(24)
        .frame(width: 440)
        .glassPanel(20)
        .offset(y: 70)
    }

    private func play() async {
        if reduceMotion {
            capIn = true; scroll = true; lidDrop = 0; frost = 0.9; capUp = true; showReceipt = true
            shownCode = capsule.code
            return
        }
        withAnimation(.timingCurve(0.6, 0, 0.3, 1, duration: 1.0)) { fold = 1 }
        try? await Task.sleep(for: .milliseconds(550))
        withAnimation(.easeOut(duration: 0.5)) { capIn = true }
        try? await Task.sleep(for: .milliseconds(400))
        withAnimation(.easeIn(duration: 0.3)) { scroll = true }
        try? await Task.sleep(for: .milliseconds(100))
        withAnimation(.spring(duration: 0.45, bounce: 0.35)) { lidDrop = 0 }
        try? await Task.sleep(for: .milliseconds(400))
        withAnimation(.easeInOut(duration: 0.8)) { frost = 0.9 }
        try? await Task.sleep(for: .milliseconds(500))
        withAnimation(.spring(duration: 0.4, bounce: 0.5)) { stamp = true }
        try? await Task.sleep(for: .milliseconds(300))
        withAnimation(.timingCurve(0.5, 0, 0.2, 1, duration: 0.6)) { capUp = true }
        try? await Task.sleep(for: .milliseconds(300))
        withAnimation(.spring(duration: 0.5)) { showReceipt = true }
        // 码字符滚动后定格
        let pool = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        let target = Array(capsule.code)
        for k in 1...16 {
            try? await Task.sleep(for: .milliseconds(45))
            shownCode = String((0..<8).map { i in i < k / 2 ? target[i] : pool.randomElement()! })
        }
        shownCode = capsule.code
    }
}

/// 自动换行的一排按钮
struct FlowRow: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 400
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > w, x > 0 { x = 0; y += row + spacing; row = 0 }
            x += sz.width + spacing; row = max(row, sz.height)
        }
        return CGSize(width: w, height: y + row)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += row + spacing; row = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; row = max(row, sz.height)
        }
    }
}
