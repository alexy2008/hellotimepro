import SwiftUI

struct CapsuleCodeInput: View {
    @Environment(\.palette) private var palette
    @Environment(AppStore.self) private var store
    @FocusState private var focused: Bool
    @State private var code = ""
    @State private var errorMessage: String?
    @State private var query: Task<Void, Never>?
    @State private var guess = 0
    var onFound: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            ZStack {
                HStack(spacing: Space.s2) {
                    digits(0..<4)
                    digits(4..<8)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                TextField("", text: Binding(get: { code }, set: update))
                    .keyboardType(.asciiCapable)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .focused($focused).submitLabel(.go).onSubmit(open)
                    .foregroundStyle(.clear)
                    .font(.system(.body, design: .monospaced))
                    .padding(.horizontal, Space.s2).frame(height: 44)
                    .accessibilityIdentifier("code-input")
                    .accessibilityLabel("八位胶囊码")
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.s2) { actions }
                VStack(alignment: .leading, spacing: Space.s2) { actions }
            }
            if let errorMessage { HTAlert(variant: .danger, text: errorMessage).accessibilityIdentifier("open-error") }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("收起键盘") { focused = false }.accessibilityIdentifier("code-keyboard-done")
            }
        }
        .onDisappear { cancel() }
    }

    private func digits(_ range: Range<Int>) -> some View {
        HStack(spacing: Space.s1) {
            ForEach(range, id: \.self) { index in
                let char = Array(code)
                Text(index < char.count ? String(char[index]) : "·")
                    .font(.system(.body, design: .monospaced).weight(.semibold))
                    .foregroundStyle(index < char.count ? palette.textPrimary : palette.textMuted)
                    .frame(maxWidth: .infinity).frame(height: 44)
                    .background(palette.surface3, in: RoundedRectangle(cornerRadius: palette.radius.sm))
                    .overlay {
                        RoundedRectangle(cornerRadius: palette.radius.sm)
                            .stroke(index < char.count || (focused && index == char.count) ? palette.borderFocus : palette.borderSubtle)
                    }
            }
        }
    }

    @ViewBuilder private var actions: some View {
        Button(query == nil ? "开启" : "查询中…", action: open).buttonStyle(.ht(.primary, .sm))
            .disabled(query != nil || code.count != 8).accessibilityIdentifier("open-submit")
        Button("粘贴胶囊码") {
            let pasted = CodeUtil.clean(UIPasteboard.general.string ?? "")
            guard pasted.count == 8 else { errorMessage = "胶囊码是 8 位大写字母与数字"; return }
            if pasted == code { open() } else { update(pasted) }
        }.buttonStyle(.ht(.ghost, .sm))
    }

    private func update(_ raw: String) {
        let next = CodeUtil.normalize(raw, replacing: code)
        guard next != code else { return }
        cancel()
        errorMessage = nil
        code = next
        if code.count == 8 { open() }
    }

    private func cancel() {
        guess += 1
        query?.cancel()
        query = nil
    }

    private func open() {
        guard code.count == 8, query == nil else { return }
        let value = code, request = guess, session = store.session
        errorMessage = nil
        query = Task {
            defer { if request == guess { query = nil } }
            do {
                let detail = try await store.api.capsule(byCode: value)
                try Task.checkCancellation()
                guard request == guess, session == store.session else { return }
                store.remember(detail)
                code = ""
                focused = false
                onFound(detail.code)
            } catch {
                guard !Task.isCancelled, request == guess, session == store.session else { return }
                errorMessage = (error as? APIError)?.isMissing == true
                    ? CodeUtil.missingText : "查询失败，请稍后再试"
            }
        }
    }
}
