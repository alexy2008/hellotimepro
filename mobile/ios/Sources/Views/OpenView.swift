import SwiftUI

struct OpenView: View {
    @Environment(\.palette) private var palette
    @Environment(AppStore.self) private var store
    @State private var path: [String] = []
    @State private var recent: [CapsuleListItem] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.s4) {
                    VStack(alignment: .leading, spacing: Space.s3) {
                        Text("用胶囊码开启").font(palette.display(FontSize.xxl))
                        Text("输入 8 位字母和数字，查阅你的胶囊。").font(.footnote).foregroundStyle(palette.textSecondary)
                        CapsuleCodeInput { path.append($0) }
                    }.cardStyle(padding: Space.s4)
                    if store.canAccessProtected, !recent.isEmpty {
                        Text("我封存过的胶囊").font(palette.display(FontSize.lg))
                        ForEach(recent) { CapsuleCard(capsule: $0, showCreator: false) { EmptyView() } }
                    }
                }.padding(Space.s4)
            }
            .foregroundStyle(palette.textPrimary).background(palette.surface0)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("开启胶囊").navigationBarTitleDisplayMode(.inline)
            .mobileAppearance()
            .navigationDestination(for: String.self) { CapsuleDetailView(code: $0) }
            .task(id: [store.session, store.changeRevision]) {
                let session = store.session
                if !store.canAccessProtected { recent = []; return }
                if let list = try? await store.api.myCapsules(page: 1, pageSize: 3),
                   !Task.isCancelled, session == store.session { recent = list.items }
            }
            .onChange(of: store.session) { recent = [] }
        }
        .onChange(of: store.tabReselectCount) {
            if store.selectedTab == .open { path.removeAll() }
        }
    }
}
