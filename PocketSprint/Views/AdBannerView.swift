import SwiftUI
import os

#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif

/// 無料版のみ表示されるバナー広告ビュー（有料版購入済みで自動的に非表示）
struct AdBannerView: View {
    let isProUnlocked: Bool
    var onTapRemoveAds: (() -> Void)? = nil

    var body: some View {
        if AdConfig.shouldShowAds(isProUnlocked: isProUnlocked) {
            VStack(spacing: 4) {
                #if canImport(GoogleMobileAds)
                AdMobBannerRepresentable(adUnitID: AdConfig.currentBannerUnitID)
                    .frame(width: AdSizeBanner.size.width, height: AdSizeBanner.size.height)
                    .frame(maxWidth: .infinity)
                #else
                // GoogleMobileAds SDK 未導入時のテストバナー表示
                HStack(spacing: 10) {
                    Text("AD")
                        .font(.caption2.weight(.black))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.25), in: RoundedRectangle(cornerRadius: 4))

                    VStack(alignment: .leading, spacing: 1) {
                        Text(String(localized: "ad_banner_placeholder_title"))
                            .font(.caption.weight(.semibold))
                        Text(String(localized: "ad_banner_placeholder_subtitle"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if let onTapRemoveAds {
                        Button(String(localized: "button_remove_ads")) {
                            onTapRemoveAds()
                        }
                        .font(.caption2.weight(.bold))
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 50)
                .frame(maxWidth: .infinity)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                #endif
            }
            .padding(.horizontal)
            .padding(.vertical, 4)
        }
    }
}

#if canImport(GoogleMobileAds)
private struct AdMobBannerRepresentable: UIViewRepresentable {
    let adUnitID: String

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: AdSizeBanner)
        banner.frame = CGRect(origin: .zero, size: AdSizeBanner.size)
        banner.adUnitID = adUnitID
        banner.delegate = context.coordinator

        if let rootVC = activeRootViewController() {
            banner.rootViewController = rootVC
            context.coordinator.loadInitialIfNeeded(banner)
        }
        return banner
    }

    func updateUIView(_ uiView: BannerView, context: Context) {
        if uiView.rootViewController == nil, let rootVC = activeRootViewController() {
            uiView.rootViewController = rootVC
            context.coordinator.loadInitialIfNeeded(uiView)
        }
    }

    private func activeRootViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        guard let windowScene = activeScene else { return nil }
        return windowScene.windows.first(where: { $0.isKeyWindow })?.rootViewController
            ?? windowScene.windows.first?.rootViewController
    }

    @MainActor
    final class Coordinator: NSObject, BannerViewDelegate {
        private let logger = Logger(subsystem: "com.pocketsprint.app", category: "AdMobBanner")
        private var hasLoadedOnce = false
        private var retryAttempt = 0
        private let maxRetries = 3

        func loadInitialIfNeeded(_ bannerView: BannerView) {
            guard !hasLoadedOnce else { return }
            hasLoadedOnce = true
            bannerView.load(Request())
        }

        func bannerViewDidReceiveAd(_ bannerView: BannerView) {
            retryAttempt = 0
            logger.info("AdMob バナー広告を受信しました。")
        }

        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            logger.error("AdMob バナー広告の取得に失敗しました: \(error.localizedDescription, privacy: .public)")
            guard retryAttempt < maxRetries else { return }
            retryAttempt += 1
            let delaySeconds = Int(pow(2.0, Double(retryAttempt)))
            Task { @MainActor [weak bannerView] in
                try? await Task.sleep(for: .seconds(delaySeconds))
                guard let bannerView, bannerView.window != nil else { return }
                bannerView.load(Request())
            }
        }
    }
}
#endif
