// ============================================================
// 胶囊广场（独立菜单项）：搜索（标题或昵称，300ms 防抖）、筛选（带计数）、排序放在工作区头部
// （不放窗口工具栏：工具栏横跨整个窗口，会压到左侧菜单区的头部）；
// 卡片网格 + 页码。对照 react-ts 首页下半部分与 stores/plaza.ts。
// ============================================================

import SwiftUI
import HelloTimeKit

struct PlazaView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        let p = model.plaza
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SectionHead(eyebrow: "Capsule Plaza", title: "胶囊广场",
                            lede: "这里陈列着愿意被看见的胶囊。封存中的只露出标题与倒计时；时间到了，才会交出里面的话。") {
                    Button { model.go(.create) } label: { Label("我也放一枚", systemImage: "pencil.line") }
                        .buttonStyle(.glassProminent).tint(.frostDeep)
                }
                filterBar(p)
                if let pg = p.pagination, p.error == nil {
                    Text("共 \(Fmt.num(pg.total)) 枚胶囊" + (p.q.isEmpty ? "" : " · 关键词「\(p.q)」"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                content(p)
                if let pg = p.pagination, !p.items.isEmpty {
                    Pager(page: pg.page, total: pg.totalPages) { p.setPage($0) }
                }
            }
            .padding(.horizontal, 22).padding(.bottom, 24).padding(.top, 6)
            .opacity(p.loading && p.pagination != nil ? 0.6 : 1)
            .animation(.easeOut(duration: 0.2), value: p.loading)
        }
        .navigationTitle("胶囊广场")
        .task(id: query) {
            // 300ms 防抖
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            p.setQ(query.trimmingCharacters(in: .whitespaces))
        }
        .task {
            query = p.q
            await p.refreshAll()
        }
        .task {
            // 页面上有胶囊到点：整页刷新一次，卡片当场「启封」
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if p.hasDue() { await p.refreshAll() }
            }
        }
    }

    /// 工作区头部的一排：搜索框 + 筛选 + 排序
    private func filterBar(_ p: PlazaStore) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索标题或昵称…", text: $query)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                    .onKeyPress(.escape) { query = ""; return .handled }
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.tertiary).help("清空搜索")
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .frame(maxWidth: 300)
            .glassEffect(.regular.interactive(), in: .capsule)
            Spacer()
            Picker("筛选", selection: Binding(get: { p.filter }, set: { p.setFilter($0) })) {
                Text(label("全部", p.counts?.all)).tag(PlazaFilter.all)
                Text(label("封存中", p.counts?.unopened)).tag(PlazaFilter.unopened)
                Text(label("已开启", p.counts?.opened)).tag(PlazaFilter.opened)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            Picker("排序", selection: Binding(get: { p.sort }, set: { p.setSort($0) })) {
                Text("最新封存").tag(PlazaSort.new)
                Text("最多收藏").tag(PlazaSort.hot)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
        }
        .controlSize(.large)
    }

    private func label(_ t: String, _ n: Int?) -> String { n.map { "\(t) \($0)" } ?? t }

    @ViewBuilder private func content(_ p: PlazaStore) -> some View {
        if p.loading && p.pagination == nil {
            ProgressView().frame(maxWidth: .infinity).padding(60)
        } else if p.error != nil {
            EmptyState(title: "广场暂时打不开", text: "没能连上后端。请确认服务已启动，或稍后再试。") {
                Button { Task { await p.refreshAll() } } label: { Label("重试", systemImage: "arrow.clockwise") }.buttonStyle(.glass)
            }
        } else if p.items.isEmpty, p.pagination != nil {
            if p.q.isEmpty {
                EmptyState(title: "广场上还没有胶囊", text: "来当第一个写信给未来的人？") {
                    Button("写一枚胶囊") { model.go(.create) }.buttonStyle(.glassProminent).tint(.frostDeep)
                }
            } else {
                EmptyState(title: "没有找到「\(p.q)」", text: "换个关键词试试，标题和昵称都可以搜。") {
                    Button("清空搜索") { query = "" }.buttonStyle(.glass)
                }
            }
        } else {
            CardGrid(items: p.items, rank: p.rank(of:))
        }
    }
}
