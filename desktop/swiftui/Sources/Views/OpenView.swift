// ============================================================
// 开启胶囊：8 位码输入（找到后 8 块玻璃融成一条再进详情）；登录后列出「我封存过的胶囊」。
// 对照 react-ts 的 OpenPage + hooks/useCodeOpen.ts + useMySealed。
// ============================================================

import SwiftUI
import HelloTimeKit

struct OpenView: View {
    @Environment(AppModel.self) private var model
    @State private var opener = CodeOpener()
    @State private var mySealed: [CapsuleListItem] = []

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                CapsuleArt(width: 66, frost: 0.85).padding(.top, 30)
                VStack(spacing: 6) {
                    Text("OPEN A CAPSULE").font(.system(size: 11, weight: .semibold)).tracking(2).foregroundStyle(.tertiary)
                    Text("开启胶囊").font(.system(size: 28, weight: .semibold))
                    Text("输入 8 位胶囊码。到了开启时间，就能读到里面的话；还没到，就陪它一起倒数。")
                        .foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 460)
                }
                CodeInput(code: $opener.code, large: true, state: opener.state, shake: opener.shake) { _ in
                    Task { await opener.go(model) }
                }
                .onChange(of: opener.code) { opener.edited() }
                Group {
                    if opener.state == .checking { Text("正在查找…").foregroundStyle(.secondary) }
                    else if opener.state == .ok { Text("找到了").foregroundStyle(Color.frost) }
                    else { Text(opener.error).foregroundStyle(Color.danger) }
                }
                .font(.callout).frame(minHeight: 20)
                Button("开启") { Task { await opener.go(model) } }.buttonStyle(.glassProminent).tint(.frostDeep).controlSize(.large)

                if model.session.isLoggedIn, !mySealed.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("我封存过的胶囊").font(.callout.weight(.semibold)).foregroundStyle(.secondary).padding(.bottom, 4)
                        ForEach(mySealed) { c in
                            Button { model.openCapsule(c.code) } label: {
                                HStack(spacing: 10) {
                                    MiniCapsule(opened: c.isOpened)
                                    Text(c.title).lineLimit(1)
                                    Spacer()
                                    Text(c.code).font(.system(.caption, design: .monospaced)).foregroundStyle(.tertiary)
                                    Badge(text: c.isOpened ? "已开启" : "封存中", kind: c.isOpened ? .opened : .sealed)
                                }
                                .padding(.vertical, 6).padding(.horizontal, 8)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: 620)
                    .glassPanel(16)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 30)
        }
        .navigationTitle("开启胶囊")
        .task(id: model.session.user?.id) {
            mySealed = model.session.isLoggedIn ? ((try? await model.api.myCapsules(page: 1, pageSize: 3))?.items ?? []) : []
        }
    }
}

/// 列表里的小胶囊图标：冷青描边 = 封存中；下半截暖色 = 已开启
struct MiniCapsule: View {
    let opened: Bool
    var body: some View {
        Capsule()
            .fill(opened ? AnyShapeStyle(LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: Color.glow.opacity(0.6), location: 0.45)],
                                                        startPoint: .top, endPoint: .bottom))
                         : AnyShapeStyle(Color.frost.opacity(0.3)))
            .overlay(Capsule().strokeBorder(opened ? Color.glow : Color.frost, lineWidth: 1.5))
            .frame(width: 14, height: 24)
    }
}
