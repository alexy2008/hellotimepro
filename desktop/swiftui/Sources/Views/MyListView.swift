// ============================================================
// 我创建的 / 我收藏的：共用页头（头像、昵称、邮箱、三项统计）+ 原生 List。
// - 我创建的：右键菜单 / ⌫ 删除，二次确认（文案照 spec/ui/copy.md §3）
// - 我收藏的：心形按钮取消收藏
// - 「加载更多」从实际条数续页（MyListStore，2.0 前端复核规则）
// ============================================================

import SwiftUI
import HelloTimeKit

struct MeHeader: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if let u = model.session.user {
            HStack(spacing: 16) {
                AvatarView(id: u.avatarId, size: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(u.nickname).font(.title2.weight(.semibold))
                    Text(u.email).font(.system(.caption, design: .monospaced)).foregroundStyle(.tertiary)
                }
                Spacer()
                let s = model.myStats.stats
                stat(s?.created, "写下的胶囊")
                stat(s?.unopened, "还在封存中")
                stat(s?.favoritesReceived, "被收藏的次数")
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
            .glassPanel(18)
            .task { await model.myStats.refresh() }
        }
    }

    private func stat(_ n: Int?, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(n.map(Fmt.num) ?? "—").font(.system(size: 24, weight: .semibold, design: .rounded)).monospacedDigit()
                .contentTransition(.numericText())
            Text(label).font(.caption).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 10)
    }
}

struct MyListView: View {
    @Environment(AppModel.self) private var model
    let kind: MyListStore.Kind
    @State private var store: MyListStore
    @State private var selection: CapsuleListItem.ID?
    @State private var pendingDelete: CapsuleListItem?

    init(kind: MyListStore.Kind) {
        self.kind = kind
        _store = State(initialValue: MyListStore(kind: kind, api: AppModel.shared.api))
    }

    var body: some View {
        VStack(spacing: 14) {
            MeHeader()
            Group {
                if store.error && store.items == nil {
                    EmptyState(title: "加载失败", text: "请稍后再试。") {
                        Button("重试") { Task { await store.load() } }.buttonStyle(.glass)
                    }
                } else if let items = store.items {
                    if items.isEmpty { empty } else { list(items) }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
            if kind == .created {
                Text("胶囊的内容与开启时间封存后不可修改；你可以随时删除自己写的胶囊，无论它是否已经开启。点胶囊码可以复制。")
                    .font(.caption).foregroundStyle(.tertiary).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 8)
        .navigationTitle(kind == .created ? "我创建的" : "我收藏的")
        .task { await store.load() }
        .confirmationDialog("删除这枚胶囊？", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            presenting: pendingDelete) { c in
            Button("删除", role: .destructive) { Task { await delete(c) } }
            Button("再想想", role: .cancel) {}
        } message: { c in
            Text("《\(c.title)》会被永久删除。持有胶囊码 \(c.code) 的人将无法再打开它，它也会从所有收藏过它的人的列表里消失。\n\n此操作不可恢复。")
        }
    }

    @ViewBuilder private var empty: some View {
        if kind == .created {
            EmptyState(title: "还没有写下任何胶囊", text: "第一枚，写给一年后的自己怎么样？") {
                Button("写一枚胶囊") { model.go(.create) }.buttonStyle(.glassProminent).tint(.frostDeep)
            }
        } else {
            EmptyState(title: "还没有收藏", text: "去广场看看别人写给未来的话，遇到想等的那一枚，就点亮它的心。") {
                Button("去胶囊广场") { model.go(.plaza) }.buttonStyle(.glass)
            }
        }
    }

    private func list(_ items: [CapsuleListItem]) -> some View {
        List(selection: $selection) {
            ForEach(items) { c in
                row(c)
                    .tag(c.id)
                    .contextMenu {
                        Button("打开") { model.openCapsule(c.code) }
                        Button("复制胶囊码") { model.copy(code: c.code) }
                        Divider()
                        if kind == .created {
                            Button("删除…", role: .destructive) { pendingDelete = c }
                        } else {
                            Button("取消收藏") { Task { await unfavorite(c) } }
                        }
                    }
                    .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .trailing).combined(with: .opacity)))
            }
            if store.hasMore {
                Button(store.moreBusy ? "加载中…" : "加载更多") { Task { await store.loadMore() } }
                    .buttonStyle(.glass).frame(maxWidth: .infinity).disabled(store.moreBusy)
                    .listRowSeparator(.hidden)
            }
        }
        .scrollContentBackground(.hidden)
        .listStyle(.inset)
        .padding(6)
        .glassPanel(18)
        .contextMenu(forSelectionType: CapsuleListItem.ID.self) { _ in } primaryAction: { ids in
            if let id = ids.first, let c = items.first(where: { $0.id == id }) { model.openCapsule(c.code) }
        }
        .onDeleteCommand {
            guard let id = selection, let c = items.first(where: { $0.id == id }) else { return }
            if kind == .created { pendingDelete = c } else { Task { await unfavorite(c) } }
        }
    }

    private func row(_ c: CapsuleListItem) -> some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let opened = c.isOpened || c.openAt <= ctx.date
            HStack(spacing: 12) {
                MiniCapsule(opened: opened)
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    Button(c.code) { model.copy(code: c.code) }
                        .buttonStyle(.plain).font(.system(.caption, design: .monospaced)).foregroundStyle(.tertiary)
                        .help("点击复制胶囊码")
                }
                Spacer()
                HStack(spacing: 4) {
                    if kind == .created { Badge(text: c.inPlaza ? "广场公开" : "仅凭码可见") }
                    Badge(text: opened ? "已开启" : "封存中", kind: opened ? .opened : .sealed)
                }
                Text(opened ? "\(Fmt.date(c.openAt)) 开启" : "还有 \(Fmt.span(c.openAt.timeIntervalSince(ctx.date)))")
                    .font(.callout).foregroundStyle(opened ? Color.glow : Color.frost)
                    .frame(width: 150, alignment: .trailing)
                Label("\(c.favoriteCount)", systemImage: "heart").font(.caption).foregroundStyle(.secondary).frame(width: 54, alignment: .trailing)
                if kind == .created {
                    Button { pendingDelete = c } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless).foregroundStyle(.secondary).help("删除")
                } else {
                    Button { Task { await unfavorite(c) } } label: { Image(systemName: "heart.fill").foregroundStyle(Color.heart) }
                        .buttonStyle(.borderless).help("取消收藏")
                }
            }
            .padding(.vertical, 6)
        }
    }

    private func delete(_ c: CapsuleListItem) async {
        do {
            try await store.delete(c)
            model.notifier.cancel(id: c.id)
            model.say("已删除《\(c.title)》")
            await model.myStats.refresh()
            await model.plaza.refreshAll()
        } catch {
            model.say((error as? ApiError)?.message ?? "删除失败，请稍后再试")
        }
    }

    private func unfavorite(_ c: CapsuleListItem) async {
        do {
            try await store.unfavorite(c)
            if c.creator.nickname != model.session.user?.nickname { model.notifier.cancel(id: c.id) }
            model.plaza.patchFavorited(id: c.id, favorited: false, count: max(0, c.favoriteCount - 1))
            await model.myStats.refresh()
        } catch {
            model.say((error as? ApiError)?.message ?? "操作失败，请稍后再试")
        }
    }
}
