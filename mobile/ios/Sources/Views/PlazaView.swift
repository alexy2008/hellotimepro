import SwiftUI

struct PlazaView: View {
    @Environment(\.palette) private var palette
    @Environment(AppStore.self) private var store
    @Environment(\.scenePhase) private var phase
    @FocusState private var searchFocused: Bool
    @State private var path = NavigationPath()
    @State private var items: [CapsuleListItem] = []
    @State private var stats: PlazaStats?
    @State private var featured: CapsuleListItem?
    @State private var summaryQuery: String?
    @State private var featuredSession: Int?
    @State private var sort = "new"
    @State private var filter = "all"
    @State private var query = ""
    @State private var page = 1
    @State private var pages = 1
    @State private var total = 0
    @State private var loading = true
    @State private var failed = false
    @State private var retry = 0

    private enum Route: Hashable { case about }

    private struct Request: Equatable {
        let sort: String, filter: String, query: String
        let page: Int, session: Int, changed: Int, retry: Int
        let active: Bool
    }

    private var request: Request {
        Request(sort: sort, filter: filter, query: query.trimmed, page: page, session: store.session,
                changed: store.changeRevision, retry: retry, active: phase == .active && store.selectedTab == .plaza && path.isEmpty)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.s4) {
                    hero
                    overview(stats)
                    if let featured {
                        Text("最受期待的一枚").font(palette.display(FontSize.lg))
                        CapsuleCard(capsule: featured)
                    }
                    filters
                    results
                }.padding(Space.s4)
            }
            .background(palette.surface0).foregroundStyle(palette.textPrimary).scrollDismissesKeyboard(.interactively)
            .navigationTitle("胶囊广场").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink(value: Route.about) {
                        Image(systemName: "info.circle")
                            .frame(width: 34, height: 38)
                            .background {
                                if palette.skin == .paper {
                                    menuShape.fill(palette.surface1).strokeBorder(palette.borderDefault)
                                }
                            }
                    }
                    .accessibilityLabel("关于")
                }
                .skinToolbarBackground(palette.skin)
            }
            .mobileAppearance()
            .navigationDestination(for: Route.self) { _ in AboutView() }
            .navigationDestination(for: String.self) { CapsuleDetailView(code: $0) }
            .task(id: request) { await reload(request) }
            .task(id: stats?.nextOpenAt) {
                guard let iso = stats?.nextOpenAt, let time = DateUtil.parse(iso), time > .now else { return }
                try? await Task.sleep(for: .seconds(time.timeIntervalSinceNow + 0.5))
                if !Task.isCancelled { retry += 1 }
            }
        }
        .onChange(of: store.tabReselectCount) {
            if store.selectedTab == .plaza { path = NavigationPath() }
        }
    }

    private var hero: some View {
        let paper = palette.skin == .paper
        return VStack(alignment: .leading, spacing: Space.s3) {
            if paper {
                HStack(spacing: Space.s2) {
                    heroHeading(paper: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    CapsuleArtwork(palette: palette, code: nil, separation: 0, letter: 0, seal: 1)
                        .frame(width: 102)
                        .rotationEffect(.degrees(-8))
                }
            } else {
                heroHeading(paper: false)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.s2)
                    .background {
                        Canvas { context, size in
                            for point in [CGPoint(x: 0.09, y: 0.28), CGPoint(x: 0.17, y: 0.73),
                                          CGPoint(x: 0.85, y: 0.66), CGPoint(x: 0.93, y: 0.18)] {
                                let x = size.width * point.x
                                let y = size.height * point.y
                                let star = Path { path in
                                    path.move(to: .init(x: x - 4, y: y))
                                    path.addLine(to: .init(x: x + 4, y: y))
                                    path.move(to: .init(x: x, y: y - 4))
                                    path.addLine(to: .init(x: x, y: y + 4))
                                }
                                context.stroke(star, with: .color(palette.accentPrimary.opacity(0.65)), lineWidth: 1)
                            }
                        }.accessibilityHidden(true).allowsHitTesting(false)
                    }
            }
            Button("写一枚胶囊") { store.selectTab(.create) }.buttonStyle(.ht(.primary, .md, fullWidth: true))
                .accessibilityIdentifier("home-create")
            Text("手里有胶囊码？").font(.subheadline.weight(.semibold))
            CapsuleCodeInput { path.append($0) }
        }
        .cardStyle(padding: Space.s4)
    }

    private func heroHeading(paper: Bool) -> some View {
        VStack(alignment: paper ? .leading : .center, spacing: Space.s2) {
            (Text("把此刻，寄给") + Text("未来").foregroundColor(palette.signalPrimary))
                .font(palette.display(FontSize.xxl))
            Text(paper ? "写一封信，交给未来的某一天。" : "选一个未来的时刻，把此刻封进胶囊。")
                .font(.footnote).foregroundStyle(palette.textSecondary)
        }
        .multilineTextAlignment(paper ? .leading : .center)
        .frame(maxWidth: .infinity, alignment: paper ? .leading : .center)
    }

    private var menuShape: RoundedRectangle { RoundedRectangle(cornerRadius: palette.radius.sm) }

    private func overview(_ stats: PlazaStats?) -> some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            Text("广场概览").font(palette.display(FontSize.lg))
            HStack {
                metric("全部", stats?.counts["all"])
                metric("封存中", stats?.counts["unopened"])
                metric("已开启", stats?.counts["opened"])
            }
            Text("最远开启 \(stats?.farthestOpenAt.map(DateUtil.fmtDate) ?? "—")")
            Text("最近开启 \(stats?.nextOpenAt.map(DateUtil.fmtDate) ?? "—")")
        }.font(.footnote).cardStyle(padding: Space.s4)
    }

    private func metric(_ label: String, _ value: Int?) -> some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            Text(value?.formatted() ?? "—").font(.title3.monospacedDigit()).foregroundStyle(palette.signalPrimary)
            Text(label).foregroundStyle(palette.textMuted)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var filters: some View {
        let paper = palette.skin == .paper
        return VStack(spacing: Space.s2) {
            SkinSegments(title: "排序", selection: $sort, options: [("new", "最新"), ("hot", "热门")])
                .onChange(of: sort) { page = 1 }
            SkinSegments(title: "状态", selection: $filter, options: [
                ("all", "全部"), ("unopened", "封存中"), ("opened", "已开启")
            ].map { key, label in
                (key, stats?.counts[key].map { "\(label) \($0)" } ?? label)
            })
            .onChange(of: filter) { page = 1 }
            search
        }
        .padding(paper ? 0 : Space.s3)
        .background {
            if !paper {
                RoundedRectangle(cornerRadius: palette.radius.lg)
                    .fill(palette.surface1)
                    .strokeBorder(palette.borderSubtle)
            }
        }
    }

    private var search: some View {
        let paper = palette.skin == .paper
        let shape = RoundedRectangle(cornerRadius: paper ? palette.radius.sm : palette.radius.full)
        return HStack(spacing: Space.s2) {
            if !paper {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(palette.textMuted)
                    .accessibilityHidden(true)
            }
            TextField("搜索标题或昵称…", text: Binding(get: { query }, set: {
                query = $0.limitedScalars(50); page = 1
            }))
            .textFieldStyle(.plain).autocorrectionDisabled().submitLabel(.search)
            .focused($searchFocused)
            .onSubmit { searchFocused = false }
            .accessibilityIdentifier("plaza-search")
            if !paper && !query.isEmpty {
                Button {
                    query = ""; page = 1
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(palette.textMuted)
                        .frame(minWidth: 32, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清空搜索")
            }
        }
        .font(.system(size: FontSize.base))
        .foregroundStyle(palette.textPrimary)
        .frame(minHeight: 44)
        .padding(.horizontal, Space.s4)
        .background(palette.surface3, in: shape)
        .overlay(shape.strokeBorder(!paper && searchFocused ? palette.accentPrimary : palette.borderDefault))
    }

    @ViewBuilder private var results: some View {
        if failed {
            HTAlert(variant: .danger, text: "广场加载失败，请稍后再试").accessibilityIdentifier("list-error")
            Button("重试") { retry += 1 }.buttonStyle(.ht(.ghost)).accessibilityIdentifier("list-retry")
        } else if loading {
            ProgressView().frame(maxWidth: .infinity, minHeight: 120)
        } else if items.isEmpty {
            Text("没有找到符合条件的胶囊").foregroundStyle(palette.textMuted).accessibilityIdentifier("list-empty")
            Button("写一枚胶囊") { store.selectTab(.create) }.buttonStyle(.ht(.ghost, .sm))
        } else {
            LazyVStack(spacing: Space.s3) { ForEach(items) { CapsuleCard(capsule: $0) } }
            PaginationBar(page: page, totalPages: pages, total: total) { page = $0 }
        }
    }

    private func reload(_ selected: Request) async {
        guard selected.active else { return }
        loading = true; failed = false
        items = []
        if summaryQuery != selected.query { stats = nil }
        if featuredSession != selected.session { featured = nil }
        do {
            if !selected.query.isEmpty { try await Task.sleep(for: .milliseconds(300)) }
            async let listing = store.api.plaza(sort: selected.sort, filter: selected.filter, q: selected.query, page: selected.page)
            async let counts = store.api.plazaStats(query: selected.query)
            async let hot = try? store.api.plaza(sort: "hot", filter: "unopened", q: "", page: 1, pageSize: 1)
            let (result, summary, special) = try await (listing, counts, hot)
            guard !Task.isCancelled, selected == request else { return }
            let last = max(result.pagination.totalPages, 1)
            if selected.page > last { page = last; return }
            items = result.items; stats = summary; featured = special?.items.first
            summaryQuery = selected.query; featuredSession = selected.session
            pages = last; total = result.pagination.total; loading = false
        } catch {
            if !Task.isCancelled, selected == request { failed = true; loading = false }
        }
    }
}
