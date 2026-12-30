import SwiftUI

@main
struct Cuktech10UltraApp: App {
    @StateObject private var viewModel = ChargerViewModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            MainTabView(viewModel: viewModel)
                .preferredColorScheme(.dark)
                .tint(Color(red: 0.08, green: 0.78, blue: 1.0))
                .onChange(of: scenePhase) { newPhase in
                    if newPhase == .active {
                        viewModel.applyScreenAwakePolicy()
                    }
                }
        }
    }
}
