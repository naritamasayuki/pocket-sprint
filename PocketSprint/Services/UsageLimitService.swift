import Foundation

/// 1日あたりの無料計測回数（3回まで）と日付リセットを管理するサービス
final class UsageLimitService {
    static let dailyFreeLimit = 3

    private enum Keys {
        static let lastUsageDate = "usage_last_date_ymd"
        static let dailyCount = "usage_daily_count"
        static let isProUnlocked = "usage_is_pro_unlocked"
    }

    private let defaults: UserDefaults
    private let calendar: Calendar

    init(defaults: UserDefaults = .standard, calendar: Calendar = .current) {
        self.defaults = defaults
        self.calendar = calendar
    }

    var isProUnlocked: Bool {
        get { defaults.bool(forKey: Keys.isProUnlocked) }
        set { defaults.set(newValue, forKey: Keys.isProUnlocked) }
    }

    /// 指定日における本日の計測完了回数を返す（日付が変わっていれば0を返す）
    func usedCountToday(now: Date = Date()) -> Int {
        let todayKey = dateString(for: now)
        let savedKey = defaults.string(forKey: Keys.lastUsageDate)
        if savedKey != todayKey {
            return 0
        }
        return max(0, defaults.integer(forKey: Keys.dailyCount))
    }

    /// 本日の残り無料回数を返す（Pro版の場合は Int.max）
    func remainingFreeRunsToday(now: Date = Date()) -> Int {
        if isProUnlocked {
            return Int.max
        }
        return max(0, Self.dailyFreeLimit - usedCountToday(now: now))
    }

    /// 計測を開始できるかどうかを判定する
    func canStartSprint(now: Date = Date()) -> Bool {
        if isProUnlocked {
            return true
        }
        return usedCountToday(now: now) < Self.dailyFreeLimit
    }

    /// 計測完了時に本日の利用回数を1増やす
    func recordCompletedSprint(now: Date = Date()) {
        let todayKey = dateString(for: now)
        let currentCount = usedCountToday(now: now)
        defaults.set(todayKey, forKey: Keys.lastUsageDate)
        defaults.set(currentCount + 1, forKey: Keys.dailyCount)
    }

    private func dateString(for date: Date) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 2000
        let month = components.month ?? 1
        let day = components.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }
}
