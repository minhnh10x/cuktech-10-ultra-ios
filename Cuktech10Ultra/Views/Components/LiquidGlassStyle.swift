import SwiftUI

// MARK: - Adaptive Light / Dark + Liquid Glass / Material 3 Expressive Theme Tokens

struct LiquidTheme {
    let colorScheme: ColorScheme
    let uiStyle: AppUIStyle

    init(colorScheme: ColorScheme, uiStyle: AppUIStyle = .liquidGlass) {
        self.colorScheme = colorScheme
        self.uiStyle = uiStyle
    }

    var isDark: Bool { colorScheme == .dark }
    var isFlat: Bool { uiStyle == .materialFlat }

    var textPrimary: Color {
        isDark ? .white : Color(red: 0.08, green: 0.11, blue: 0.17)
    }

    var textSecondary: Color {
        isDark ? Color.white.opacity(0.68) : Color(red: 0.28, green: 0.34, blue: 0.44)
    }

    var textMuted: Color {
        isDark ? Color.white.opacity(0.46) : Color(red: 0.45, green: 0.51, blue: 0.60)
    }

    var accent: Color {
        if isFlat {
            return isDark ? Color(red: 0.20, green: 0.66, blue: 0.98) : Color(red: 0.00, green: 0.45, blue: 0.84)
        }
        return isDark ? Color(red: 0.10, green: 0.84, blue: 1.00) : Color(red: 0.00, green: 0.50, blue: 0.82)
    }

    var surfaceFill: Color {
        if isFlat {
            return isDark
                ? Color(red: 0.16, green: 0.18, blue: 0.22)
                : Color(red: 0.92, green: 0.935, blue: 0.965)
        }
        return isDark
            ? Color.white.opacity(0.08)
            : Color(red: 0.06, green: 0.14, blue: 0.28).opacity(0.06)
    }

    var surfaceSubtle: Color {
        if isFlat {
            return isDark
                ? Color(red: 0.14, green: 0.155, blue: 0.19)
                : Color(red: 0.955, green: 0.965, blue: 0.985)
        }
        return isDark
            ? Color.white.opacity(0.045)
            : Color(red: 0.06, green: 0.14, blue: 0.28).opacity(0.038)
    }

