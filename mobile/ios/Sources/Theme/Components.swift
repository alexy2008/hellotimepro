import SwiftUI

// MARK: - 卡片

private struct CardModifier: ViewModifier {
    @Environment(\.palette) private var palette
    var padding: CGFloat
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: palette.skin == .paper ? palette.radius.md : palette.radius.lg)
        content
            .padding(padding)
            .background(palette.surface1, in: shape)
            .overlay(shape.strokeBorder(palette.borderSubtle))
    }
}
extension View {
    func cardStyle(padding: CGFloat = Space.s6) -> some View { modifier(CardModifier(padding: padding)) }
}

// MARK: - 按钮

enum BtnVariant { case primary, ghost, success, accent, danger, heroPrimary, heroSuccess }
enum BtnSize { case sm, md, lg }

struct HTButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    var variant: BtnVariant = .primary
    var size: BtnSize = .md
    var fullWidth: Bool = false

    private var isHero: Bool { variant == .heroPrimary || variant == .heroSuccess }
    private var vPad: CGFloat { isHero ? 16 : (size == .sm ? 6 : size == .md ? 10 : 14) }
    private var hPad: CGFloat { isHero ? 40 : (size == .sm ? 12 : size == .md ? 18 : 24) }
    private var fontSize: CGFloat { isHero ? FontSize.lg : (size == .sm ? FontSize.sm : size == .md ? FontSize.base : FontSize.lg) }

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let shape: AnyShape = isHero && palette.skin == .amber
            ? AnyShape(Capsule())
            : AnyShape(RoundedRectangle(cornerRadius: palette.radius.md))
        return configuration.label
            .font(.system(size: fontSize, weight: isHero ? .bold : .semibold))
            .foregroundStyle(fg)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .padding(.vertical, vPad)
            .padding(.horizontal, hPad)
            .background(bgStyle(pressed), in: shape)
            .overlay { if variant == .ghost { shape.stroke(palette.borderDefault, lineWidth: 1) } }
            .shadow(color: glow, radius: glow == .clear ? 0 : 14)
            .opacity(pressed ? 0.9 : 1)
            .scaleEffect(isHero && pressed ? 0.98 : 1)
    }

    private var fg: Color {
        switch variant {
        case .primary, .heroPrimary: return palette.brandOn
        case .success: return palette.successOn
        case .heroSuccess: return palette.successOn
        case .ghost: return palette.textPrimary
        case .accent: return palette.textPrimary
        case .danger: return palette.dangerFg
        }
    }
    private func bgStyle(_ pressed: Bool) -> AnyShapeStyle {
        switch variant {
        case .primary, .heroPrimary: return AnyShapeStyle(palette.brandGradient)
        case .success: return AnyShapeStyle(palette.successSolid.opacity(pressed ? 0.85 : 1))
        case .heroSuccess: return AnyShapeStyle(palette.gradientSuccessFlow)
        case .ghost: return AnyShapeStyle(pressed ? palette.surface2 : Color.clear)
        case .accent: return AnyShapeStyle(pressed ? palette.surface2 : palette.surface2.opacity(0.6))
        case .danger: return AnyShapeStyle(pressed ? palette.dangerBg : Color.clear)
        }
    }
    private var glow: Color {
        switch variant {
        case .primary, .heroPrimary: return .clear
        case .success, .heroSuccess: return palette.successGlow
        default: return .clear
        }
    }
}

extension ButtonStyle where Self == HTButtonStyle {
    static func ht(_ variant: BtnVariant = .primary, _ size: BtnSize = .md, fullWidth: Bool = false) -> HTButtonStyle {
        HTButtonStyle(variant: variant, size: size, fullWidth: fullWidth)
    }
}

// MARK: - 输入框

