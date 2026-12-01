import Foundation
import Combine

/// アプリ全体の設定を保持・永続化するクラス
final class SprintSettings: ObservableObject {
    private enum Keys {
        static let selectedCategory = "selectedCategory"
        static let targetDistanceMeters = "targetDistanceMeters"
        static let pocketCountdownSeconds = "pocketCountdownSeconds"
        static let includeOnYourMarks = "includeOnYourMarks"
        static let setHoldDurationSeconds = "setHoldDurationSeconds"
        static let speakGoalResult = "speakGoalResult"
        static let announceLongDistanceSplits = "announceLongDistanceSplits"
        static let useKilometersPerHour = "useKilometersPerHour"
        static let isDemoMode = "isDemoMode"
    }

    private let defaults: UserDefaults

    @Published var selectedCategory: SprintCategory {
        didSet { defaults.set(selectedCategory.rawValue, forKey: Keys.selectedCategory) }
    }

    @Published var targetDistanceMeters: Double {
        didSet { defaults.set(targetDistanceMeters, forKey: Keys.targetDistanceMeters) }
    }

    @Published var pocketCountdownSeconds: Int {
        didSet { defaults.set(pocketCountdownSeconds, forKey: Keys.pocketCountdownSeconds) }
    }

    @Published var includeOnYourMarks: Bool {
        didSet { defaults.set(includeOnYourMarks, forKey: Keys.includeOnYourMarks) }
    }

    /// 「用意」から「パーン」までの待機時間（秒）
    @Published var setHoldDurationSeconds: Double {
        didSet { defaults.set(setHoldDurationSeconds, forKey: Keys.setHoldDurationSeconds) }
    }

    @Published var speakGoalResult: Bool {
        didSet { defaults.set(speakGoalResult, forKey: Keys.speakGoalResult) }
    }

    @Published var announceLongDistanceSplits: Bool {
        didSet { defaults.set(announceLongDistanceSplits, forKey: Keys.announceLongDistanceSplits) }
    }

    @Published var useKilometersPerHour: Bool {
        didSet { defaults.set(useKilometersPerHour, forKey: Keys.useKilometersPerHour) }
    }

    /// 屋内テスト・シミュレータ用の仮想走行モード
    @Published var isDemoMode: Bool {
        didSet { defaults.set(isDemoMode, forKey: Keys.isDemoMode) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if let rawCat = defaults.string(forKey: Keys.selectedCategory),
           let category = SprintCategory(rawValue: rawCat) {
            self.selectedCategory = category
        } else {
            self.selectedCategory = .sprint
        }

        let savedDistance = defaults.double(forKey: Keys.targetDistanceMeters)
        self.targetDistanceMeters = savedDistance > 0 ? savedDistance : 50.0

        if defaults.object(forKey: Keys.pocketCountdownSeconds) != nil {
            self.pocketCountdownSeconds = defaults.integer(forKey: Keys.pocketCountdownSeconds)
        } else {
            self.pocketCountdownSeconds = 5
        }

        if defaults.object(forKey: Keys.includeOnYourMarks) != nil {
            self.includeOnYourMarks = defaults.bool(forKey: Keys.includeOnYourMarks)
        } else {
            self.includeOnYourMarks = true
        }

        let savedHold = defaults.double(forKey: Keys.setHoldDurationSeconds)
        self.setHoldDurationSeconds = savedHold > 0 ? savedHold : 1.8

        if defaults.object(forKey: Keys.speakGoalResult) != nil {
            self.speakGoalResult = defaults.bool(forKey: Keys.speakGoalResult)
        } else {
            self.speakGoalResult = true
        }

        if defaults.object(forKey: Keys.announceLongDistanceSplits) != nil {
            self.announceLongDistanceSplits = defaults.bool(forKey: Keys.announceLongDistanceSplits)
        } else {
            self.announceLongDistanceSplits = true
        }

        if defaults.object(forKey: Keys.useKilometersPerHour) != nil {
            self.useKilometersPerHour = defaults.bool(forKey: Keys.useKilometersPerHour)
        } else {
            self.useKilometersPerHour = true
        }

        self.isDemoMode = defaults.bool(forKey: Keys.isDemoMode)
    }

    /// 速度を表示単位に合わせてフォーマットする
    func formatSpeed(_ speedMps: Double) -> String {
        if useKilometersPerHour {
            return String(format: "%.1f km/h", speedMps * 3.6)
        } else {
            return String(format: "%.2f m/s", speedMps)
        }
    }
}
