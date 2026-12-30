import SwiftUI

// MARK: - Ambient Refraction Canvas (gives Liquid Glass real luminous depth to refract)

struct LiquidAmbientCanvas: View {
    var intensity: Double = 0.45
    @State private var drift = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.02, green: 0.04, blue: 0.09),
                    Color(red: 0.03, green: 0.07, blue: 0.14),
                    Color(red: 0.01, green: 0.02, blue: 0.05),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Top-left electric cyan orb
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.05, green: 0.78, blue: 1.0).opacity(0.28 + intensity * 0.20),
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

            // Mid-right cobalt/indigo refraction orb
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.28, green: 0.42, blue: 1.0).opacity(0.24 + intensity * 0.14),
                            Color(red: 0.45, green: 0.22, blue: 0.92).opacity(0.09),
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

            // Bottom mint/teal bounce orb
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.10, green: 0.86, blue: 0.74).opacity(0.18 + intensity * 0.14),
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

// MARK: - Core Liquid Glass Surface Modifier

struct LiquidGlassSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    let tint: Color
    let tintOpacity: Double
    let isHighlighted: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)

                    // Internal liquid refraction gradient
                    shape.fill(
                        LinearGradient(
                            colors: [
                                tint.opacity(isHighlighted ? tintOpacity * 1.9 : tintOpacity),
                                Color.white.opacity(0.03),
                                tint.opacity(isHighlighted ? tintOpacity * 0.7 : 0.015),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                    // Top curved optical specular sheen
                    shape.fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isHighlighted ? 0.20 : 0.12),
                                Color.white.opacity(0.02),
                                .clear,
                            ],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                }
            }
            .clipShape(shape)
            .overlay {
                // Directional Liquid Glass specular rim reflection
                shape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(isHighlighted ? 0.52 : 0.36), location: 0.0),
                            .init(color: tint.opacity(isHighlighted ? 0.45 : 0.22), location: 0.28),
                            .init(color: Color.white.opacity(0.06), location: 0.62),
                            .init(color: Color.white.opacity(isHighlighted ? 0.28 : 0.16), location: 1.0),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.0
                )
            }
            .shadow(color: Color.black.opacity(0.36), radius: 18, x: 0, y: 10)
            .shadow(color: isHighlighted ? tint.opacity(0.20) : .clear, radius: 16, x: 0, y: 4)
    }
}

struct LiquidGlassCapsuleModifier: ViewModifier {
    let tint: Color
    let tintOpacity: Double
    let isHighlighted: Bool

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    Capsule().fill(.ultraThinMaterial)
                    Capsule().fill(
                        LinearGradient(
                            colors: [
                                tint.opacity(isHighlighted ? tintOpacity * 1.8 : tintOpacity),
                                Color.white.opacity(0.04),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    Capsule().fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.18), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
            }
            .clipShape(Capsule())
            .overlay {
                Capsule().strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(isHighlighted ? 0.55 : 0.38),
                            tint.opacity(isHighlighted ? 0.42 : 0.18),
                            Color.white.opacity(0.15),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.0
                )
            }
            .shadow(color: Color.black.opacity(0.32), radius: 12, x: 0, y: 6)
    }
}

extension View {
    func liquidGlass(
        cornerRadius: CGFloat = 24,
        tint: Color = .cyan,
        tintOpacity: Double = 0.08,
        highlighted: Bool = false
    ) -> some View {
        modifier(
            LiquidGlassSurfaceModifier(
                cornerRadius: cornerRadius,
                tint: tint,
                tintOpacity: tintOpacity,
                isHighlighted: highlighted
            )
        )
    }

    func liquidGlassCapsule(
        tint: Color = .cyan,
        tintOpacity: Double = 0.12,
        highlighted: Bool = false
    ) -> some View {
        modifier(
            LiquidGlassCapsuleModifier(
                tint: tint,
                tintOpacity: tintOpacity,
                isHighlighted: highlighted
            )
        )
    }
}

// MARK: - Tactile Liquid Glass Button Style

struct LiquidGlassButtonStyle: ButtonStyle {
    var tint: Color = .cyan
    var prominent: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(prominent ? .white : .white.opacity(0.92))
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background {
                ZStack {
                    Capsule().fill(.ultraThinMaterial)
                    if prominent {
                        Capsule().fill(
                            LinearGradient(
                                colors: [
                                    tint.opacity(0.62),
                                    tint.opacity(0.34),
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    } else {
                        Capsule().fill(tint.opacity(0.14))
                    }
                    Capsule().fill(
                        LinearGradient(
                            colors: [Color.white.opacity(prominent ? 0.34 : 0.18), .clear],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                }
            }
            .clipShape(Capsule())
            .overlay {
                Capsule().strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(prominent ? 0.65 : 0.38),
                            tint.opacity(prominent ? 0.55 : 0.25),
                            Color.white.opacity(0.16),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.0
                )
            }
            .shadow(color: prominent ? tint.opacity(0.32) : Color.black.opacity(0.25), radius: 12, x: 0, y: 6)
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

// MARK: - Section Header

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
                .foregroundColor(.white.opacity(0.65))
            Spacer()
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
    }
}

// MARK: - Liquid Glass Floating Tab Bar

struct LiquidGlassTabItem: Identifiable {
    let id: Int
    let title: String
    let icon: String
}

struct LiquidGlassFloatingTabBar: View {
    @Binding var selectedTab: Int
    let items: [LiquidGlassTabItem]
    @Namespace private var glassLensNamespace

    var body: some View {
        HStack(spacing: 6) {
            ForEach(items) { item in
                let isSelected = selectedTab == item.id
                Button {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.76)) {
                        selectedTab = item.id
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.icon)
                            .font(.system(size: 18, weight: isSelected ? .semibold : .regular))
                            .scaleEffect(isSelected ? 1.06 : 1.0)
                        Text(item.title)
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                    }
                    .foregroundColor(isSelected ? .white : .white.opacity(0.58))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Color.cyan.opacity(0.36),
                                            Color.blue.opacity(0.22),
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(
                                            LinearGradient(
                                                colors: [Color.white.opacity(0.55), Color.cyan.opacity(0.35), Color.white.opacity(0.12)],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            ),
                                            lineWidth: 1.0
                                        )
                                )
                                .shadow(color: Color.cyan.opacity(0.28), radius: 10, x: 0, y: 2)
                                .matchedGeometryEffect(id: "liquidTabLens", in: glassLensNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .liquidGlassCapsule(tint: .cyan, tintOpacity: 0.10, highlighted: false)
        .padding(.horizontal, 22)
        .padding(.bottom, 6)
    }
}
