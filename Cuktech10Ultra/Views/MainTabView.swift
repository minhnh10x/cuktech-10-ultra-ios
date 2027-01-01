import SwiftUI

struct MainTabView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appUIStyle) private var uiStyle
    @ObservedObject var viewModel: ChargerViewModel
    @State private var selectedTab: Int = 0

    private var lang: AppLanguage { viewModel.appLanguage }

    var body: some View {
        let theme = LiquidTheme(colorScheme: colorScheme, uiStyle: uiStyle)

        // On iOS 26+ compiled with Xcode 26 SDK, standard SwiftUI TabView renders Apple's
        // native floating Liquid Glass tab bar with real optical refraction and fluid lens morphing.
        TabView(selection: $selectedTab) {
            DashboardView(viewModel: viewModel, selectedTab: $selectedTab)
                .tabItem {
                    Label(lang.text("Tổng quan", en: "Overview"), systemImage: "bolt.circle.fill")
                }
                .tag(0)

            ControlView(viewModel: viewModel)
                .tabItem {
                    Label(lang.text("Điều khiển", en: "Control"), systemImage: "slider.horizontal.3")
                }
                .tag(1)

            DeviceSetupView(viewModel: viewModel)
                .tabItem {
                    Label(lang.text("Thiết bị", en: "Device"), systemImage: "dot.radiowaves.left.and.right")
                }
                .tag(2)
        }
        .environment(\.appLanguage, viewModel.appLanguage)
        .overlay(alignment: .top) {
            if let toast = viewModel.statusToast {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(theme.accent)
                    Text(toast)
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(theme.textPrimary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .liquidGlassCapsule(tint: theme.accent, tintOpacity: 0.18, highlighted: true)
                .padding(.top, 10)
                .padding(.horizontal, 20)
                .transition(.move(edge: .top).combined(with: .opacity))
                .allowsHitTesting(false)
            }
        }
    }
}
