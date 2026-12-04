import SwiftUI

struct CreateView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let owner: String

    private enum FocusedField: Hashable { case title, content }
    @FocusState private var focused: FocusedField?
    @State private var path: [String] = []
    @State private var draft = Draft()
    @State private var ready = false
    @State private var receipt: CapsuleDetail?
    @State private var receiptReady = false
    @State private var codeVisible = false
    @State private var busy = false
    @State private var errorMessage: String?
    @State private var aiTask: Task<Void, Never>?
    @State private var aiInfo: String?
    @State private var recos: [CapsuleRecommendation] = []
    @State private var recoBusy = false
    @State private var recoError = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.s4) {
                        if let receipt { sealReceipt(receipt) }
                        else if ready { form }
                    }
                    .padding(Space.s4)
                    .id("create-top")
                }
                .onChange(of: receipt?.id) {
                    if receipt != nil { scroll.scrollTo("create-top", anchor: .top) }
                }
            }
            .background(palette.surface0)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("写一枚胶囊").navigationBarTitleDisplayMode(.inline)
            .mobileAppearance()
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("收起键盘") { focused = nil }.accessibilityIdentifier("create-keyboard-done")
                }
            }
            .navigationDestination(for: String.self) { CapsuleDetailView(code: $0) }
        }
        .task {
            guard !ready else { return }
            draft = store.loadDraft(for: owner)
            ready = true
            await loadRecos()
        }
        .onChange(of: draft) { if ready { store.saveDraft(draft, for: owner) } }
        .onChange(of: store.tabReselectCount) {
            if store.selectedTab == .create { path.removeAll() }
        }
        .onDisappear { stopAI() }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            VStack(alignment: .leading, spacing: Space.s3) {
                RecommendationStrip(recos: recos, busy: recoBusy, disabled: aiTask != nil || busy,
                                    onPick: { writeAI($0.title) }, onRefresh: { Task { await loadRecos() } })
                if recoError { Text("推荐加载失败，可以点击「换一批」重试。").font(.footnote).foregroundStyle(palette.textMuted) }

                FieldLabel(text: "标题")
                TextField("给这枚胶囊起个名字", text: field(\.title, limit: 60))
                    .fieldStyle().focused($focused, equals: .title).accessibilityIdentifier("create-title")
                FieldLabel(text: "正文")
                TextEditor(text: field(\.content, limit: 5000))
                    .font(.body).foregroundStyle(palette.textPrimary).scrollContentBackground(.hidden)
                    .frame(minHeight: 126).padding(Space.s2)
                    .background(palette.surface3, in: RoundedRectangle(cornerRadius: palette.radius.md))
                    .focused($focused, equals: .content).accessibilityIdentifier("create-content")
                Text("\(draft.content.unicodeScalars.count) / 5000").font(.footnote).foregroundStyle(palette.textMuted)
                HStack {
                    Button(aiTask == nil ? "AI 代笔" : "正在代笔…") { writeAI() }
                        .buttonStyle(.ht(.ghost)).disabled(busy || aiTask != nil).accessibilityIdentifier("create-ai")
                    if aiTask != nil { Button("停止代笔") { stopAI() }.buttonStyle(.ht(.ghost, .sm)) }
                }
                if let aiInfo { HTAlert(variant: .success, text: aiInfo) }
            }
            .cardStyle(padding: Space.s4)
            VStack(alignment: .leading, spacing: Space.s3) {
                Text("何时开启？").font(palette.display(FontSize.lg))
                OpeningTimePicker(value: Binding(get: { draft.openAt }, set: { value in edit { $0.openAt = value } }))
                presets
                HStack {
                    Text("公开到广场").accessibilityHidden(true)
                    Spacer()
                    Toggle("公开到广场", isOn: $draft.inPlaza)
                        .labelsHidden().accessibilityIdentifier("create-inplaza")
                }
            }
            .cardStyle(padding: Space.s4)
            if let errorMessage { HTAlert(variant: .danger, text: errorMessage) }
            Text("封存后，内容和开启时间都不能再修改；可以在「我创建的」里删除。")
                .font(.footnote).foregroundStyle(palette.textSecondary)
            Button(busy ? "封存中…" : "封存胶囊") { submit() }
                .buttonStyle(.ht(.primary, .lg, fullWidth: true)).disabled(busy)
                .accessibilityIdentifier("create-submit")
        }
        .foregroundStyle(palette.textPrimary)
    }

    private var presets: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Space.s2) {
                preset("约 2 分钟", "1m") { .now.addingTimeInterval(125) }
                preset("明天 9:00", "tm") {
                    presetDay(.day, 1)
                }
                preset("一周后", "1w") { presetDay(.day, 7) }
                preset("一月后", "1mo") { presetDay(.month, 1) }
                preset("一年后", "1y") { presetDay(.year, 1) }
                preset("五年后", "5y") { presetDay(.year, 5) }
                preset("十年后", "10y") { DateUtil.openBounds().upperBound }
            }
        }.scrollIndicators(.hidden)
    }

    private func presetDay(_ component: Calendar.Component, _ amount: Int) -> Date {
        let date = Calendar.current.date(byAdding: component, value: amount, to: .now) ?? .now
        return Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: date) ?? date
    }

    private func preset(_ title: String, _ id: String, _ time: @escaping () -> Date) -> some View {
        Button(title) { edit { $0.openAt = DateUtil.clampOpen(time()) } }
            .buttonStyle(.ht(.ghost, .sm)).accessibilityIdentifier("openat-preset-\(id)")
    }

    private func sealReceipt(_ cap: CapsuleDetail) -> some View {
        let paper = palette.skin == .paper
        return VStack(alignment: paper ? .leading : .center, spacing: Space.s4) {
            if receiptReady {
                CapsuleArtwork(palette: palette, code: cap.code, separation: 0, letter: 0, seal: 1)
                    .frame(maxWidth: 252).frame(maxWidth: .infinity)
            } else {
                CapsuleCeremony(code: cap.code, opening: false) {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { receiptReady = true }
                }
                .id(cap.id)
                Text("正在封存…").font(.footnote).foregroundStyle(palette.textMuted)
            }
            if receiptReady {
                Text("封存完成").font(palette.display(FontSize.xxl)).accessibilityIdentifier("sealed-receipt")
                Text(paper ? "《\(cap.title)》" : cap.title).fontWeight(.semibold)
                HStack(spacing: Space.s1) {
                    ForEach(Array(cap.code.enumerated()), id: \.offset) { index, char in
                        if index == 4 { Spacer().frame(width: Space.s1) }
                        Text(String(char)).font(.system(.subheadline, design: .monospaced).weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 37)
                            .background(palette.surface3, in: RoundedRectangle(cornerRadius: palette.radius.sm))
                            .opacity(reduceMotion || codeVisible ? 1 : 0)
                            .offset(y: paper && !reduceMotion && !codeVisible ? 8 : 0)
                            .rotation3DEffect(.degrees(paper || reduceMotion || codeVisible ? 0 : -85),
                                              axis: (x: 1, y: 0, z: 0), anchor: .bottom)
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.28).delay(Double(index) * 0.045), value: codeVisible)
                    }
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(cap.code).accessibilityIdentifier("seal-code")
                .task {
                    if !reduceMotion { try? await Task.sleep(for: .milliseconds(50)) }
                    if !Task.isCancelled { codeVisible = true }
                }
                Text("开启于 \(DateUtil.fmtDateTime(cap.openAt))").font(.footnote).foregroundStyle(palette.textMuted)
                CapsuleCopyActions(code: cap.code)
                Button("查看这枚胶囊") { path.append(cap.code) }.buttonStyle(.ht(.primary, .md, fullWidth: true))
                Button("再写一枚") { receipt = nil; aiInfo = nil }.buttonStyle(.ht(.ghost, .md, fullWidth: true))
            }
        }
        .foregroundStyle(palette.textPrimary).cardStyle()
    }

    private func field(_ path: WritableKeyPath<Draft, String>, limit: Int) -> Binding<String> {
        Binding(get: { draft[keyPath: path] }, set: { text in edit { $0[keyPath: path] = text.limitedScalars(limit) } })
    }

    private func edit(_ transform: (inout Draft) -> Void) {
        stopAI()
        aiInfo = nil
        errorMessage = nil
        transform(&draft)
    }

    private func stopAI() { aiTask?.cancel(); aiTask = nil }

    private func writeAI(_ recommendation: String? = nil) {
        guard aiTask == nil, !busy else { return }
        if let recommendation { draft.title = recommendation.limitedScalars(60) }
        let title = draft.title.trimmed
        errorMessage = nil
        aiInfo = nil
        aiTask = Task {
            defer { if !Task.isCancelled { aiTask = nil } }
            do {
                let suggestion = try await store.api.suggestCapsule(title: title.isEmpty ? nil : title)
                try Task.checkCancellation()
                guard store.currentUser?.id == owner else { return }
                if title.isEmpty, let generated = suggestion.title { draft.title = generated.limitedScalars(60) }
                if let time = DateUtil.parse(suggestion.openAt) { draft.openAt = DateUtil.clampOpen(time) }
                let body = suggestion.content.limitedScalars(5000)
                if reduceMotion { draft.content = body }
                else {
                    let chars = Array(body.unicodeScalars)
                    let step = max(5, (chars.count + 79) / 80)
                    for count in stride(from: step, to: chars.count, by: step) {
                        try Task.checkCancellation()
                        draft.content = String(String.UnicodeScalarView(chars.prefix(count)))
                        try await Task.sleep(for: .milliseconds(16))
                    }
                    try Task.checkCancellation()
                    draft.content = body
                }
                let source = suggestion.generatedBy == "local-template" ? "本地模板" : suggestion.generatedBy
                aiInfo = "已为你代笔 · 建议 \(suggestion.openInDays) 天后开启 · \(source)"
            } catch {
                if !Task.isCancelled { errorMessage = "AI 暂时没有回应，请稍后再试" }
            }
        }
    }

    private func loadRecos() async {
        guard !recoBusy else { return }
        recoBusy = true
        defer { recoBusy = false }
        do { recos = try await store.api.capsuleRecommendations().items; recoError = false }
        catch { if !Task.isCancelled { recoError = true } }
    }

    private func submit() {
        guard !busy else { return }
        stopAI()
        let snapshot = draft
        let bounds = DateUtil.openBounds()
        if snapshot.title.trimmed.isEmpty { errorMessage = "先给这枚胶囊起个标题"; return }
        if snapshot.content.trimmed.isEmpty { errorMessage = "还没写内容呢，写点什么吧"; return }
        if snapshot.openAt < bounds.lowerBound { errorMessage = "开启时间至少要在 1 分钟之后"; return }
        if snapshot.openAt > bounds.upperBound { errorMessage = "开启时间不能超过 10 年"; return }

        focused = nil
        busy = true
        errorMessage = nil
        let session = store.session
        Task {
            defer { busy = false }
            do {
                let cap = try await store.api.createCapsule(CreateCapsuleRequest(
                    title: snapshot.title.trimmed, content: snapshot.content,
                    openAt: DateUtil.iso(from: snapshot.openAt), inPlaza: snapshot.inPlaza))
                guard session == store.session else { return }
                if draft == snapshot { draft = Draft() }
                store.markCapsulesChanged()
                codeVisible = reduceMotion
                receiptReady = reduceMotion
                receipt = cap
            } catch {
                if session == store.session { errorMessage = (error as? LocalizedError)?.errorDescription ?? "封存失败，请稍后再试" }
            }
        }
    }
}

struct CapsuleCopyActions: View {
    @Environment(AppStore.self) private var store
    let code: String
    @State private var notice: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            HStack {
                Button("复制胶囊码") {
                    UIPasteboard.general.string = code
                    notice = "已复制胶囊码"
                }.accessibilityIdentifier("copy-code")
                Button("复制链接") {
                    UIPasteboard.general.string = store.api.shareURL(code: code).absoluteString
                    notice = "已复制链接"
                }.accessibilityIdentifier("copy-link")
            }.buttonStyle(.ht(.ghost, .sm))
            if let notice { Text(notice).font(.footnote) }
        }
    }
}
