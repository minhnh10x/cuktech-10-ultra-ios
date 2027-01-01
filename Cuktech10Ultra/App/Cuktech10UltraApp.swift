import SwiftUI

@main
struct Cuktech10UltraApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var viewModel = ChargerViewModel()

    var body: some Scene {
        WindowGroup {
            MainTabView(viewModel: viewModel)
                .preferredColorScheme(viewModel.appAppearance.colorScheme)
                .environment(\.appUIStyle, viewModel.appUIStyle)
                .tint(Color(red: 0.00, green: 0.60, blue: 0.88))
                .task {
                    viewModel.handleScenePhaseChange(.active)
                }
                .onChange(of: scenePhase) { newPhase in
                    viewModel.handleScenePhaseChange(newPhase)
                }
        }
    }
}
