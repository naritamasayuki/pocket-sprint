import SwiftUI
import os
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif

@main
struct PocketSprintApp: App {
    @StateObject private var viewModel = SprintViewModel()

    init() {
        #if canImport(GoogleMobileAds)
        MobileAds.shared.start { _ in
            Logger(subsystem: "com.pocketsprint.app", category: "AdMob").info("GoogleMobileAds SDK の初期化が完了しました。")
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: viewModel)
        }
    }
}
