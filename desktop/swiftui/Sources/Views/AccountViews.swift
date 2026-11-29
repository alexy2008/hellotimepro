// ============================================================
// 账号：登录 / 注册（窗口上的 sheet）、账号设置（资料、头像、改密码、本机开关）。
// 字段、文案与校验对照 react-ts 的 hooks/useAccount.tsx 与 skins/amber/AccountPages.tsx。
// 账号设置同时挂在主窗口侧栏和 Settings 场景（⌘,）。
// ============================================================

import SwiftUI
import HelloTimeKit

struct Field<Content: View>: View {
    let label: String
    var hint: String? = nil
    var error: String? = nil
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.callout.weight(.semibold)).foregroundStyle(.secondary)
            content.textFieldStyle(.roundedBorder).controlSize(.large)
            if let error { Text(error).font(.caption).foregroundStyle(Color.danger) }
            else if let hint { Text(hint).font(.caption).foregroundStyle(.tertiary) }
        }
    }
}

struct AvatarPicker: View {
    @Binding var selection: String
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
            ForEach(AvatarCatalog.all, id: \.id) { a in
                Button { withAnimation(.spring(duration: 0.3, bounce: 0.5)) { selection = a.id } } label: {
                    VStack(spacing: 4) {
                        AvatarView(id: a.id, size: 40)
                            .scaleEffect(selection == a.id ? 1.12 : 1)
                            .overlay(Circle().strokeBorder(Color.frost, lineWidth: 2).padding(-4).opacity(selection == a.id ? 1 : 0))
                        Text(a.name).font(.caption2).foregroundStyle(selection == a.id ? .primary : .tertiary)
                    }
                    .padding(.vertical, 6).frame(maxWidth: .infinity)
                    .background(selection == a.id ? Color.primary.opacity(0.06) : .clear, in: .rect(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct LoginSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var password = ""
    @State private var errors: [String: String] = [:]
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("WELCOME BACK").font(.system(size: 11, weight: .semibold)).tracking(2).foregroundStyle(.tertiary)
                Text("欢迎回来").font(.title.weight(.semibold))
                Text("你封存的胶囊，还在等你回来开启。").foregroundStyle(.secondary)
            }
            Field(label: "邮箱", error: errors["email"]) { TextField("you@example.com", text: $email) }
            Field(label: "密码", hint: "忘记密码？当前版本暂不支持找回。", error: errors["password"]) {
                SecureField("输入密码", text: $password).onSubmit { Task { await submit() } }
            }
            if let f = errors["form"] { Text(f).font(.callout).foregroundStyle(Color.danger) }
            HStack {
                Button("取消") { model.afterLogin = nil; dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(busy ? "登录中…" : "登录") { Task { await submit() } }
                    .buttonStyle(.glassProminent).tint(.frostDeep).keyboardShortcut(.defaultAction).disabled(busy)
            }
            .controlSize(.large)
            HStack(spacing: 4) {
                Text("还没有账号？").foregroundStyle(.tertiary)
                Button("注册一个") { model.sheet = .register }.buttonStyle(.link)
            }
            .font(.caption).frame(maxWidth: .infinity)
        }
        .padding(28)
        .frame(width: 420)
    }

    private func submit() async {
        errors = [:]
        if !Validate.email(email) { errors["email"] = "请输入有效的邮箱地址"; return }
        if password.isEmpty { errors["password"] = "请输入密码"; return }
        busy = true
        defer { busy = false }
        do {
            try await model.session.login(email: email.trimmingCharacters(in: .whitespaces), password: password)
            model.say("欢迎回来，\(model.session.user?.nickname ?? "")")
            model.loginSucceeded()
        } catch let e as ApiError {
            // 不区分「邮箱不存在」与「密码错误」
            errors["form"] = e.status == 401 ? "邮箱或密码不正确" : e.message
        } catch {
            errors["form"] = "网络异常，请稍后再试"
        }
    }
}

struct RegisterSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var nickname = ""
    @State private var password = ""
    @State private var avatarId = "neo"
    @State private var errors: [String: String] = [:]
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("CREATE ACCOUNT").font(.system(size: 11, weight: .semibold)).tracking(2).foregroundStyle(.tertiary)
                Text("领一个身份").font(.title.weight(.semibold))
                Text("挑一颗星球当头像，然后写下你的第一枚胶囊。").foregroundStyle(.secondary)
            }
            Field(label: "邮箱", hint: "作为登录账号，注册后不可修改。", error: errors["email"]) { TextField("you@example.com", text: $email) }
            Field(label: "昵称", hint: "全站唯一，注册后可以改。", error: errors["nickname"]) {
                TextField("2–20 个字符", text: $nickname).onChange(of: nickname) { errors["nickname"] = nil }
            }
            Field(label: "密码", hint: "至少 8 位，同时包含字母和数字", error: errors["password"]) { SecureField("设置密码", text: $password) }
            HStack {
                Text("头像").font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                Text("十选一，不支持上传").font(.caption).foregroundStyle(.tertiary)
            }
            AvatarPicker(selection: $avatarId)
            if let f = errors["form"] { Text(f).font(.callout).foregroundStyle(Color.danger) }
            HStack {
                Button("取消") { model.afterLogin = nil; dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(busy ? "正在创建…" : "创建账号，开始写胶囊") { Task { await submit() } }
                    .buttonStyle(.glassProminent).tint(.frostDeep).keyboardShortcut(.defaultAction).disabled(busy)
            }
            .controlSize(.large)
            HStack(spacing: 4) {
                Text("已经有账号？").foregroundStyle(.tertiary)
                Button("去登录") { model.sheet = .login }.buttonStyle(.link)
            }
            .font(.caption).frame(maxWidth: .infinity)
        }
        .padding(28)
        .frame(width: 520)
    }

    private func submit() async {
        errors = [:]
        if !Validate.email(email) { errors["email"] = "请输入有效的邮箱地址"; return }
        if !Validate.nickname(nickname) { errors["nickname"] = Validate.nicknameMsg; return }
        if !Validate.password(password) { errors["password"] = Validate.passwordMsg; return }
        busy = true
        defer { busy = false }
        do {
            try await model.session.register(email: email.trimmingCharacters(in: .whitespaces), password: password,
                                             nickname: nickname.trimmingCharacters(in: .whitespaces), avatarId: avatarId)
            model.say("你好，\(model.session.user?.nickname ?? "")")
            if model.afterLogin == nil { model.afterLogin = .create }
            model.loginSucceeded()
        } catch {
            errors = Validate.fieldErrors(error)
            if (error as? ApiError)?.status == 409, errors["nickname"] == nil, errors["email"] == nil { errors["form"] = (error as? ApiError)?.message }
        }
    }
}