struct FieldStyle: ViewModifier {
    @Environment(\.palette) private var palette
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: palette.skin == .paper ? palette.radius.sm : palette.radius.md)
        content
            .textFieldStyle(.plain)
            .font(.system(size: FontSize.base))
            .foregroundStyle(palette.textPrimary)
            .padding(.vertical, Space.s3)
            .padding(.horizontal, Space.s4)
            .background(palette.surface3, in: shape)
            .overlay(shape.strokeBorder(palette.borderDefault))
    }
}
extension View { func fieldStyle() -> some View { modifier(FieldStyle()) } }

struct SkinSegments<Value: Hashable>: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    @Binding var selection: Value
    let options: [(Value, String)]

    private var paper: Bool { palette.skin == .paper }

    var body: some View {
        HStack(spacing: Space.s1) {
            ForEach(options, id: \.0) { value, label in
                let selected = selection == value
                Button { selection = value } label: {
                    Text(label)
                        .font(.subheadline.weight(selected ? .semibold : .regular))
                        .foregroundStyle(selected ? (paper ? palette.signalPrimary : palette.brandOn) : palette.textSecondary)
                        .padding(.horizontal, Space.s1)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if paper {
                                RoundedRectangle(cornerRadius: palette.radius.sm)
                                    .fill(selected ? palette.brandSubtle : palette.surface1)
                                    .strokeBorder(selected ? palette.signalPrimary : palette.borderDefault)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .background {
            if !paper, let index = options.firstIndex(where: { $0.0 == selection }) {
                GeometryReader { proxy in
                    let spacing = Space.s1
                    let width = max(0, (proxy.size.width - spacing * CGFloat(options.count - 1)) / CGFloat(options.count))
                    Capsule()
                        .fill(palette.brandGradient)
                        .frame(width: width, height: proxy.size.height)
                        .shadow(color: palette.accentPrimary.opacity(0.24), radius: 6, y: 2)
                        .offset(x: CGFloat(index) * (width + spacing))
                }
            }
        }
        .padding(paper ? 0 : Space.s1)
        .background {
            if !paper {
                Capsule().fill(palette.surface3).strokeBorder(palette.borderSubtle)
            }
        }
        .animation(paper || reduceMotion ? nil : .easeInOut(duration: 0.24), value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

struct FieldLabel: View {
    @Environment(\.palette) private var palette
    let text: String
    var hint: String? = nil
    var body: some View {
        HStack(spacing: Space.s2) {
            Text(text).font(.system(size: FontSize.sm, weight: .medium)).foregroundStyle(palette.textSecondary)
            if let hint { Text(hint).font(.system(size: FontSize.sm)).foregroundStyle(palette.textMuted) }
        }
    }
}

// MARK: - Alert

enum AlertVariant { case info, success, danger }

struct HTAlert: View {
    @Environment(\.palette) private var palette
    var variant: AlertVariant = .info
    let text: String

    private var icon: String { switch variant { case .info: "info.circle.fill"; case .success: "checkmark.circle.fill"; case .danger: "exclamationmark.triangle.fill" } }
    private var fg: Color { switch variant { case .info: palette.textLink; case .success: palette.successFg; case .danger: palette.dangerFg } }
    private var bg: Color { switch variant { case .info: palette.infoBg; case .success: palette.successBg; case .danger: palette.dangerBg } }

    var body: some View {
        HStack(alignment: .top, spacing: Space.s3) {
            Image(systemName: icon).foregroundStyle(fg)
            Text(text).font(.system(size: FontSize.sm)).foregroundStyle(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(Space.s3)
        .background(bg.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: palette.radius.md, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: palette.radius.md, style: .continuous).stroke(fg.opacity(0.3), lineWidth: 1))
    }
}

// MARK: - 占位头像（远程 SVG 加载前 / 失败兜底）

struct AvatarBadge: View {
    @Environment(\.palette) private var palette
    let nickname: String
    var size: CGFloat = 36
    private var initial: String { String(nickname.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased() }
    var body: some View {
        Circle().fill(palette.brandPrimary.gradient)
            .frame(width: size, height: size)
            .overlay(Text(initial.isEmpty ? "?" : initial).font(.system(size: size * 0.45, weight: .bold)).foregroundStyle(.white))
    }
}
