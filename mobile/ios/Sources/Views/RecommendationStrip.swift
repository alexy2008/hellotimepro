// 创建页「AI 推荐主题」：按皮肤显示灵感卡和换一批。

import SwiftUI

struct RecommendationStrip: View {
    @Environment(\.palette) private var palette
    let recos: [CapsuleRecommendation]
    let busy: Bool
    var disabled: Bool = false
    let onPick: (CapsuleRecommendation) -> Void
    let onRefresh: () -> Void

    private var paper: Bool { palette.skin == .paper }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            HStack {
                if paper { FieldLabel(text: "没想好写什么？") }
                else {
                    Label("从一个灵感开始", systemImage: "sparkles")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.signalPrimary)
                }
                Spacer()
                if paper {
                    Button(busy ? "换一批中…" : "换一批", action: onRefresh)
                        .buttonStyle(.ht(.ghost, .sm)).disabled(busy || disabled)
                } else {
                    Button(action: onRefresh) {
                        Label(busy ? "换一批中…" : "换一批", systemImage: "arrow.clockwise")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(palette.signalPrimary)
                            .padding(.vertical, Space.s2)
                    }
                    .buttonStyle(.plain).disabled(busy || disabled)
                }
            }
            cards
        }
    }

    private var cards: some View {
        let cols = [GridItem(.adaptive(minimum: 110, maximum: 220), spacing: Space.s2, alignment: .leading)]
        let accents = [palette.warningFg, palette.signalPrimary, palette.textLink, palette.successFg]
        return LazyVGrid(columns: cols, alignment: .leading, spacing: Space.s2) {
            ForEach(Array(recos.enumerated()), id: \.element.id) { (i, reco) in
                Button { onPick(reco) } label: {
                    if paper {
                        let shape = UnevenRoundedRectangle(bottomTrailingRadius: palette.radius.sm, topTrailingRadius: palette.radius.sm)
                        cardText(reco)
                            .background(palette.surface0, in: shape)
                            .overlay(shape.strokeBorder(palette.borderSubtle))
                            .overlay(alignment: .leading) {
                                Rectangle().fill(accents[i % accents.count]).frame(width: palette.radius.sm)
                            }
                    } else {
                        let shape = RoundedRectangle(cornerRadius: palette.radius.md)
                        cardText(reco)
                            .background(palette.surface3, in: shape)
                            .overlay(shape.strokeBorder(palette.borderSubtle))
                    }
                }
                .buttonStyle(.plain)
                .help(reco.hint)
                .disabled(busy || disabled)
            }
        }
    }

    private func cardText(_ reco: CapsuleRecommendation) -> some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            Text(reco.title).font(.subheadline.weight(.semibold)).foregroundStyle(palette.textPrimary)
                .lineLimit(2, reservesSpace: true)
            Text(reco.hint).font(.caption).foregroundStyle(palette.textMuted)
                .lineLimit(2, reservesSpace: true)
            if !paper {
                Label("\(reco.openInDays.formatted()) 天后开启", systemImage: "clock")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.signalPrimary)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Space.s2).padding(.horizontal, Space.s3)
        .contentShape(Rectangle())
    }
}