    var surfaceBorder: Color {
        if isFlat {
            return isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)
        }
        return isDark
            ? Color.white.opacity(0.16)
            : Color(red: 0.06, green: 0.14, blue: 0.28).opacity(0.13)
    }

    var divider: Color {
        if isFlat {
            return isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.07)
        }
        return isDark
            ? Color.white.opacity(0.10)
            : Color(red: 0.06, green: 0.14, blue: 0.28).opacity(0.10)
    }

    var flatCanvasColor: Color {
        isDark
            ? Color(red: 0.065, green: 0.075, blue: 0.095)
            : Color(red: 0.945, green: 0.955, blue: 0.975)
    }

    var flatCardColor: Color {
        isDark
            ? Color(red: 0.115, green: 0.128, blue: 0.158)
            : Color.white
    }

    var greenStatus: Color {
        isDark ? Color(red: 0.24, green: 0.86, blue: 0.48) : Color(red: 0.08, green: 0.56, blue: 0.28)
    }

    var orangeStatus: Color {
        isDark ? Color(red: 1.00, green: 0.66, blue: 0.22) : Color(red: 0.82, green: 0.42, blue: 0.02)
    }

    var redStatus: Color {
        isDark ? Color(red: 1.00, green: 0.36, blue: 0.36) : Color(red: 0.80, green: 0.16, blue: 0.20)
    }

    var heroPowerGradient: LinearGradient {
        if isFlat {
            return LinearGradient(
                colors: [textPrimary, textPrimary],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        if isDark {
            return LinearGradient(
                colors: [.white, Color.cyan.opacity(0.88)],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            return LinearGradient(
                colors: [Color(red: 0.06, green: 0.12, blue: 0.24), Color(red: 0.00, green: 0.48, blue: 0.80)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    var sheetBackdrop: LinearGradient {
        if isFlat {
            let bg = flatCanvasColor
            return LinearGradient(colors: [bg, bg], startPoint: .top, endPoint: .bottom)
        }
        if isDark {
            return LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.09, blue: 0.16),
                    Color(red: 0.02, green: 0.04, blue: 0.08),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            return LinearGradient(
                colors: [
                    Color(red: 0.94, green: 0.97, blue: 1.00),
                    Color(red: 0.89, green: 0.93, blue: 0.98),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    func portColor(_ port: ChargerPort) -> Color {
        port.accentColor(for: colorScheme)
    }
}

// MARK: - Ambient Canvas (Liquid Glass ambient mesh OR crisp flat Material 3 tonal canvas)

struct LiquidAmbientCanvas: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appUIStyle) private var uiStyle

    var body: some View {
        if uiStyle == .materialFlat {
            LiquidTheme(colorScheme: colorScheme, uiStyle: .materialFlat)
                .flatCanvasColor
                .ignoresSafeArea()
        } else {
            ZStack {
                if colorScheme == .dark {
                    LinearGradient(
                        colors: [
                            Color(red: 0.02, green: 0.04, blue: 0.09),
                            Color(red: 0.03, green: 0.08, blue: 0.16),
                            Color(red: 0.01, green: 0.02, blue: 0.05),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    RadialGradient(
                        colors: [
                            Color(red: 0.05, green: 0.78, blue: 1.0).opacity(0.32),
                            Color(red: 0.05, green: 0.55, blue: 0.95).opacity(0.08),
                            .clear,
                        ],
                        center: UnitPoint(x: 0.18, y: 0.14),
                        startRadius: 10,
                        endRadius: 340
                    )

                    RadialGradient(
                        colors: [
                            Color(red: 0.28, green: 0.42, blue: 1.0).opacity(0.24),
                            Color(red: 0.45, green: 0.22, blue: 0.92).opacity(0.07),
                            .clear,
                        ],
                        center: UnitPoint(x: 0.88, y: 0.46),
                        startRadius: 10,
                        endRadius: 320
                    )

                    RadialGradient(
                        colors: [
                            Color(red: 0.10, green: 0.86, blue: 0.74).opacity(0.18),
                            .clear,
                        ],
                        center: UnitPoint(x: 0.32, y: 0.88),
                        startRadius: 10,
                        endRadius: 300
                    )
                } else {
                    LinearGradient(
                        colors: [
                            Color(red: 0.95, green: 0.97, blue: 1.00),
                            Color(red: 0.90, green: 0.94, blue: 0.99),
                            Color(red: 0.95, green: 0.96, blue: 0.99),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    RadialGradient(
                        colors: [
                            Color(red: 0.20, green: 0.72, blue: 1.00).opacity(0.24),
                            Color(red: 0.32, green: 0.68, blue: 1.00).opacity(0.08),
                            .clear,
                        ],
                        center: UnitPoint(x: 0.16, y: 0.12),
                        startRadius: 10,
                        endRadius: 340
                    )

                    RadialGradient(
                        colors: [
                            Color(red: 0.48, green: 0.56, blue: 1.00).opacity(0.18),
                            Color(red: 0.62, green: 0.46, blue: 0.96).opacity(0.06),
                            .clear,
                        ],
                        center: UnitPoint(x: 0.88, y: 0.44),
                        startRadius: 10,
                        endRadius: 320
                    )

                    RadialGradient(
                        colors: [
                            Color(red: 0.18, green: 0.82, blue: 0.72).opacity(0.16),
                            .clear,
                        ],
                        center: UnitPoint(x: 0.30, y: 0.88),
                        startRadius: 10,
                        endRadius: 300
                    )
                }
            }
            .drawingGroup(opaque: true)
            .ignoresSafeArea()
        }
    }
}

// MARK: - Adaptive Container (GlassEffectContainer in Liquid Glass, zero-overhead passthrough in Flat M3)

struct AdaptiveGlassContainer<Content: View>: View {
    @Environment(\.appUIStyle) private var uiStyle

    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 14, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if uiStyle == .materialFlat {
            content()
        } else if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}

// MARK: - Surface Modifier (Liquid Glass OR Material 3 Expressive Flat Card)

struct LiquidGlassSurfaceModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appUIStyle) private var uiStyle

    let cornerRadius: CGFloat
    let tint: Color
    let tintOpacity: Double
    let isHighlighted: Bool
    let interactive: Bool

    func body(content: Content) -> some View {
        let isDark = colorScheme == .dark

        if uiStyle == .materialFlat {
            let theme = LiquidTheme(colorScheme: colorScheme, uiStyle: .materialFlat)
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            content
                .background {
                    ZStack {
                        shape.fill(theme.flatCardColor)
                        if isHighlighted {
                            shape.fill(tint.opacity(isDark ? 0.14 : 0.08))
                        }
                    }
                }
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(
                        isHighlighted
                            ? tint.opacity(isDark ? 0.45 : 0.36)
                            : (isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.045)),
                        lineWidth: isHighlighted ? 1.3 : 0.8
                    )
                }
        } else {
            let baseOpacity = isDark ? tintOpacity : tintOpacity * 0.72

            if #available(iOS 26.0, *) {
                let effectiveOpacity = isHighlighted ? max(baseOpacity * 1.85, isDark ? 0.16 : 0.11) : baseOpacity
                let glass: Glass = effectiveOpacity > 0.001
                    ? .regular.tint(tint.opacity(effectiveOpacity)).interactive(interactive)
                    : .regular.interactive(interactive)
                content
                    .glassEffect(glass, in: .rect(cornerRadius: cornerRadius))
            } else {
                let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                content
                    .background {
                        ZStack {
                            shape.fill(isDark ? .ultraThinMaterial : .regularMaterial)
                            shape.fill(
                                LinearGradient(
                                    colors: [
                                        tint.opacity(isHighlighted ? baseOpacity * 1.85 : baseOpacity),
                                        Color.white.opacity(isDark ? 0.03 : 0.25),
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        }
                    }
                    .clipShape(shape)
                    .overlay {
                        shape.strokeBorder(
                            LinearGradient(
                                colors: isDark
                                    ? [
                                        Color.white.opacity(isHighlighted ? 0.50 : 0.34),
                                        tint.opacity(isHighlighted ? 0.42 : 0.20),
                                        Color.white.opacity(0.14),
                                    ]
                                    : [
                                        Color.white.opacity(0.88),
                                        tint.opacity(isHighlighted ? 0.38 : 0.18),
                                        Color.black.opacity(0.08),
                                    ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.0
                        )
                    }
                    .shadow(
                        color: Color.black.opacity(isDark ? 0.32 : 0.08),
                        radius: isDark ? 14 : 10,
                        x: 0,
                        y: isDark ? 8 : 5
                    )
            }
        }
    }
}

struct LiquidGlassCapsuleModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appUIStyle) private var uiStyle

    let tint: Color
    let tintOpacity: Double
    let isHighlighted: Bool
    let interactive: Bool

    func body(content: Content) -> some View {
        let isDark = colorScheme == .dark

        if uiStyle == .materialFlat {
            let theme = LiquidTheme(colorScheme: colorScheme, uiStyle: .materialFlat)
            content
                .background {
                    ZStack {
                        Capsule().fill(theme.flatCardColor)
                        if isHighlighted {
                            Capsule().fill(tint.opacity(isDark ? 0.20 : 0.12))
                        } else {
                            Capsule().fill(theme.surfaceFill.opacity(0.75))
                        }
                    }
                }
                .clipShape(Capsule())
                .overlay {
                    Capsule().strokeBorder(
                        isHighlighted
                            ? tint.opacity(isDark ? 0.45 : 0.35)
                            : theme.surfaceBorder,
                        lineWidth: 0.9
                    )
                }
        } else {
            let baseOpacity = isDark ? tintOpacity : tintOpacity * 0.72

            if #available(iOS 26.0, *) {
                let effectiveOpacity = isHighlighted ? max(baseOpacity * 1.8, isDark ? 0.18 : 0.12) : baseOpacity
                let glass: Glass = effectiveOpacity > 0.001
                    ? .regular.tint(tint.opacity(effectiveOpacity)).interactive(interactive)
                    : .regular.interactive(interactive)
                content
                    .glassEffect(glass, in: .capsule)
            } else {
                content
                    .background {
                        ZStack {
                            Capsule().fill(isDark ? .ultraThinMaterial : .regularMaterial)
                            Capsule().fill(tint.opacity(isHighlighted ? baseOpacity * 1.8 : baseOpacity))
                        }
                    }
                    .clipShape(Capsule())
                    .overlay {
                        Capsule().strokeBorder(
                            LinearGradient(
                                colors: isDark
                                    ? [Color.white.opacity(0.45), tint.opacity(0.32), Color.white.opacity(0.14)]
                                    : [Color.white.opacity(0.88), tint.opacity(0.28), Color.black.opacity(0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.0
                        )
                    }
            }
        }
    }
}

// MARK: - Button Style Modifier (Liquid Glass OR Material 3 Expressive Filled / Tonal Pill)

struct AdaptiveGlassButtonModifier: ViewModifier {
    @Environment(\.appUIStyle) private var uiStyle

    let tint: Color
    let prominent: Bool

    func body(content: Content) -> some View {
        if uiStyle == .materialFlat {
            content
                .buttonStyle(MaterialFlatButtonStyle(tint: tint, prominent: prominent))
        } else if #available(iOS 26.0, *) {
            if prominent {
                content
                    .buttonStyle(.glassProminent)
                    .tint(tint)
                    .controlSize(.large)
            } else {
                content
                    .buttonStyle(.glass)
                    .tint(tint)
                    .controlSize(.large)
            }
        } else {
            content
                .buttonStyle(LegacyGlassButtonStyle(tint: tint, prominent: prominent))
        }
    }
}

struct MaterialFlatButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    var tint: Color = .cyan
    var prominent: Bool = false

    private var isNeutralTint: Bool {
        tint == .white || tint == .gray
    }

    func makeBody(configuration: Configuration) -> some View {
        let isDark = colorScheme == .dark
        let theme = LiquidTheme(colorScheme: colorScheme, uiStyle: .materialFlat)

        let bgColor: Color
        let fgColor: Color

        if prominent {
            bgColor = tint
            fgColor = .white
        } else if isNeutralTint {
            bgColor = theme.surfaceFill
            fgColor = theme.textPrimary
        } else {
            bgColor = tint.opacity(isDark ? 0.22 : 0.13)
            fgColor = tint
        }

        return configuration.label
            .foregroundColor(fgColor)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(bgColor, in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1.0) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

struct LegacyGlassButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    var tint: Color = .cyan
    var prominent: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let isDark = colorScheme == .dark
        let theme = LiquidTheme(colorScheme: colorScheme)

        return configuration.label
            .foregroundColor(prominent ? .white : theme.textPrimary)
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background {
                ZStack {
                    Capsule().fill(isDark ? .ultraThinMaterial : .regularMaterial)
                    Capsule().fill(tint.opacity(prominent ? (isDark ? 0.55 : 0.85) : (isDark ? 0.14 : 0.12)))
                }
            }
            .clipShape(Capsule())
            .overlay {
                Capsule().strokeBorder(
                    (isDark ? Color.white : Color.black).opacity(prominent ? (isDark ? 0.55 : 0.08) : (isDark ? 0.30 : 0.12)),
                    lineWidth: 1.0
                )
            }
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

extension View {
    func liquidGlass(
        cornerRadius: CGFloat = 24,
        tint: Color = .cyan,
        tintOpacity: Double = 0.08,
        highlighted: Bool = false,
        interactive: Bool = false
    ) -> some View {
        modifier(
            LiquidGlassSurfaceModifier(
                cornerRadius: cornerRadius,
                tint: tint,
                tintOpacity: tintOpacity,
                isHighlighted: highlighted,
                interactive: interactive
            )
        )
    }

    func liquidGlassCapsule(
        tint: Color = .cyan,
        tintOpacity: Double = 0.12,
        highlighted: Bool = false,
        interactive: Bool = false
    ) -> some View {
        modifier(
            LiquidGlassCapsuleModifier(
                tint: tint,
                tintOpacity: tintOpacity,
                isHighlighted: highlighted,
                interactive: interactive
            )
        )
    }

    func adaptiveGlassButton(tint: Color = .cyan, prominent: Bool = false) -> some View {
        modifier(AdaptiveGlassButtonModifier(tint: tint, prominent: prominent))
    }
}

// MARK: - Page & Section Headers

struct LiquidPageTitle: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appUIStyle) private var uiStyle
    let title: String

    var body: some View {
        let theme = LiquidTheme(colorScheme: colorScheme, uiStyle: uiStyle)
        Text(title)
            .font(.system(size: 30, weight: .bold))
            .foregroundColor(theme.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.72)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 2)
            .padding(.top, 2)
    }
}

struct LiquidSectionHeader: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appUIStyle) private var uiStyle
    let title: String
    let icon: String

    var body: some View {
        let theme = LiquidTheme(colorScheme: colorScheme, uiStyle: uiStyle)
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundColor(theme.accent)
            Text(title.uppercased())
                .font(.caption.weight(.bold))
                .tracking(1.0)
                .foregroundColor(theme.textSecondary)
            Spacer()
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
    }
}

// MARK: - Consistent Adaptive Port Color Palette

extension ChargerPort {
    var accentColor: Color {
        accentColor(for: .dark)
    }

    func accentColor(for scheme: ColorScheme) -> Color {
        if scheme == .dark {
            switch self {
            case .c1: return Color(red: 0.10, green: 0.84, blue: 1.00)
            case .c2: return Color(red: 0.22, green: 0.92, blue: 0.68)
            case .c3: return Color(red: 0.68, green: 0.56, blue: 1.00)
            case .a:  return Color(red: 1.00, green: 0.68, blue: 0.22)
            }
        } else {
            switch self {
            case .c1: return Color(red: 0.00, green: 0.52, blue: 0.84)
            case .c2: return Color(red: 0.04, green: 0.60, blue: 0.42)
            case .c3: return Color(red: 0.46, green: 0.28, blue: 0.86)
            case .a:  return Color(red: 0.86, green: 0.45, blue: 0.02)
            }
        }
    }
}
