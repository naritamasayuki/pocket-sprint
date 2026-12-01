import Foundation

/// 計測された時系列サンプルから、ゴールタイム補間・初速・最高速度・速度の伸び・スプリットを算出する分析エンジン
enum SprintAnalyzer {
    /// サンプル列から目標距離到達時の正確な通過タイムを線形補間して返す
    static func interpolateTime(atDistance targetDistance: Double, in samples: [SprintSample]) -> TimeInterval? {
        guard !samples.isEmpty, targetDistance >= 0 else { return nil }
        if targetDistance == 0 { return 0 }

        for i in 0..<samples.count {
            let current = samples[i]
            if current.distanceMeters >= targetDistance {
                if i == 0 {
                    // 最初のサンプルで既に到達している場合は原点から線形補間
                    guard current.distanceMeters > 0 else { return current.elapsedTime }
                    let ratio = targetDistance / current.distanceMeters
                    return current.elapsedTime * ratio
                }
                let previous = samples[i - 1]
                let deltaDistance = current.distanceMeters - previous.distanceMeters
                guard deltaDistance > 0 else { return current.elapsedTime }
                let ratio = (targetDistance - previous.distanceMeters) / deltaDistance
                return previous.elapsedTime + (current.elapsedTime - previous.elapsedTime) * ratio
            }
        }
        return nil
    }

    /// 計測サンプル列から詳細分析結果を生成する
    static func analyze(
        samples: [SprintSample],
        targetDistanceMeters: Double,
        reactionTime: TimeInterval?
    ) -> SprintAnalysis {
        let sorted = samples.sorted { $0.elapsedTime < $1.elapsedTime }
        let totalTime = interpolateTime(atDistance: targetDistanceMeters, in: sorted)
            ?? sorted.last?.elapsedTime
            ?? 0.0

        let safeTotalTime = max(totalTime, 0.01)
        let averageSpeedMps = targetDistanceMeters / safeTotalTime

        // 最高速度の抽出
        let maxSample = sorted.max { $0.speedMps < $1.speedMps }
        let maxSpeedMps = max(maxSample?.speedMps ?? averageSpeedMps, averageSpeedMps)
        let maxSpeedDistanceMeters = maxSample?.distanceMeters ?? (targetDistanceMeters * 0.6)
        let maxSpeedTime = maxSample?.elapsedTime ?? (safeTotalTime * 0.6)

        // 10mごとの区間スプリットを生成
        let splits = buildSplits(samples: sorted, targetDistanceMeters: targetDistanceMeters, totalTime: safeTotalTime)

        // 初速: 0〜10m区間の平均速度（目標距離が10m未満なら全体平均）
        let initialSpeedMps = splits.first?.averageSpeedMps ?? averageSpeedMps

        // 速度の伸び: 初速から最高速度までの上昇量
        let accelerationGainMps = max(0.0, maxSpeedMps - initialSpeedMps)

        // 終盤維持率: 最終区間の平均速度 / 最高速度
        let finalSegmentSpeed = splits.last?.averageSpeedMps ?? averageSpeedMps
        let speedMaintenanceRatio = maxSpeedMps > 0 ? min(1.0, finalSegmentSpeed / maxSpeedMps) : 1.0

        // 走行タイプ判定
        let runnerProfile = classifyRunnerProfile(
            initialSpeedMps: initialSpeedMps,
            maxSpeedMps: maxSpeedMps,
            maxSpeedDistanceRatio: targetDistanceMeters > 0 ? maxSpeedDistanceMeters / targetDistanceMeters : 0.5,
            maintenanceRatio: speedMaintenanceRatio
        )

        return SprintAnalysis(
            totalTime: totalTime,
            reactionTime: reactionTime,
            initialSpeedMps: initialSpeedMps,
            maxSpeedMps: maxSpeedMps,
            maxSpeedDistanceMeters: maxSpeedDistanceMeters,
            maxSpeedTime: maxSpeedTime,
            averageSpeedMps: averageSpeedMps,
            accelerationGainMps: accelerationGainMps,
            speedMaintenanceRatio: speedMaintenanceRatio,
            splits: splits,
            runnerProfile: runnerProfile
        )
    }

    private static func buildSplits(
        samples: [SprintSample],
        targetDistanceMeters: Double,
        totalTime: TimeInterval
    ) -> [SplitSegment] {
        guard targetDistanceMeters > 0 else { return [] }
        let step: Double
        if targetDistanceMeters >= 2000 {
            step = 1000.0
        } else if targetDistanceMeters >= 800 {
            step = 500.0
        } else if targetDistanceMeters >= 400 {
            step = 100.0
        } else {
            step = 10.0
        }
        var milestones: [Double] = []
        var d = step
        while d < targetDistanceMeters - 0.5 {
            milestones.append(d)
            d += step
        }
        milestones.append(targetDistanceMeters)

        var splits: [SplitSegment] = []
        var prevDistance: Double = 0.0
        var prevTime: TimeInterval = 0.0

        for milestone in milestones {
            let splitTime: TimeInterval
            if milestone == targetDistanceMeters {
                splitTime = totalTime
            } else {
                splitTime = interpolateTime(atDistance: milestone, in: samples)
                    ?? (totalTime * (milestone / targetDistanceMeters))
            }

            let segmentDistance = milestone - prevDistance
            let segmentTime = max(0.01, splitTime - prevTime)
            let avgSpeed = segmentDistance / segmentTime

            splits.append(SplitSegment(
                fromMeters: prevDistance,
                toMeters: milestone,
                splitTime: splitTime,
                segmentTime: segmentTime,
                averageSpeedMps: avgSpeed
            ))

            prevDistance = milestone
            prevTime = splitTime
        }

        return splits
    }

    private static func classifyRunnerProfile(
        initialSpeedMps: Double,
        maxSpeedMps: Double,
        maxSpeedDistanceRatio: Double,
        maintenanceRatio: Double
    ) -> SprintRunnerProfile {
        let initialRatio = maxSpeedMps > 0 ? initialSpeedMps / maxSpeedMps : 0
        if initialRatio >= 0.72 && maxSpeedDistanceRatio <= 0.55 {
            return .explosiveStart
        } else if maintenanceRatio >= 0.90 {
            return .highEndurance
        } else if initialRatio < 0.65 && maxSpeedDistanceRatio >= 0.55 {
            return .strongAcceleration
        } else {
            return .balanced
        }
    }

    /// 秒数を短距離（"7.42 s"）または長距離（"3:45.2"）で見やすくフォーマットする
    static func formatDuration(_ seconds: TimeInterval, longFormat: Bool) -> String {
        if longFormat || seconds >= 60.0 {
            let totalSec = Int(seconds)
            let mins = totalSec / 60
            let secs = totalSec % 60
            let tenths = Int((seconds - Double(totalSec)) * 10)
            return String(format: "%d:%02d.%d", mins, secs, max(0, tenths))
        }
        return String(format: "%.2f", seconds)
    }

    /// 速度（m/s）から1kmあたりのペース（例: "4'15\"/km"）を算出する
    static func formatPacePerKm(speedMps: Double) -> String {
        guard speedMps > 0.2 else { return "--'--\"/km" }
        let secondsPerKm = 1000.0 / speedMps
        let mins = Int(secondsPerKm) / 60
        let secs = Int(secondsPerKm) % 60
        return String(format: "%d'%02d\"/km", mins, secs)
    }
}
