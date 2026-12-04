// 登录 / 注册 sheet（二合一，分段切换）。登录/注册成功后 store.apply 置 showAuthSheet=false → sheet 自动关闭。
// = desktop/swiftui LoginView + RegisterView 合并为移动 sheet。
import SwiftUI

struct AuthSheet: View {
    @Environment(\.palette) private var palette
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private enum Mode: String, CaseIterable { case login = "登录", register = "注册" }
    @State private var mode: Mode = .login
    private enum FocusedField: Hashable { case email, nickname, password }
    @FocusState private var focused: FocusedField?

    // 共用
    @State private var email = ""
    @State private var password = ""
    // 注册
    @State private var nickname = ""
    @State private var avatarId: String?
    @State private var avatars: [Avatar] = []

    @State private var busy = false
    @State private var err: String?

    private var loginOK: Bool { !email.isEmpty && !password.isEmpty }
    private var registerOK: Bool { !email.isEmpty && !nickname.trimmed.isEmpty && !password.isEmpty && avatarId != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.s5) {
                    SkinSegments(title: "账号操作", selection: $mode, options: Mode.allCases.map { ($0, $0.rawValue) })

                    Text(mode == .login ? "你留给未来的信，还在等你开启。" : "选一个头像、写一封最早 60 秒后才能打开的信。")
                        .font(.system(size: FontSize.sm)).foregroundStyle(palette.textSecondary)

                    field("邮箱", text: $email, prompt: "you@example.com")
                    if mode == .register { field("昵称", text: $nickname, prompt: "2–20 个字符") }
                    secure("密码", text: $password, prompt: "至少 8 位，含字母和数字")

                    if mode == .register {
                        VStack(alignment: .leading, spacing: Space.s2) {
                            FieldLabel(text: "选择头像（必选）")
                            AvatarPicker(avatars: avatars, selected: $avatarId)
                            Text("10 个内置头像，不支持上传自定义头像。").font(.system(size: FontSize.sm)).foregroundStyle(palette.textMuted)
                        }
                    }

                    if mode == .register && avatars.isEmpty { Button("重试加载头像") { Task { await loadAvatars() } } }
                    if let err { HTAlert(variant: .danger, text: err) }

                    Button { submit() } label: {
                        HStack { if busy { ProgressView().controlSize(.small) }
                            Text(busy ? "提交中…" : (mode == .login ? "登录" : "创建账号")) }
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.ht(.primary, .lg, fullWidth: true))
                    .disabled(busy || (mode == .login ? !loginOK : !registerOK))
                    .accessibilityIdentifier("auth-submit")
                }
                .padding(Space.s5)
            }
            .background(palette.surface0)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(mode == .login ? "欢迎回来" : "注册新身份")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() }.disabled(busy) }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("收起键盘") { focused = nil }.accessibilityIdentifier("auth-keyboard-done")
                }
            }
            .mobileAppearance()
            .task { await loadAvatars() }
        }
        .interactiveDismissDisabled(busy)
    }

    private func field(_ l: String, text: Binding<String>, prompt: String) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            FieldLabel(text: l)
            TextField("", text: text, prompt: Text(prompt).foregroundColor(palette.textDisabled))
                .fieldStyle().textInputAutocapitalization(.never).autocorrectionDisabled()
                .keyboardType(l == "邮箱" ? .emailAddress : .default)
                .focused($focused, equals: l == "邮箱" ? .email : .nickname)
                .accessibilityLabel(l)
                .accessibilityIdentifier(l == "邮箱" ? "auth-email" : "auth-nickname")
        }
    }
    private func secure(_ l: String, text: Binding<String>, prompt: String) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            FieldLabel(text: l)
            SecureField("", text: text, prompt: Text(prompt).foregroundColor(palette.textDisabled)).fieldStyle().accessibilityLabel(l).accessibilityIdentifier("auth-password")
                .focused($focused, equals: .password).submitLabel(.go)
                .onSubmit { submit() }
        }
    }

    private func loadAvatars() async {
        guard avatars.isEmpty else { return }
        do { avatars = try await store.api.avatars(); if avatarId == nil { avatarId = avatars.first?.id } }
        catch { /* 注册时再提示 */ }
    }

    private func submit() {
        guard !busy, mode == .login ? loginOK : registerOK else { return }
        focused = nil
        if mode == .register {
            guard nickname.trimmed.validNickname else { err = "昵称须为 2–20 位字母、数字、下划线或连字符"; return }
            guard password.validNewPassword else { err = "密码须为 8–128 位，并含字母和数字"; return }
        }
        busy = true; err = nil
        Task {
            defer { busy = false }
            do {
                if mode == .login {
                    try await store.login(email: email.trimmed, password: password)
                } else {
                    guard let avatarId else { err = "请选择一个头像"; return }
                    try await store.register(email: email.trimmed, password: password, nickname: nickname.trimmed, avatarId: avatarId)
                }
                // 成功：store.apply 已置 showAuthSheet=false，sheet 自动关闭
            } catch { err = (error as? LocalizedError)?.errorDescription ?? "操作失败" }
        }
    }
}
