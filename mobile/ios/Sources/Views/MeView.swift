// 「我的」Tab（移动版）：个人头 + 链接（我创建的/我收藏的/账号设置/关于）+ 登出。
// 子屏经 NavigationStack 压栈。= desktop/swiftui MeView（侧栏 IA 改为移动列表导航）。
import SwiftUI

enum MeRoute: Hashable { case created, favorites, profile, about }

struct MeView: View {
    @Environment(\.palette) private var palette
    @Environment(AppStore.self) private var store

    @State private var stats: MyStats?
    @State private var statsFailed = false
    @State private var statsRetry = 0
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.s4) {
                    header
                    statistics
                    linkRow("我创建的", icon: "square.and.pencil", route: .created)
                    linkRow("我收藏的", icon: "heart", route: .favorites)
                    linkRow("账号设置", icon: "gearshape", route: .profile)
                    linkRow("关于", icon: "info.circle", route: .about)
                    Button { Task { await store.logout() } } label: {
                        Label("登出", systemImage: "arrow.backward.square")
                            .font(.system(size: FontSize.base, weight: .medium)).foregroundStyle(palette.dangerFg)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(Space.s4)
                            .background(palette.surface1).clipShape(RoundedRectangle(cornerRadius: palette.radius.lg))
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("logout")
                }
                .padding(Space.s4)
            }
            .background(palette.surface0)
            .navigationTitle("我的").navigationBarTitleDisplayMode(.inline)
            .mobileAppearance()
            .task(id: [store.changeRevision, statsRetry]) {
                do { stats = try await store.api.myStats(); statsFailed = false }
                catch { if !Task.isCancelled { statsFailed = true } }
            }
            .navigationDestination(for: MeRoute.self) { route in
                switch route {
                case .created:   MyCapsuleList(favorites: false)
                case .favorites: MyCapsuleList(favorites: true)
                case .profile:   MeProfileContent()
                case .about:     AboutView()
                }
            }
            .navigationDestination(for: String.self) { code in CapsuleDetailView(code: code) }
        }
        .onChange(of: store.tabReselectCount) {
            if store.selectedTab == .me { path = NavigationPath() }
        }
    }

    @ViewBuilder private var statistics: some View {
        if let stats {
            VStack(alignment: .leading, spacing: Space.s3) {
                Text("个人统计").font(palette.display(FontSize.lg)).foregroundStyle(palette.textPrimary)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), spacing: Space.s3) {
                    ForEach(stats.metrics, id: \.0) { title, count in
                        VStack(alignment: .leading, spacing: Space.s1) {
                            Text(count.formatted()).font(.title3.monospacedDigit()).foregroundStyle(palette.signalPrimary)
                            Text(title).font(.footnote).foregroundStyle(palette.textSecondary)
                        }
                    }
                }
            }.cardStyle(padding: Space.s4).accessibilityIdentifier("me-stats")
        }
        if statsFailed { Button("重试个人统计") { statsRetry += 1 }.buttonStyle(.ht(.ghost)) }
    }

    private var header: some View {
        HStack(spacing: Space.s3) {
            if let u = store.currentUser {
                AvatarView(avatarId: u.avatarId, nickname: u.nickname, size: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(u.nickname).font(.system(size: FontSize.lg, weight: .semibold)).foregroundStyle(palette.textPrimary)
                    Text(u.email).font(.system(size: FontSize.sm)).foregroundStyle(palette.textMuted)
                }
            }
            Spacer()
        }
        .padding(Space.s4)
        .background(palette.surface1).clipShape(RoundedRectangle(cornerRadius: palette.radius.lg))
    }

    private func linkRow(_ title: String, icon: String, route: MeRoute) -> some View {
        NavigationLink(value: route) {
            HStack(spacing: Space.s3) {
                Image(systemName: icon).foregroundStyle(palette.signalPrimary).frame(width: 24)
                Text(title).font(.system(size: FontSize.base)).foregroundStyle(palette.textPrimary)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: FontSize.sm)).foregroundStyle(palette.textMuted)
            }
            .padding(Space.s4)
            .background(palette.surface1).clipShape(RoundedRectangle(cornerRadius: palette.radius.lg))
        }
        .buttonStyle(.plain)
    }
}

private struct MyCapsuleList: View {
    @Environment(\.palette) private var palette
    @Environment(AppStore.self) private var store
    let favorites: Bool
    @State private var items: [CapsuleListItem] = []
    @State private var total = 0
    @State private var nextPage = 1
    @State private var loading = true
    @State private var failed = false
    @State private var pendingDelete: CapsuleListItem?
    @State private var deleting = false
    @State private var revision = 0
    @State private var notice: String?

