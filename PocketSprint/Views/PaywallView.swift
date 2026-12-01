import StoreKit
import SwiftUI

struct PaywallView: View {
    @ObservedObject var storeService: StoreService
    @Environment(\.dismiss) private var dismiss

    private var priceDisplayText: String {
        storeService.unlimitedProduct?.displayPrice ?? String(localized: "paywall_fallback_price")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    headerSection
                    benefitsCard
                    purchaseSection
                }
                .padding()
            }
            .navigationTitle(String(localized: "paywall_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "button_close")) {
                        dismiss()
                    }
                }
            }
        }
    }

    private var headerSection: some View {
        VStack(spacing: 12) {
            Image(systemName: "crown.fill")
                .font(.system(size: 54))
                .foregroundStyle(
                    LinearGradient(colors: [.orange, .yellow], startPoint: .top, endPoint: .bottom)
                )

            Text(String(localized: "paywall_headline"))
                .font(.title2.weight(.bold))
                .multilineTextAlignment(.center)

            Text(String(localized: "paywall_subheadline"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 8)
    }

    private var benefitsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            benefitRow(
                icon: "infinity",
                title: String(localized: "paywall_benefit_unlimited_title"),
                detail: String(localized: "paywall_benefit_unlimited_detail")
            )
            Divider()
            benefitRow(
                icon: "nosign",
                title: String(localized: "paywall_benefit_no_ads_title"),
                detail: String(localized: "paywall_benefit_no_ads_detail")
            )
            Divider()
            benefitRow(
                icon: "chart.line.uptrend.xyaxis",
                title: String(localized: "paywall_benefit_analysis_title"),
                detail: String(localized: "paywall_benefit_analysis_detail")
            )
            Divider()
            benefitRow(
                icon: "checkmark.shield.fill",
                title: String(localized: "paywall_benefit_onetime_title"),
                detail: String(localized: "paywall_benefit_onetime_detail")
            )
        }
        .padding(18)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
    }

    private func benefitRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.orange)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var purchaseSection: some View {
        VStack(spacing: 12) {
            if let errorMessage = storeService.errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }

            Button {
                Task {
                    let purchased = await storeService.purchaseUnlimited()
                    if purchased {
                        dismiss()
                    }
                }
            } label: {
                HStack {
                    if storeService.isPurchasing {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Text(String(format: String(localized: "paywall_buy_button_format"), priceDisplayText))
                            .font(.headline)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .disabled(storeService.isPurchasing)

            Button {
                Task {
                    await storeService.restorePurchases()
                    if storeService.isProUnlocked {
                        dismiss()
                    }
                }
            } label: {
                Text(String(localized: "button_restore_purchases"))
                    .font(.subheadline)
            }
            .disabled(storeService.isPurchasing)
            .padding(.top, 4)
        }
    }
}
