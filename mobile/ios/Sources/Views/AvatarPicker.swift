// 头像选择：真实头像 SVG 网格，单选高亮（对齐 React AvatarPicker）。

import SwiftUI

struct AvatarPicker: View {
    @Environment(\.palette) private var palette
    let avatars: [Avatar]
    @Binding var selected: String?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Space.s3), count: 5)

    var body: some View {
        LazyVGrid(columns: columns, spacing: Space.s3) {
            ForEach(avatars) { a in
                Button { selected = a.id } label: {
                    AvatarView(avatarId: a.id, nickname: a.name, size: 48)
                         .overlay {
                            if selected == a.id {
                                if palette.skin == .paper { Rectangle().strokeBorder(palette.signalPrimary, lineWidth: 2).padding(-3) }
                                else { Circle().strokeBorder(palette.signalPrimary, lineWidth: 2).padding(-3) }
                            }
                        }
                        .padding(2)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(a.name)
                .accessibilityIdentifier("avatar-\(a.id)")
                .accessibilityAddTraits(selected == a.id ? .isSelected : [])
            }
        }
    }
}
