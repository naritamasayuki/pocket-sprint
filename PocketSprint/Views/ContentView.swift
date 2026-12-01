import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: SprintViewModel
    @StateObject private var attManager = ATTManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            MeasureView(viewModel: viewModel)
                .tabItem {
                    Label(String(localized: "tab_measure"), systemImage: "stopwatch.fill")
                }

            HistoryView(viewModel: viewModel)
                .tabItem {
                    Label(String(localized: "tab_history"), systemImage: "chart.xyaxis.line")
                }

            SettingsView(viewModel: viewModel, settings: viewModel.settings)
                .tabItem {
                    Label(String(localized: "tab_settings"), systemImage: "gearshape.fill")
                }
        }
        .tint(.orange)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                requestATTIfNeeded()
            }
        }
        .onAppear {
            if scenePhase == .active {
                requestATTIfNeeded()
            }
        }
    }

    private func requestATTIfNeeded() {
        guard AdConfig.shouldShowAds(isProUnlocked: viewModel.isProUnlocked) else { return }
        Task {
            await attManager.requestTrackingIfNeeded()
        }
    }
}