    private let size = 15
    private var title: String { favorites ? "我收藏的" : "我创建的" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s4) {
                Text("共 \(total) 条").font(.footnote).foregroundStyle(palette.textMuted)
                if let notice { HTAlert(variant: .success, text: notice) }
                if failed {
                    HTAlert(variant: .danger, text: "列表加载失败，请重试").accessibilityIdentifier("list-error")
                    Button("重试") { Task { await load(repair: !items.isEmpty) } }
                        .buttonStyle(.ht(.ghost)).accessibilityIdentifier("list-retry")
                }
                if loading && items.isEmpty { ProgressView().frame(maxWidth: .infinity, minHeight: 120) }
                else if !failed && items.isEmpty {
                    Text(favorites ? "还没有收藏任何胶囊" : "还没有创建任何胶囊").accessibilityIdentifier("list-empty")
                    Button(favorites ? "去广场" : "写一枚胶囊") { store.selectTab(favorites ? .plaza : .create) }
                        .buttonStyle(.ht(.ghost))
                }
                LazyVStack(spacing: Space.s3) {
                    ForEach(items) { item in
                        CapsuleCard(capsule: item, showCreator: favorites) {
                            if favorites {
                                FavoriteButton(id: item.id, favoritedByMe: item.favoritedByMe, favoriteCount: item.favoriteCount) { active, _ in
                                    if !active { drop(item.id); notice = "已取消收藏" }
                                }
                            } else {
                                Button("删除") { pendingDelete = item }.buttonStyle(.ht(.danger, .sm))
                                    .disabled(deleting).accessibilityIdentifier("delete-capsule")
                            }
                        }
                    }
                }
                if items.count < total && !failed {
                    Button(loading ? "加载中…" : "加载更多") { Task { await load(more: true) } }
                        .buttonStyle(.ht(.ghost)).disabled(loading).accessibilityIdentifier("list-next")
                }
                if !favorites {
                    Text("胶囊的内容与开启时间封存后不可修改；你可以随时删除自己写的胶囊，无论它是否已经开启。")
                        .font(.footnote).foregroundStyle(palette.textMuted)
                }
            }.padding(Space.s4)
        }
        .background(palette.surface0).foregroundStyle(palette.textPrimary)
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        .mobileAppearance()
        .task { await load() }
        .refreshable { await load() }
        .alert("删除这枚胶囊？", isPresented: Binding(
            get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }
        ), presenting: pendingDelete) { item in
            Button("再想想", role: .cancel) {}
            Button("删除", role: .destructive) { delete(item) }.accessibilityIdentifier("confirm-ok")
        } message: { item in
            Text("《\(item.title)》会被永久删除。持有胶囊码 \(item.code) 的人将无法再打开它，它也会从所有收藏过它的人的列表里消失。\n此操作不可恢复。")
        }
    }

    private func load(more: Bool = false, repair: Bool = false) async {
        if more && (loading || items.count >= total) { return }
        revision += 1
        let request = revision
        let session = store.session
        loading = true; failed = false
        let page = more ? nextPage : repair ? items.count / size + 1 : 1
        defer { if revision == request { loading = false } }
        do {
            let result = try await (favorites ? store.api.myFavorites(page: page, pageSize: size)
                                              : store.api.myCapsules(page: page, pageSize: size))
            guard !Task.isCancelled, request == revision, session == store.session else { return }
            let snapshot = Array(items.prefix((page - 1) * size)) + result.items
            var seen = Set<String>()
            items = Array(snapshot.filter { seen.insert($0.id).inserted }.prefix(result.pagination.total))
            total = result.pagination.total
            nextPage = page + 1
            if result.items.isEmpty, items.count < total, page > 1 { await load() }
        } catch {
            if !Task.isCancelled, request == revision, session == store.session { failed = true }
        }
    }

    private func drop(_ id: String) {
        items.removeAll { $0.id == id }
        total = max(0, total - 1)
        Task { await load(repair: true) }
    }

    private func delete(_ item: CapsuleListItem) {
        guard !deleting else { return }
        deleting = true
        let session = store.session
        Task {
            defer { deleting = false }
            do {
                try await store.api.deleteCapsule(id: item.id)
                guard session == store.session else { return }
                drop(item.id)
                store.markCapsulesChanged()
                notice = "已删除《\(item.title)》"
            } catch { if session == store.session { store.report(error) } }
        }
    }
}

// MARK: - 账号设置

private struct MeProfileContent: View {
    @Environment(\.palette) private var palette
    @Environment(AppStore.self) private var store
    @State private var avatars: [Avatar] = []
    @State private var nickname = ""
    @State private var avatarId: String?
    @State private var profileBusy = false
    @State private var profileMsg: (AlertVariant, String)?

