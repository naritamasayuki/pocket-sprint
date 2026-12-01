import SwiftUI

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
                    .frame(height: 50)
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

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: AdSizeBanner)
        banner.adUnitID = adUnitID
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let rootVC = windowScene.windows.first?.rootViewController {
            banner.rootViewController = rootVC
        }
        banner.load(Request())
        return banner
    }

    func updateUIView(_ uiView: BannerView, context: Context) {}
}
#endif
