import SwiftUI

struct MainTabView: View {
    @ObservedObject var viewModel: ChargerViewModel
    @State private var selectedTab: Int = 0

    var body: some View {
        ZStack(alignment: .bottom) {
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

            if let toast = viewModel.statusToast {
                Text(toast)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(
                        Capsule()
                            .stroke(Color.cyan.opacity(0.45), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
                    .padding(.bottom, 64)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
    }
}
