import Foundation
import StoreKit
import os

/// StoreKit 2 を用いた100円買い切り（無制限アンロック）課金管理サービス
@MainActor
final class StoreService: ObservableObject {
    static let unlimitedProductID = "com.pocketsprint.app.unlimited"

    private let logger = Logger(subsystem: "com.pocketsprint.app", category: "StoreService")
    private let usageLimitService: UsageLimitService
    private var transactionListener: Task<Void, Never>?

    @Published private(set) var unlimitedProduct: Product?
    @Published private(set) var isProUnlocked: Bool
    @Published private(set) var isPurchasing = false
    @Published var errorMessage: String?

    init(usageLimitService: UsageLimitService) {
        self.usageLimitService = usageLimitService
        self.isProUnlocked = usageLimitService.isProUnlocked
        self.transactionListener = listenForTransactions()

        Task {
            await loadProducts()
            await refreshEntitlements()
        }
    }

    deinit {
        transactionListener?.cancel()
    }

    /// 製品情報を App Store / StoreKit Configuration から読み込む
    func loadProducts() async {
        do {
            let products = try await Product.products(for: [Self.unlimitedProductID])
            self.unlimitedProduct = products.first
        } catch {
            logger.error("課金アイテム情報の取得に失敗しました: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// 現在の購入済み権利（Entitlement）を確認し同期する
    func refreshEntitlements() async {
        var unlocked = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Self.unlimitedProductID,
               transaction.revocationDate == nil {
                unlocked = true
            }
        }
        updateProStatus(unlocked)
    }

    /// 無制限プラン（100円買い切り）を購入する
    func purchaseUnlimited() async -> Bool {
        errorMessage = nil
        if unlimitedProduct == nil {
            await loadProducts()
        }
        guard let product = unlimitedProduct else {
            errorMessage = String(localized: "error_store_product_unavailable")
            return false
        }

        isPurchasing = true
        defer { isPurchasing = false }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    await transaction.finish()
                    updateProStatus(true)
                    return true
                case .unverified(_, let error):
                    logger.error("トランザクション検証に失敗: \(error.localizedDescription, privacy: .public)")
                    errorMessage = String(localized: "error_store_verification_failed")
                    return false
                }
            case .userCancelled:
                return false
            case .pending:
                errorMessage = String(localized: "error_store_purchase_pending")
                return false
            @unknown default:
                return false
            }
        } catch {
            logger.error("購入処理でエラーが発生しました: \(error.localizedDescription, privacy: .public)")
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// 購入を復元する
    func restorePurchases() async {
        errorMessage = nil
        isPurchasing = true
        defer { isPurchasing = false }

        do {
            try await AppStore.sync()
            await refreshEntitlements()
            if !isProUnlocked {
                errorMessage = String(localized: "error_store_no_previous_purchase")
            }
        } catch {
            logger.error("購入の復元に失敗しました: \(error.localizedDescription, privacy: .public)")
            errorMessage = error.localizedDescription
        }
    }

    private func updateProStatus(_ unlocked: Bool) {
        isProUnlocked = unlocked
        usageLimitService.isProUnlocked = unlocked
    }

    private func listenForTransactions() -> Task<Void, Never> {
        Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = result,
                   transaction.productID == Self.unlimitedProductID {
                    await transaction.finish()
                    let isActive = transaction.revocationDate == nil
                    await MainActor.run {
                        self.updateProStatus(isActive)
                    }
                }
            }
        }
    }
}