/// 账号设置：资料 / 头像 / 改密码 + 本机开关
struct AccountSettingsView: View {
    @Environment(AppModel.self) private var model
    var inSettingsWindow = false
    @State private var nickname = ""
    @State private var avatarId = ""
    @State private var errors: [String: String] = [:]
    @State private var busy = false
    @State private var current = ""
    @State private var next = ""
    @State private var confirm = ""
    @State private var pwdBusy = false
    @State private var pwdMsg: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if !inSettingsWindow { MeHeader() }
                if let u = model.session.user {
                    HStack(alignment: .top, spacing: 16) {
                        profile(u).frame(maxWidth: .infinity)
                        VStack(spacing: 16) {
                            password
                            local
                        }
                        .frame(width: inSettingsWindow ? 300 : 360)
                    }
                    .onAppear { nickname = u.nickname; avatarId = u.avatarId }
                    .onChange(of: u) { nickname = u.nickname; avatarId = u.avatarId }
                } else {
                    EmptyState(title: "还没有登录", text: "登录后可以修改昵称、头像和密码。") {
                        Button("去登录") { model.sheet = .login; model.bringToFront() }.buttonStyle(.glass)
                    }
                    local.frame(maxWidth: 420)
                }
            }
            .padding(.horizontal, 22).padding(.vertical, 8)
        }
        .navigationTitle("账号设置")
    }

    private func profile(_ u: User) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("PROFILE").font(.system(size: 11, weight: .semibold)).tracking(2).foregroundStyle(.tertiary)
            Text("基本信息").font(.headline)
            Field(label: "邮箱", hint: "邮箱是登录账号，不可修改。") { TextField("", text: .constant(u.email)).disabled(true) }
            Field(label: "昵称", hint: "2–20 个字符，全站唯一。", error: errors["nickname"]) {
                TextField("", text: $nickname).onChange(of: nickname) { errors["nickname"] = nil }
            }
            Text("头像").font(.callout.weight(.semibold)).foregroundStyle(.secondary)
            AvatarPicker(selection: $avatarId)
            if let f = errors["form"] { Text(f).font(.callout).foregroundStyle(Color.danger) }
            HStack {
                Button(busy ? "保存中…" : "保存更改") { Task { await save(u) } }
                    .buttonStyle(.glassProminent).tint(.frostDeep).disabled(busy)
                Button("还原") { nickname = u.nickname; avatarId = u.avatarId; errors = [:] }.buttonStyle(.glass)
            }
            .controlSize(.large)
        }
        .padding(20)
        .glassPanel(18)
    }

    private var password: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("SECURITY").font(.system(size: 11, weight: .semibold)).tracking(2).foregroundStyle(.tertiary)
            Text("修改密码").font(.headline)
            Field(label: "当前密码", error: errors["current"]) { SecureField("", text: $current) }
            Field(label: "新密码", error: errors["next"]) { SecureField("", text: $next) }
            Field(label: "再输一次新密码", error: errors["confirm"]) { SecureField("", text: $confirm) }
            Text(pwdMsg ?? "修改成功后，这个账号在所有设备上的登录都会失效，需要重新登录。")
                .font(.caption).foregroundStyle(pwdMsg == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(Color.online))
            Button(pwdBusy ? "更新中…" : "更新密码") { Task { await changePassword() } }
                .buttonStyle(.glass).controlSize(.large).disabled(pwdBusy)
        }
        .padding(20)
        .glassPanel(18)
    }

    private var local: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 12) {
            Text("THIS MAC").font(.system(size: 11, weight: .semibold)).tracking(2).foregroundStyle(.tertiary)
            Text("本机").font(.headline)
            Toggle(isOn: $model.notifyEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("胶囊开启时通知我")
                    Text("我创建的和我收藏的胶囊到点时发系统通知；点通知直接打开并播放开启。").font(.caption).foregroundStyle(.tertiary)
                }
            }
            if model.notifier.authorized == false, model.notifyEnabled {
                Text("系统通知权限未开启：请到「系统设置 › 通知 › HelloTime Pro」打开。").font(.caption).foregroundStyle(Color.glow)
            }
            Toggle(isOn: $model.showTray) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("在菜单栏显示图标")
                    Text("连接状态、即将开启的胶囊，以及写一枚 / 开启胶囊 / 导出胶囊的快捷入口。").font(.caption).foregroundStyle(.tertiary)
                }
            }
            Text("登录凭据保存在：\(model.tokenStorage)").font(.caption2).foregroundStyle(.tertiary)
        }
        .toggleStyle(.switch)
        .padding(20)
        .glassPanel(18)
    }

    private func save(_ u: User) async {
        errors = [:]
        let nick = nickname.trimmingCharacters(in: .whitespaces)
        let changedNick = nick != u.nickname ? nick : nil
        let changedAvatar = avatarId != u.avatarId ? avatarId : nil
        if changedNick == nil, changedAvatar == nil { model.say("没有需要保存的修改"); return }
        if let n = changedNick, !Validate.nickname(n) { errors["nickname"] = Validate.nicknameMsg; return }
        busy = true
        defer { busy = false }
        do {
            _ = try await model.api.updateProfile(nickname: changedNick, avatarId: changedAvatar)
            await model.session.refreshMe()
            model.say("资料已更新")
        } catch {
            errors = Validate.fieldErrors(error)
        }
    }

    private func changePassword() async {
        errors = [:]; pwdMsg = nil
        if current.isEmpty { errors["current"] = "请输入当前密码"; return }
        if !Validate.password(next) { errors["next"] = "新密码至少 8 位，且同时包含字母和数字"; return }
        if next != confirm { errors["confirm"] = "两次输入的新密码不一致"; return }
        pwdBusy = true
        do {
            try await model.api.changePassword(current: current, new: next)
            current = ""; next = ""; confirm = ""
            pwdMsg = "密码已更新。3 秒后将自动登出，请用新密码重新登录。"
            try? await Task.sleep(for: .seconds(3))
            await model.session.logout(callServer: false)
            model.sheet = .login
        } catch {
            errors["current"] = (error as? ApiError)?.message ?? "修改失败，请稍后再试"
        }
        pwdBusy = false
    }
}

/// Settings 场景（⌘,）：同一个账号设置页
struct SettingsWindow: View {
    var body: some View {
        AccountSettingsView(inSettingsWindow: true)
            .frame(width: 760, height: 620)
            .background { MeshBackground() }
    }
}
