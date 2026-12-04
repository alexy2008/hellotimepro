// 关于页（移动版）：产品简介 + iOS 端原生技术栈 + 后端技术栈（from health）。
// = desktop/swiftui AboutView（技术栈改 SwiftUI iOS / Swift；Container→ScrollView）。
import SwiftUI

private let IOS_STACK: [(name: String, version: String, icon: String)] = [
    ("SwiftUI", "iOS 17+", "/static/icons/swiftui.svg"),
    ("Swift", "6", "/static/icons/swift.svg"),
]

private let IOS_SUMMARY =
    "SwiftUI 管理四个底部入口与各自的导航栈，Observation 保存会话和外观偏好。时笺与琥珀读取项目 2.0 的语义令牌，URLSession 连接同一套 HTTP API。"

struct AboutView: View {
    @Environment(\.palette) private var palette
    @Environment(AppStore.self) private var store
    @State private var health: HealthData?
    @State private var err: String?
    @State private var retry = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s8) {
                VStack(alignment: .leading, spacing: Space.s3) {
                    (Text("关于 ").foregroundStyle(palette.textPrimary)
                        + Text("HelloTime Pro").foregroundStyle(palette.brandPrimary))
                        .font(.system(size: FontSize.xxxl, weight: .bold))
                    Text("一款时光胶囊应用——写下一段话，设定未来某刻才能开启，内容上锁后不可修改。支持广场浏览、AI 辅助创作、收藏与账户管理。同时是一个多技术栈对比学习项目：同一份产品需求由多套前后端框架各自实现，共享同一份 API 契约、数据库 schema 与设计 token。")
                        .font(.system(size: FontSize.base)).foregroundStyle(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                stackSection(title: "iOS 端技术栈", items: IOS_STACK.map { ($0.name, $0.version, $0.icon) }, summary: IOS_SUMMARY)

                if let err {
                    HTAlert(variant: .danger, text: "无法读取后端信息：\(err)")
                    Button("重试后端连接") { retry += 1 }.buttonStyle(.ht(.ghost))
                }
                if let health {
                    stackSection(title: "后端技术栈",
                                 items: health.stack.items.map { ($0.name, $0.version, $0.iconUrl ?? "") },
                                 summary: health.stack.summary)
                }

                VStack(alignment: .leading, spacing: Space.s2) {
                    metaItem("连接", health != nil ? "在线" : err != nil ? "离线" : "连接中…")
                    if let health {
                        metaItem("API 版本", health.version)
                        metaItem("数据库", health.stack.items.first(where: { $0.role == "database" })?.name ?? "—")
                    }
                    metaItem("许可协议", "MIT")
                }
                .padding(.top, Space.s4)
                .overlay(alignment: .top) { Divider().overlay(palette.borderSubtle) }
            }
            .padding(Space.s4)
        }
        .background(palette.surface0)
        .navigationTitle("关于").navigationBarTitleDisplayMode(.inline)
        .mobileAppearance()
        .task(id: retry) {
            err = nil
            health = nil
            do { health = try await store.api.health() } catch { err = (error as? LocalizedError)?.errorDescription ?? "连接失败" }
        }
    }

    private func stackSection(title: String, items: [(String, String, String)], summary: String) -> some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            Text(title).font(.system(size: FontSize.xl, weight: .semibold)).foregroundStyle(palette.textPrimary)
            VStack(alignment: .leading, spacing: Space.s4) {
                HStack(spacing: Space.s6) {
                    ForEach(items, id: \.0) { (name, version, icon) in
                        VStack(spacing: Space.s1) {
                            if let url = store.api.resolveAsset(icon), !icon.isEmpty {
                                RemoteSVGImage(url: url) { Color.clear }.frame(width: 40, height: 40)
                            } else {
                                RoundedRectangle(cornerRadius: palette.radius.md).fill(palette.surface2).frame(width: 40, height: 40)
                            }
                            Text("\(name)\(version.isEmpty ? "" : " \(version)")")
                                .font(.system(size: FontSize.xs, design: .monospaced)).foregroundStyle(palette.textMuted)
                        }
                    }
                }
                Text(summary).font(.system(size: FontSize.base)).foregroundStyle(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .cardStyle()
        }
    }

    private func metaItem(_ label: String, _ value: String) -> some View {
        HStack(spacing: Space.s1) {
            Text("\(label)：").font(.system(size: FontSize.sm)).foregroundStyle(palette.textMuted)
            Text(value).font(.system(size: FontSize.sm, design: .monospaced)).foregroundStyle(palette.textSecondary)
        }
    }
}
