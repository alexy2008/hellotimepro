import Foundation
import Observation

enum Tab: Hashable { case plaza, open, create, me }
enum AppTheme: String { case dark, light }

struct Draft: Codable, Equatable {
    var title = ""
    var content = ""
    var openAt = Date.now.addingTimeInterval(3600)
    var inPlaza = true
}

@MainActor
@Observable
final class AppStore {
    let api = APIClient()
    private(set) var session = 0
    private(set) var accessToken: String?
    private(set) var refreshToken: String?
    private(set) var currentUser: User?
    private(set) var changeRevision = 0
    private(set) var tabReselectCount = 0
    var theme: AppTheme = .light
    var skin: Skin = .paper
    var selectedTab: Tab = .plaza
    var showAuthSheet = false
    var loginPrompt: String?
    var banner: String?
    private var pendingTab: Tab?
    private var pendingOrigin: Tab = .plaza
    private var checked: (CapsuleDetail, Int, Date)?

    private let defaults = UserDefaults.standard
    private let authKey = "hellotime.auth"
    var canAccessProtected: Bool { currentUser != nil }
    var apiBaseDescription: String { api.baseURL.absoluteString }

    init() {
        if let raw = defaults.string(forKey: "hellotime.theme"), let mode = AppTheme(rawValue: raw) { theme = mode }
        if let raw = defaults.string(forKey: "hellotime.skin"), let choice = Skin(rawValue: raw) { skin = choice }
        if let data = defaults.data(forKey: authKey),
           let auth = try? JSONDecoder().decode(PersistedAuth.self, from: data) {
            refreshToken = auth.refreshToken
            currentUser = auth.user
        }
        api.sessionID = { [weak self] in self?.session ?? 0 }
        api.getAccessToken = { [weak self] in self?.accessToken }
        api.getRefreshToken = { [weak self] in self?.refreshToken }
        api.onTokensRefreshed = { [weak self] a, r in
            self?.accessToken = a
            self?.refreshToken = r
            self?.persistAuth()
        }
        api.onAuthLost = { [weak self] in self?.clearSession() }
    }

    func toggleTheme() {
        theme = theme == .dark ? .light : .dark
        defaults.set(theme.rawValue, forKey: "hellotime.theme")
    }

    func setSkin(_ choice: Skin) {
        skin = choice
        defaults.set(choice.rawValue, forKey: "hellotime.skin")
    }

    func selectTab(_ tab: Tab, reselect: Bool = false) {
        if !canAccessProtected && (tab == .create || tab == .me) {
            beginAuth(target: tab, confirmation: tab == .create ? "登录后才能写胶囊" : nil)
        } else if reselect && selectedTab == tab {
            tabReselectCount += 1
        } else { selectedTab = tab }
    }

    func requireLogin() { beginAuth(target: nil, confirmation: "登录后才能收藏") }

    private func beginAuth(target: Tab?, confirmation: String?) {
        pendingTab = target
        pendingOrigin = selectedTab
        if let confirmation { loginPrompt = confirmation }
        else { showAuthSheet = true }
    }

    func login(email: String, password: String) async throws {
        apply(try await api.login(LoginRequest(email: email, password: password)))
    }

    func register(email: String, password: String, nickname: String, avatarId: String) async throws {
        apply(try await api.register(RegisterRequest(email: email, password: password, nickname: nickname, avatarId: avatarId)))
    }

    func logout(revoke: Bool = true) async {
        let token = refreshToken
        clearSession()
        if revoke, let token { try? await api.logout(refreshToken: token) }
    }

    private func apply(_ tokens: AuthTokens) {
        if let old = currentUser?.id, old != tokens.user.id { removeDraft(for: old) }
        session += 1
        checked = nil
        accessToken = tokens.accessToken
        refreshToken = tokens.refreshToken
        currentUser = tokens.user
        persistAuth()
        showAuthSheet = false
        selectedTab = pendingTab ?? pendingOrigin
        pendingTab = nil
    }

    private func clearSession() {
        if let owner = currentUser?.id { removeDraft(for: owner) }
        session += 1
        checked = nil
        accessToken = nil
        refreshToken = nil
        currentUser = nil
        defaults.removeObject(forKey: authKey)
        if selectedTab == .create || selectedTab == .me { selectedTab = .plaza }
    }

    func setCurrentUser(_ user: User) {
        guard user.id == currentUser?.id else { return }
        currentUser = user
        persistAuth()
    }

    func markCapsulesChanged() { changeRevision += 1 }

    func remember(_ capsule: CapsuleDetail) { checked = (capsule, session, .now.addingTimeInterval(5)) }
    func takeChecked(_ code: String) -> CapsuleDetail? {
        defer { checked = nil }
        guard let (cap, version, expires) = checked, cap.code == code, version == session, expires > .now else { return nil }
        return cap
    }

    func loadDraft(for owner: String) -> Draft {
        guard let data = defaults.data(forKey: "hellotime.draft.\(owner)"),
              var draft = try? JSONDecoder().decode(Draft.self, from: data) else { return Draft() }
        draft.openAt = DateUtil.clampOpen(draft.openAt)
        return draft
    }

    func saveDraft(_ draft: Draft, for owner: String) {
        guard currentUser?.id == owner, let data = try? JSONEncoder().encode(draft) else { return }
        defaults.set(data, forKey: "hellotime.draft.\(owner)")
    }

    func removeDraft(for owner: String) { defaults.removeObject(forKey: "hellotime.draft.\(owner)") }

    func report(_ error: Error) {
        guard !(error is CancellationError) else { return }
        banner = (error as? LocalizedError)?.errorDescription ?? "发生未知错误"
    }

    private func persistAuth() {
        guard let token = refreshToken, let user = currentUser,
              let data = try? JSONEncoder().encode(PersistedAuth(refreshToken: token, user: user)) else { return }
        defaults.set(data, forKey: authKey)
    }
}

private struct PersistedAuth: Codable {
    let refreshToken: String
    let user: User
}
