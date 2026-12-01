import AppTrackingTransparency
import Foundation
import UIKit
import os

/// AdMob 広告設定および表示判定・ATT管理を行うモジュール
enum AdConfig {
    /// Google 公式テスト用バナー広告ユニットID
    static let testBannerUnitID = "ca-app-pub-3940256099942544/2934735716"

    /// 本番用バナー広告ユニットID
    static let productionBannerUnitID = "ca-app-pub-4261439423960578/9935870117"

    static var currentBannerUnitID: String {
        #if DEBUG
        return testBannerUnitID
        #else
        return productionBannerUnitID
        #endif
    }

    /// 有料版（無制限プラン）購入済みの場合は広告を表示しない
    static func shouldShowAds(isProUnlocked: Bool) -> Bool {
        !isProUnlocked
    }
}

/// App Tracking Transparency (ATT) のリクエストを管理するヘルパー
@MainActor
final class ATTManager: ObservableObject {
    private let logger = Logger(subsystem: "com.pocketsprint.app", category: "ATTManager")
    @Published private(set) var status: ATTrackingManager.AuthorizationStatus = ATTrackingManager.trackingAuthorizationStatus
    private var isRequesting = false

    func requestTrackingIfNeeded() async {
        let current = ATTrackingManager.trackingAuthorizationStatus
        status = current
        guard current == .notDetermined, !isRequesting else { return }

        isRequesting = true
        defer { isRequesting = false }

        // アプリが完全にフォアグラウンド(.active)かつUI表示が安定してからATTダイアログを提示する
        try? await Task.sleep(for: .milliseconds(800))
        guard UIApplication.shared.applicationState == .active else {
            logger.info("アプリが非アクティブのためATTリクエストを保留しました。")
            return
        }

        let result = await ATTrackingManager.requestTrackingAuthorization()
        status = result
        logger.info("ATTステータス更新: \(String(describing: result.rawValue), privacy: .public)")
    }
}
