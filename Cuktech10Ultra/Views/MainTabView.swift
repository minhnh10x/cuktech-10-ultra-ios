import SwiftUI

struct MainTabView: View {
    @ObservedObject var viewModel: ChargerViewModel
    @State private var selectedTab: Int = 0

    var body: some View {
        // On iOS 26+ compiled with Xcode 26 SDK, standard SwiftUI TabView renders Apple's
        // native floating Liquid Glass tab bar with real optical refraction and fluid lens morphing.
        TabView(selection: $selectedTab) {
            DashboardView(viewModel: viewModel, selectedTab: $selectedTab)
                .tabItem {
                    Label("Tổng quan", systemImage: "bolt.circle.fill")
                }
                .tag(0)

            ControlView(viewModel: viewModel)
                .tabItem {
                    Label("Điều khiển", systemImage: "slider.horizontal.3")
                }
                .tag(1)

            DeviceSetupView(viewModel: viewModel)
                .tabItem {
                    Label("Thiết bị", systemImage: "dot.radiowaves.left.and.right")
                }
                .tag(2)
        }
        .overlay(alignment: .top) {
            if let toast = viewModel.statusToast {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.cyan)
                    Text(toast)
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .liquidGlassCapsule(tint: .cyan, tintOpacity: 0.18, highlighted: true)
                .padding(.top, 56)
                .padding(.horizontal, 20)
                .transition(.move(edge: .top).combined(with: .opacity))
                .allowsHitTesting(false)
            }
        }
    }
}
