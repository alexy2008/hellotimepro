// ============================================================
// 关于：与 react-ts 关于页一致——标语、此刻运行的技术栈（前端是本实现，后端来自 /health）、
// 它能做什么、四条原则、源码与许可。「两套皮肤」一条改为「昼夜两色」（原生端不做两套皮肤）。
// ============================================================

import SwiftUI
import HelloTimeKit

private let roleLabel = ["language": "语言", "framework": "框架", "database": "数据库", "orm": "ORM", "runtime": "运行时",
                         "styling": "样式", "build": "构建", "state": "状态管理", "ui": "界面", "network": "网络"]

/// 本实现（前端）的技术栈
private let frontendStack: [StackItem] = [
    StackItem(role: "language", name: "Swift", version: "6"),
    StackItem(role: "ui", name: "SwiftUI", version: "macOS 26"),
    StackItem(role: "state", name: "Observation", version: "@Observable"),
    StackItem(role: "network", name: "URLSession", version: "async/await"),
]

/// 本实现的技术栈说明：篇幅与各后端 /health 的 stack.summary 相当（照 react-ts 关于页 FRONTEND_SUMMARY 的写法）
private let frontendSummary =
    "基于 Swift 6 + SwiftUI 核心骨架，面向 macOS 26，界面全部用声明式 SwiftUI 搭建，材质采用系统的 Liquid Glass，霜面效果由 Metal 着色器经 layerEffect 实时绘制，倒计时、封存与开启等动效用 TimelineView、keyframe 与 TextRenderer 编排。" +
    "工程拆成 HelloTimeKit 逻辑框架与应用两层：模型、API 客户端、广场与「我的」等状态全部放在不依赖 SwiftUI 的框架里，用 Observation 的 @Observable 驱动视图，只有读到的属性变化才触发重绘，逻辑层可脱离界面单独测试。" +
    "网络层是一个 actor 包装的 URLSession 客户端，统一解包响应信封，访问令牌过期时由共享任务单飞刷新并重放请求；登录凭据存系统钥匙串，开发构建退回应用数据目录。" +
    "原生能力方面接入了菜单与快捷键、菜单栏常驻图标、到期本地通知与原生保存框导出，后端零改动，经 :9080 反代可随时切换任一后端。"

private let techNote: [String: String] = [
    "Swift": "Apple 设计的现代安全语言", "SwiftUI": "声明式 UI；Liquid Glass 材质与动画都由它驱动",
    "Observation": "@Observable 宏，视图只订阅自己读到的属性", "URLSession": "系统自带的 HTTP 客户端，async/await 调用",
    "Python": "优雅、动态的通用语言，类型注解让大项目也安心", "FastAPI": "基于 Starlette + Pydantic 的现代异步框架",
    "PostgreSQL": "功能丰富的开源关系型数据库", "SQLAlchemy": "Python 生态里最严谨的关系映射库",
    "Java": "运行在 JVM 上的强类型语言，一次编写处处运行", "Spring Boot": "Java 生态最主流的企业级框架，约定优于配置",
    "Go": "简洁与并发是其核心的编译型语言", "Gin": "Go 生态最流行的高性能 HTTP 框架",
    "Bun": "把运行时、打包器、测试器合而为一的 JS 运行时", "Elysia": "为 Bun 量身打造的类型安全框架",
    "Node.js": "基于 V8 的服务端 JavaScript 运行时", "NestJS": "Angular 风格的 Node.js 企业级框架",
    "C#": ".NET 生态的核心，多范式静态语言", "ASP.NET Core": "微软跨平台高性能 Web 框架",
    "Vapor": "Swift 原生 Web 框架，类型安全且性能出色", "Rust": "没有 GC 的系统级语言，所有权模型保证内存安全",
    "Axum": "基于 Tokio + Tower 的异步 Web 框架", "C++": "零开销抽象的系统级语言", "Drogon": "C++ 异步 HTTP 框架，性能极限选手",
    "Kotlin": "JetBrains 打造的现代 JVM 语言", "Ktor": "JetBrains 出品的 Kotlin 异步框架",
]

private let symbols: [String: String] = [
    "Swift": "swift", "SwiftUI": "square.stack.3d.up", "Observation": "eye", "URLSession": "network",
    "language": "chevron.left.forwardslash.chevron.right", "framework": "shippingbox", "database": "cylinder.split.1x2",
    "orm": "arrow.triangle.branch", "runtime": "cpu",
]

private let features: [(String, String, String)] = [
    ("person.crop.circle", "账号与头像", "邮箱注册即登录；十个内置头像，昵称全站唯一。"),
    ("pencil.line", "写一枚胶囊", "标题、正文、开启时间；没有头绪时，AI 给灵感，也能代笔。"),
    ("hourglass", "倒计时与自动开启", "没到时间只显示倒计时；归零的那一刻，胶囊自己打开。"),
    ("globe", "胶囊广场", "公开的胶囊陈列在这里，可搜索、筛选，按最新或最热排序。"),
    ("heart", "收藏与「我的」", "收藏任何一枚胶囊，等它开启；在「我的」里管理写过的每一枚。"),
    ("circle.lefthalf.filled", "昼夜两色", "明暗两套配色，默认跟随系统，也可以手动切换。"),
]

private let tenets: [(String, String)] = [
    ("规范即唯一事实源", "业务契约放在 spec/ 下：OpenAPI、数据库 schema、设计令牌。代码只是规范的投影，有歧义先改规范。"),
    ("栈内地道", "Signals、组合式、Hooks、Runes、Compose……每个实现都用自己技术栈的惯用写法，而不是把同一份代码翻译十遍。"),
    ("外部一致", "无论内部怎么写，对外的路由、JSON 形状、错误码与界面必须一致——肉眼可比，才谈得上对比。"),
    ("黑盒验证", "契约用例与 UI 冒烟都从外部跑，不信任任何实现的自述；每个后端都要在 PostgreSQL 与 SQLite 上各过一遍。"),
]