    @State private var oldPwd = ""
    @State private var newPwd = ""
    @State private var confirmPwd = ""
    @State private var pwdBusy = false
    @State private var pwdMsg: (AlertVariant, String)?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s5) {
                basicCard
                passwordCard
            }
            .padding(Space.s4)
        }
        .background(palette.surface0)
        .navigationTitle("账号设置").navigationBarTitleDisplayMode(.inline)
        .mobileAppearance()
        .task {
            if avatars.isEmpty { avatars = (try? await store.api.avatars()) ?? [] }
            if let u = store.currentUser { nickname = u.nickname; avatarId = u.avatarId }
        }
    }

    private var basicCard: some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            Text("基本信息").font(.system(size: FontSize.lg, weight: .semibold)).foregroundStyle(palette.textPrimary)
            VStack(alignment: .leading, spacing: Space.s2) {
                FieldLabel(text: "邮箱")
                Text(store.currentUser?.email ?? "").font(.system(size: FontSize.base)).foregroundStyle(palette.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, Space.s3).padding(.horizontal, Space.s4)
                    .background(palette.surface2).clipShape(RoundedRectangle(cornerRadius: palette.radius.md, style: .continuous))
            }
            VStack(alignment: .leading, spacing: Space.s2) {
                FieldLabel(text: "昵称")
                TextField("", text: $nickname).fieldStyle().accessibilityIdentifier("profile-nickname")
            }
            VStack(alignment: .leading, spacing: Space.s2) { FieldLabel(text: "头像"); AvatarPicker(avatars: avatars, selected: $avatarId) }
            if avatars.isEmpty { Button("重试加载头像") { Task { avatars = (try? await store.api.avatars()) ?? [] } } }
            if let m = profileMsg { HTAlert(variant: m.0, text: m.1) }
            HStack {
                Spacer()
                Button("重置") { if let u = store.currentUser { nickname = u.nickname; avatarId = u.avatarId } }.buttonStyle(.ht(.ghost, .md))
                Button { saveProfile() } label: { HStack { if profileBusy { ProgressView().controlSize(.small) }; Text(profileBusy ? "保存中…" : "保存") } }
                    .buttonStyle(.ht(.primary, .md)).disabled(profileBusy)
            }
        }
        .cardStyle()
    }

    private var passwordCard: some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            Text("修改密码").font(.system(size: FontSize.lg, weight: .semibold)).foregroundStyle(palette.textPrimary)
            secure("当前密码", text: $oldPwd)
            secure("新密码", text: $newPwd, hint: "至少 8 位且含字母和数字；保存后所有 refresh token 会被吊销。")
            secure("确认新密码", text: $confirmPwd)
            if let m = pwdMsg { HTAlert(variant: m.0, text: m.1) }
            HStack {
                Spacer()
                Button { changePassword() } label: { HStack { if pwdBusy { ProgressView().controlSize(.small) }; Text(pwdBusy ? "更新中…" : "更新密码") } }
                    .buttonStyle(.ht(.primary, .md)).disabled(pwdBusy || oldPwd.isEmpty || newPwd.count < 8)
            }
        }
        .cardStyle()
    }

    private func secure(_ l: String, text: Binding<String>, hint: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            FieldLabel(text: l)
            SecureField("", text: text).fieldStyle()
            if let hint { Text(hint).font(.system(size: FontSize.sm)).foregroundStyle(palette.textMuted) }
        }
    }

    private func saveProfile() {
        guard !profileBusy, let u = store.currentUser else { return }
        profileMsg = nil
        guard nickname.trimmed.validNickname else {
            profileMsg = (.danger, "昵称须为 2–20 位字母、数字、下划线或连字符"); return
        }
        let newNick = nickname.trimmed != u.nickname ? nickname.trimmed : nil
        let newAvatar = (avatarId != nil && avatarId != u.avatarId) ? avatarId : nil
        if newNick == nil && newAvatar == nil { profileMsg = (.info, "没有需要保存的修改"); return }
        profileBusy = true
        Task {
            defer { profileBusy = false }
            do {
                let updated = try await store.api.updateProfile(UpdateProfileRequest(nickname: newNick, avatarId: newAvatar))
                store.setCurrentUser(updated)
                profileMsg = (.success, "已保存")
            } catch { profileMsg = (.danger, (error as? LocalizedError)?.errorDescription ?? "保存失败") }
        }
    }

    private func changePassword() {
        guard !pwdBusy else { return }
        pwdMsg = nil
        if newPwd != confirmPwd { pwdMsg = (.danger, "两次输入的新密码不一致"); return }
        guard newPwd.validNewPassword else { pwdMsg = (.danger, "密码须为 8–128 位，并含字母和数字"); return }
        pwdBusy = true
        Task {
            defer { pwdBusy = false }
            do {
                try await store.api.changePassword(ChangePasswordRequest(currentPassword: oldPwd, newPassword: newPwd))
                await store.logout(revoke: false)
                store.banner = "密码已更新，请重新登录"
                store.selectTab(.me)
            } catch { pwdMsg = (.danger, (error as? LocalizedError)?.errorDescription ?? "修改失败") }
        }
    }
}
