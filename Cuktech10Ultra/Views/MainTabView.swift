import SwiftUI

struct MainTabView: View {
    @ObservedObject var viewModel: ChargerViewModel
    @State private var selectedTab: Int = 0

    private let tabItems = [
        LiquidGlassTabItem(id: 0, title: "Tổng quan", icon: "bolt.circle.fill"),
        LiquidGlassTabItem(id: 1, title: "Điều khiển", icon: "slider.horizontal.3"),
        LiquidGlassTabItem(id: 2, title: "Thiết bị", icon: "dot.radiowaves.left.and.right"),
    ]

    var body: some View {
        ZStack(alignment: .bottom) {
            LiquidAmbientCanvas(intensity: min(1.0, viewModel.state.totalPowerW / 120.0))

            Group {
                switch selectedTab {
                case 0:
                    DashboardView(viewModel: viewModel, selectedTab: $selectedTab)
                case 1:
                    ControlView(viewModel: viewModel)
                default:
                    DeviceSetupView(viewModel: viewModel)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 10) {
                if let toast = viewModel.statusToast {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.cyan)
                        Text(toast)
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .liquidGlassCapsule(tint: .cyan, tintOpacity: 0.16, highlighted: true)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
                }

                LiquidGlassFloatingTabBar(selectedTab: $selectedTab, items: tabItems)
            }
        }
    }
}
