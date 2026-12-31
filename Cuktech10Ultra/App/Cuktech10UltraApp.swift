import SwiftUI

@main
struct Cuktech10UltraApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var viewModel = ChargerViewModel()

    var body: some Scene {
        WindowGroup {
            MainTabView(viewModel: viewModel)
                .preferredColorScheme(.dark)
                .tint(Color(red: 0.08, green: 0.78, blue: 1.0))
                .task {
                    viewModel.handleScenePhaseChange(.active)
                }
                .onChange(of: scenePhase) { newPhase in
                    viewModel.handleScenePhaseChange(newPhase)
                }
        }
    }
}
