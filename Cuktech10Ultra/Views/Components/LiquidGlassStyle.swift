import SwiftUI

// MARK: - Ambient Refraction Canvas (provides deep chromatic light behind native iOS 26 Liquid Glass)

struct LiquidAmbientCanvas: View {
    var intensity: Double = 0.45
    @State private var drift = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.02, green: 0.04, blue: 0.09),
                    Color(red: 0.03, green: 0.08, blue: 0.16),
                    Color(red: 0.01, green: 0.02, blue: 0.05),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.05, green: 0.78, blue: 1.0).opacity(0.30 + intensity * 0.22),
                            Color(red: 0.05, green: 0.55, blue: 0.95).opacity(0.08),
                            .clear,
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: 240
                    )
                )
                .frame(width: 440, height: 440)
                .offset(x: drift ? -90 : -130, y: drift ? -240 : -290)
                .blur(radius: 26)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.28, green: 0.42, blue: 1.0).opacity(0.26 + intensity * 0.14),
                            Color(red: 0.45, green: 0.22, blue: 0.92).opacity(0.10),
                            .clear,
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: 240
                    )
                )
                .frame(width: 420, height: 420)
                .offset(x: drift ? 150 : 110, y: drift ? -20 : 40)
                .blur(radius: 34)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.10, green: 0.86, blue: 0.74).opacity(0.20 + intensity * 0.14),
                            .clear,
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: 220
                    )
                )
                .frame(width: 380, height: 380)
                .offset(x: drift ? -60 : -10, y: drift ? 310 : 260)
                .blur(radius: 36)
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 9.0).repeatForever(autoreverses: true)) {
                drift = true
            }
        }
    }
}

// MARK: - Native iOS 26+ GlassEffectContainer wrapper (with iOS 16-18 fallback)

struct AdaptiveGlassContainer<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 14, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}

// MARK: - Native iOS 26+ Liquid Glass Surface Modifier (with iOS 16-18 fallback)

struct LiquidGlassSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    let tint: Color
    let tintOpacity: Double
    let isHighlighted: Bool
    let interactive: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            let effectiveOpacity = isHighlighted ? max(tintOpacity * 1.9, 0.16) : tintOpacity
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
                        shape.fill(.ultraThinMaterial)
                        shape.fill(
                            LinearGradient(
                                colors: [
                                    tint.opacity(isHighlighted ? tintOpacity * 1.9 : tintOpacity),
                                    Color.white.opacity(0.03),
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
                            colors: [
                                Color.white.opacity(isHighlighted ? 0.50 : 0.34),
                                tint.opacity(isHighlighted ? 0.42 : 0.20),
                                Color.white.opacity(0.14),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.0
                    )
                }
                .shadow(color: Color.black.opacity(0.32), radius: 14, x: 0, y: 8)
        }
    }
}

struct LiquidGlassCapsuleModifier: ViewModifier {
    let tint: Color
    let tintOpacity: Double
    let isHighlighted: Bool
    let interactive: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            let effectiveOpacity = isHighlighted ? max(tintOpacity * 1.8, 0.18) : tintOpacity
            let glass: Glass = effectiveOpacity > 0.001
                ? .regular.tint(tint.opacity(effectiveOpacity)).interactive(interactive)
                : .regular.interactive(interactive)
            content
                .glassEffect(glass, in: .capsule)
        } else {
            content
                .background {
                    ZStack {
                        Capsule().fill(.ultraThinMaterial)
                        Capsule().fill(tint.opacity(isHighlighted ? tintOpacity * 1.8 : tintOpacity))
                    }
                }
                .clipShape(Capsule())
                .overlay {
                    Capsule().strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.45), tint.opacity(0.32), Color.white.opacity(0.14)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.0
                    )
                }
        }
    }
}

// MARK: - Native iOS 26+ .buttonStyle(.glass) / .buttonStyle(.glassProminent) Modifier

struct AdaptiveGlassButtonModifier: ViewModifier {
    let tint: Color
    let prominent: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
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

struct LegacyGlassButtonStyle: ButtonStyle {
    var tint: Color = .cyan
    var prominent: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background {
                ZStack {
                    Capsule().fill(.ultraThinMaterial)
                    Capsule().fill(tint.opacity(prominent ? 0.50 : 0.14))
                }
            }
            .clipShape(Capsule())
            .overlay {
                Capsule().strokeBorder(Color.white.opacity(prominent ? 0.55 : 0.30), lineWidth: 1.0)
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
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 30, weight: .bold))
            .foregroundColor(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.72)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 2)
            .padding(.top, 2)
    }
}

struct LiquidSectionHeader: View {
    let title: String
    let icon: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundColor(.cyan.opacity(0.9))
            Text(title.uppercased())
                .font(.caption.weight(.bold))
                .tracking(1.0)
                .foregroundColor(.white.opacity(0.68))
            Spacer()
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
    }
}
