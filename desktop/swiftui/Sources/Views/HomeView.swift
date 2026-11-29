// ============================================================
// 首页：标语、写一枚、快速输码、此刻时钟、「广场上最受期待的一枚」、四格概览、广场上的新胶囊。
// 与 react-ts 的首页（skins/amber/HomePage.tsx 上半部分）一一对应；胶囊广场拆成了独立的菜单项。
// ============================================================

import SwiftUI
import HelloTimeKit

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var opener = CodeOpener()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 18) {
                    hero.frame(maxWidth: .infinity)
                    art.frame(width: 380)
                }
                stats
                SectionHead(eyebrow: "Fresh in the plaza", title: "广场上的新胶囊", lede: "最近封存、愿意被看见的几枚。") {
                    Button("去胶囊广场 →") { model.go(.plaza) }.buttonStyle(.glass)
                }
                .padding(.top, 6)
                if model.health.online == false {
                    EmptyState(title: "广场暂时打不开", text: "没能连上后端。请确认服务已启动，或稍后再试。") {
                        Button("重试") { Task { await model.health.check(); await model.plaza.refreshAll() } }.buttonStyle(.glass)
                    }
                } else {
                    CardGrid(items: model.plaza.latest)
                }
            }
            .padding(.horizontal, 22).padding(.bottom, 24).padding(.top, 6)
        }
        .navigationTitle("首页")
        .task { await model.plaza.refreshAll() }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("HELLOTIME PRO · 时间胶囊").font(.system(size: 11, weight: .semibold)).tracking(2).foregroundStyle(.tertiary)
            Text("把此刻，寄给\(Text("未来").foregroundStyle(LinearGradient(colors: [.frost, .glow], startPoint: .leading, endPoint: .trailing)))。")
                .font(.serif(40, weight: .semibold))
                .padding(.top, 8).padding(.bottom, 10)
            Text("写下一段话，选定一个未来的时刻，把它封进胶囊。\n在那之前，谁也读不到——包括你自己。")
                .foregroundStyle(.secondary).lineSpacing(4)
            HStack(spacing: 10) {
                Button { model.go(.create) } label: { Label("写一枚胶囊", systemImage: "pencil.line") }
                    .buttonStyle(.glassProminent).tint(.frostDeep)
                Button("逛逛胶囊广场 →") { model.go(.plaza) }.buttonStyle(.glass)
            }
            .controlSize(.large)
            .padding(.vertical, 18)

            VStack(alignment: .leading, spacing: 8) {
                Label("已有胶囊码？在这里开启", systemImage: "key").font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    CodeInput(code: $opener.code, large: false, state: opener.state, shake: opener.shake) { _ in
                        Task { await opener.go(model) }
                    }
                    Button("开启 →") { Task { await opener.go(model) } }.buttonStyle(.glass)
                }
                .onChange(of: opener.code) { opener.edited() }
                Text(opener.error).font(.caption).foregroundStyle(Color.danger).frame(minHeight: 14)
            }
            .padding(14)
            .background(.primary.opacity(0.04), in: .rect(cornerRadius: 14))

            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                HStack(spacing: 6) {
                    Circle().fill(Color.online).frame(width: 6, height: 6)
                    Text("此刻 · \(Fmt.date(ctx.date).replacingOccurrences(of: ".", with: "-")) \(Fmt.time(ctx.date, seconds: true))").monospacedDigit()
                }
                .font(.caption).foregroundStyle(.tertiary)
            }
            .padding(.top, 12)
        }
        .padding(26)
        .glassPanel(20)
    }

    private var art: some View {
        ZStack(alignment: .bottom) {
            Color.clear
            CapsuleArt(width: 120, frost: 0.85)
                .phaseAnimator([false, true]) { v, up in
                    v.rotationEffect(.degrees(up ? -10 : -14)).offset(y: up ? -60 : -46)
                } animation: { _ in .easeInOut(duration: 3) }
                .frame(maxHeight: .infinity)
            if let f = model.plaza.featured, model.health.online != false {
                Button { model.openCapsule(f.code) } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("广场上最受期待的一枚").font(.caption2).foregroundStyle(.tertiary)
                            Text(f.title).font(.callout.weight(.semibold)).lineLimit(1)
                            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                                Text("\(Fmt.cdShort(f.openAt, now: ctx.date)) 后开启").font(.caption).monospacedDigit().foregroundStyle(Color.frost)
                            }
                        }
                        Spacer()
                        Label("\(f.favoriteCount) 人在等它", systemImage: "heart.fill").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .glassPanel(14, interactive: true)
                }
                .buttonStyle(.plain)
                .padding(16)
            }
        }
        .frame(minHeight: 400)
        .glassPanel(20)
    }

    @ViewBuilder private var stats: some View {
        if let s = model.plaza.overview, model.health.online != false {
            HStack(spacing: 10) {
                stat(s.counts.all, "枚胶囊", "在广场上", nil)
                stat(s.counts.unopened, "枚正在", "等待开启", .frost)
                stat(s.counts.opened, "枚已经", "被人读到", .glow)
                if let far = s.farthestOpenAt {
                    stat(Calendar.current.component(.year, from: far), "年，最远的", "一枚才会打开", nil, plain: true)
                }
            }
        }
    }

    private func stat(_ n: Int, _ a: String, _ b: String, _ color: Color?, plain: Bool = false) -> some View {
        HStack(spacing: 12) {
            Text(plain ? String(n) : Fmt.num(n)).font(.system(size: 28, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(color ?? .primary)
                .contentTransition(.numericText())
            Text("\(a)\n\(b)").font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .glassPanel(14)
    }
}