struct AboutView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 24) {
                    CapsuleArt(width: 66, frost: 0, glow: 0.6)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("ABOUT").font(.system(size: 11, weight: .semibold)).tracking(2).foregroundStyle(.tertiary)
                        HStack {
                            Text("HelloTime Pro").font(.system(size: 28, weight: .semibold))
                            Text("v2.0").font(.system(.caption, design: .monospaced)).padding(.horizontal, 8).padding(.vertical, 2)
                                .overlay(Capsule().strokeBorder(.secondary.opacity(0.5)))
                        }
                        Text("有些话，要等一等再说。").font(.serif(18))
                        Text("一款时间胶囊应用：写下一段话，设定一个未来的时刻，封存之后谁也打不开，直到那一刻到来。你可以把它发布到广场，也可以只把胶囊码交给一个人。")
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(24).frame(maxWidth: .infinity, alignment: .leading)
                .glassPanel(20)

                VStack(alignment: .leading, spacing: 3) {
                    Text("此刻运行的技术栈").font(.subheadline.weight(.semibold))
                    Text("侧栏底部和这里展示的内容，都来自后端的健康检查接口——换一个后端，它们会跟着变。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(.top, 4)
                HStack(spacing: 6) {
                    Circle().fill(model.health.online == false ? Color.danger : Color.online).frame(width: 7, height: 7)
                    Text("\(model.health.online == false ? "后端离线" : "后端在线") · \(Text("GET /api/v1/health").font(.system(.caption, design: .monospaced)))")
                }
                .font(.caption).foregroundStyle(.secondary)
                HStack(alignment: .top, spacing: 14) {
                    stackCard(kind: "前端", en: "Frontend", path: "desktop/swiftui", items: frontendStack,
                              lead: frontendSummary)
                    if let h = model.health.health, model.health.online != false {
                        stackCard(kind: "后端 · \(model.health.backendName ?? "后端")", en: "Backend", path: h.stack.kind, items: h.stack.items, lead: h.stack.summary)
                    } else {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("BACKEND").font(.system(size: 11, weight: .semibold)).tracking(2).foregroundStyle(.tertiary)
                            Text("后端离线").font(.headline)
                            Text("没能连上 \(model.api.baseURL.absoluteString)，确认服务已启动后会自动恢复。").font(.caption).foregroundStyle(.secondary)
                            Button("重试") { Task { await model.health.check() } }.buttonStyle(.glass)
                        }
                        .padding(18).frame(maxWidth: .infinity, alignment: .leading).glassPanel(16)
                    }
                }

                SectionHead(eyebrow: "Features", title: "它能做什么").padding(.top, 6)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(features, id: \.1) { ic, t, d in
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: ic).font(.title3).foregroundStyle(Color.frost)
                            Text(t).font(.headline)
                            Text(d).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(16).frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
                        .glassPanel(14)
                    }
                }

                SectionHead(eyebrow: "Principles", title: "四条原则", lede: "这个仓库为什么长成现在的样子。").padding(.top, 6)
                HStack(alignment: .top, spacing: 16) {
                    ForEach(tenets, id: \.0) { t, d in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(t).font(.headline)
                            Text(d).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }
                .padding(18).glassPanel(16)

                Text("源码：实现位于仓库的 desktop/swiftui 与 backends/ 目录。MIT License，本项目用于教学与研究，不面向生产环境。")
                    .font(.caption).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 22).padding(.vertical, 8)
        }
        .navigationTitle("关于")
        .task { await model.health.check() }
    }

    private func stackCard(kind: String, en: String, path: String, items: [StackItem], lead: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(en.uppercased()).font(.system(size: 11, weight: .semibold)).tracking(2).foregroundStyle(.tertiary)
            HStack(alignment: .firstTextBaseline) {
                Text(kind).font(.headline)
                Text(path).font(.system(.caption, design: .monospaced)).foregroundStyle(.tertiary)
            }
            .padding(.top, 2)
            Text(lead).font(.system(size: 14)).lineSpacing(5).foregroundStyle(.primary.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true).padding(.vertical, 10)
            ForEach(items, id: \.self) { it in
                Divider()
                HStack(spacing: 10) {
                    TechIcon(item: it, base: model.api.baseURL)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(it.name).fontWeight(.semibold)
                            if let v = it.version { Text(v).font(.system(.caption2, design: .monospaced)).foregroundStyle(.tertiary) }
                        }
                        if let n = techNote[it.name] { Text(n).font(.caption).foregroundStyle(.tertiary) }
                    }
                    Spacer()
                    Text(roleLabel[it.role] ?? it.role).font(.caption).foregroundStyle(.tertiary)
                }
                .padding(.vertical, 7)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .glassPanel(16)
    }
}

/// 技术栈图标：后端给了 iconUrl 就用（SVG，NSImage 直接渲染），否则用 SF Symbols
struct TechIcon: View {
    let item: StackItem
    let base: URL
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFit().padding(4)
            } else {
                Image(systemName: symbols[item.name] ?? symbols[item.role] ?? "cube").foregroundStyle(Color.frost)
            }
        }
        .frame(width: 28, height: 28)
        .background(.primary.opacity(0.06), in: .rect(cornerRadius: 7))
        .task(id: item.iconUrl) {
            guard let path = item.iconUrl, let url = URL(string: path, relativeTo: base),
                  let (data, _) = try? await URLSession.shared.data(from: url) else { return }
            image = NSImage(data: data)
        }
    }
}
