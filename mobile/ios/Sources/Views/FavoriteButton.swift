// 收藏按钮：匿名→引导登录；登录→乐观切换。sm（卡片）/ md（详情）两档。

import SwiftUI

struct FavoriteButton: View {
    @Environment(\.palette) private var palette
    @Environment(AppStore.self) private var store
    let id: String
    var favoritedByMe: Bool
    var favoriteCount: Int
    var size: BtnSize = .sm
    var onChange: ((Bool, Int) -> Void)? = nil

    @State private var active: Bool
    @State private var count: Int
    @State private var busy = false

    init(id: String, favoritedByMe: Bool, favoriteCount: Int, size: BtnSize = .sm, onChange: ((Bool, Int) -> Void)? = nil) {
        self.id = id; self.favoritedByMe = favoritedByMe; self.favoriteCount = favoriteCount
        self.size = size; self.onChange = onChange
        _active = State(initialValue: favoritedByMe)
        _count = State(initialValue: favoriteCount)
    }

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: Space.s1) {
                Image(systemName: active ? "heart.fill" : "heart")
                    .foregroundStyle(active ? palette.favoriteActive : palette.favoriteInactive)
                if size == .md {
                    Text("收藏 · \(count)").foregroundStyle(palette.textSecondary)
                } else {
                    Text("\(count)").font(.system(size: FontSize.xs)).foregroundStyle(palette.textMuted)
                }
            }
            .font(.system(size: size == .md ? FontSize.base : FontSize.sm))
            .modifier(MdChrome(enabled: size == .md))
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .accessibilityLabel(active ? "取消收藏" : "收藏")
        .accessibilityIdentifier("favorite-button")
        .onChange(of: favoritedByMe) { active = favoritedByMe }
        .onChange(of: favoriteCount) { count = favoriteCount }
    }

    private func toggle() {
        guard store.canAccessProtected else { store.requireLogin(); return }
        guard !busy else { return }
        let session = store.session
        busy = true
        Task {
            defer { busy = false }
            do {
                if active {
                    try await store.api.unfavorite(capsuleId: id)
                    guard session == store.session else { return }
                    active = false; count = max(0, count - 1)
                } else {
                    let r = try await store.api.favorite(capsuleId: id)
                    guard session == store.session else { return }
                    active = true; count = r.favoriteCount
                }
                onChange?(active, count)
                store.markCapsulesChanged()
            } catch { store.report(error) }
        }
    }
}

private struct MdChrome: ViewModifier {
    @Environment(\.palette) private var palette
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled {
            content.padding(.vertical, Space.s2).padding(.horizontal, Space.s4)
                .background(palette.surface2).clipShape(RoundedRectangle(cornerRadius: palette.radius.md, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: palette.radius.md, style: .continuous).stroke(palette.borderDefault, lineWidth: 1))
        } else { content }
    }
}
