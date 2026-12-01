import Combine
import CoreLocation
import Foundation
import SwiftUI
import os

/// 計測画面・履歴・音声コーチ・トラッカーを統括するメインViewModel
@MainActor
final class SprintViewModel: ObservableObject {
    private let logger = Logger(subsystem: "com.pocketsprint.app", category: "SprintViewModel")

    let settings: SprintSettings
    let audioCoach: AudioCoachService
    let tracker: LocationMotionTracker
    let usageLimitService: UsageLimitService
    let storeService: StoreService
    private let storage: SprintStorageService

    @Published var phase: SprintPhase = .idle
    @Published var elapsedTime: TimeInterval = 0
    @Published var currentDistanceMeters: Double = 0
    @Published var currentSpeedMps: Double = 0
    @Published var runs: [SprintRun] = []
    @Published var latestRun: SprintRun?
    @Published var showPaywall: Bool = false

    private var sequenceTask: Task<Void, Never>?
    private var settingsCancellable: AnyCancellable?
    private var storeCancellable: AnyCancellable?
    private var lastAnnouncedKm: Int = 0

    init(
        settings: SprintSettings = SprintSettings(),
        audioCoach: AudioCoachService? = nil,
        tracker: LocationMotionTracker? = nil,
        storage: SprintStorageService = SprintStorageService(),
        usageLimitService: UsageLimitService = UsageLimitService(),
        storeService: StoreService? = nil
    ) {
        self.settings = settings
        self.audioCoach = audioCoach ?? AudioCoachService()
        self.tracker = tracker ?? LocationMotionTracker()
        self.storage = storage
        self.usageLimitService = usageLimitService
        let resolvedStore = storeService ?? StoreService(usageLimitService: usageLimitService)
        self.storeService = resolvedStore
        self.runs = storage.loadRuns()
        self.settingsCancellable = settings.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        self.storeCancellable = resolvedStore.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    var isProUnlocked: Bool {
        storeService.isProUnlocked
    }

    var remainingFreeRunsToday: Int {
        usageLimitService.remainingFreeRunsToday()
    }

    var permissionAuthorized: Bool {
        let status = tracker.authorizationStatus
        return status == .authorizedWhenInUse || status == .authorizedAlways
    }

    func requestLocationPermission() {
        tracker.requestPermissions()
    }

    /// 計測シーケンスを開始する（カウントダウン → 位置について → 用意 → パーン！ → 計測）
    func startSprintFlow() {
        guard !phase.isActive else { return }

        guard usageLimitService.canStartSprint() else {
            showPaywall = true
            return
        }

        if !settings.isDemoMode && !permissionAuthorized {
            tracker.requestPermissions()
            phase = .failed(String(localized: "error_location_permission_required"))
            return
        }

        sequenceTask?.cancel()
        elapsedTime = 0
        currentDistanceMeters = 0
        currentSpeedMps = 0
        latestRun = nil

        audioCoach.activateAudioSession()
        if !settings.isDemoMode {
            tracker.startWarmup()
        }

        sequenceTask = Task { [weak self] in
            guard let self else { return }
            do {
                // 1. ポケットに入れる猶予カウントダウン
                let countdown = self.settings.pocketCountdownSeconds
                if countdown > 0 {
                    self.phase = .pocketCountdown(remaining: countdown)
                    self.audioCoach.speak(String(localized: "voice_put_in_pocket"))
                    for sec in stride(from: countdown, through: 1, by: -1) {
                        try Task.checkCancellation()
                        self.phase = .pocketCountdown(remaining: sec)
                        if sec <= 3 {
                            self.audioCoach.playBeep()
                        }
                        try await Task.sleep(for: .seconds(1))
                    }
                }

                // 2. 「位置について」
                if self.settings.includeOnYourMarks {
                    try Task.checkCancellation()
                    self.phase = .onYourMarks
                    await self.audioCoach.speakAndWait(String(localized: "voice_on_your_marks"))
                    try await Task.sleep(for: .milliseconds(900))
                }

                // 3. 「用意」
                try Task.checkCancellation()
                self.phase = .set
                await self.audioCoach.speakAndWait(String(localized: "voice_set"))

                // 溜め時間
                let holdMs = Int(self.settings.setHoldDurationSeconds * 1000)
                try await Task.sleep(for: .milliseconds(max(400, holdMs)))

                // 4. ピストル音「パーン！」＋ 計測スタート
                try Task.checkCancellation()
                self.beginMeasurement()
            } catch is CancellationError {
                self.logger.info("計測シーケンスがキャンセルされました。")
            } catch {
                self.logger.error("計測シーケンスでエラーが発生しました: \(error.localizedDescription, privacy: .public)")
                self.phase = .failed(error.localizedDescription)
            }
        }
    }

    private func beginMeasurement() {
        phase = .running
        lastAnnouncedKm = 0
        audioCoach.playPistolSound()

        let targetDistance = settings.targetDistanceMeters
        let demoMode = settings.isDemoMode

        tracker.startSprint(
            targetDistanceMeters: targetDistance,
            isDemoMode: demoMode,
            onProgress: { [weak self] progress in
                guard let self else { return }
                self.elapsedTime = progress.elapsedTime
                self.currentDistanceMeters = progress.distanceMeters
                self.currentSpeedMps = progress.currentSpeedMps

                // 長距離時は1km通過ごとに音声ラップ通知
                if targetDistance >= 1500 && self.settings.announceLongDistanceSplits {
                    let completedKm = Int(progress.distanceMeters / 1000.0)
                    if completedKm > self.lastAnnouncedKm && progress.distanceMeters < targetDistance - 50 {
                        self.lastAnnouncedKm = completedKm
                        let mins = Int(progress.elapsedTime) / 60
                        let secs = Int(progress.elapsedTime) % 60
                        let splitMsg = String(
                            format: String(localized: "voice_km_split_format"),
                            completedKm,
                            mins,
                            secs
                        )
                        self.audioCoach.speak(splitMsg)
                    }
                }
            },
            onGoalReached: { [weak self] samples, routePoints, reactionTime in
                guard let self else { return }
                self.completeSprint(
                    samples: samples,
                    routePoints: routePoints,
                    targetDistance: targetDistance,
                    reactionTime: reactionTime,
                    isSimulated: demoMode
                )
            }
        )
    }

    private func completeSprint(
        samples: [SprintSample],
        routePoints: [RoutePoint],
        targetDistance: Double,
        reactionTime: TimeInterval?,
        isSimulated: Bool
    ) {
        let analysis = SprintAnalyzer.analyze(
            samples: samples,
            targetDistanceMeters: targetDistance,
            reactionTime: reactionTime
        )
        let run = SprintRun(
            targetDistanceMeters: targetDistance,
            analysis: analysis,
            samples: samples,
            routePoints: routePoints,
            isSimulated: isSimulated
        )

        runs.insert(run, at: 0)
        storage.saveRuns(runs)
        usageLimitService.recordCompletedSprint()
        objectWillChange.send()
        latestRun = run
        elapsedTime = analysis.totalTime
        currentDistanceMeters = targetDistance
        phase = .finished

        audioCoach.playGoalChime()

        if settings.speakGoalResult {
            let announcement: String
            let speedText = settings.useKilometersPerHour
                ? String(format: "%.1f", analysis.maxSpeedKmh)
                : String(format: "%.1f", analysis.maxSpeedMps)

            if analysis.totalTime >= 60.0 {
                let mins = Int(analysis.totalTime) / 60
                let secs = Int(analysis.totalTime) % 60
                let key = settings.useKilometersPerHour
                    ? String(localized: "voice_goal_announcement_long_kmh")
                    : String(localized: "voice_goal_announcement_long_mps")
                announcement = String(format: key, mins, secs, speedText)
            } else {
                let formattedTime = String(format: "%.2f", analysis.totalTime)
                let key = settings.useKilometersPerHour
                    ? String(localized: "voice_goal_announcement_kmh")
                    : String(localized: "voice_goal_announcement_mps")
                announcement = String(format: key, formattedTime, speedText)
            }

            Task {
                try? await Task.sleep(for: .milliseconds(350))
                self.audioCoach.speak(announcement)
            }
        }
    }

    /// 走行中に手動でゴール確定させる
    func manualFinish() {
        guard case .running = phase else { return }
        tracker.forceFinish()
    }

    /// 計測を中止し待機状態へ戻す
    func cancelSprint() {
        sequenceTask?.cancel()
        sequenceTask = nil
        tracker.cancel()
        audioCoach.stopAll()
        audioCoach.deactivateAudioSession()
        phase = .idle
    }

    /// 完了画面から待機画面へリセットする
    func resetToIdle() {
        phase = .idle
        elapsedTime = 0
        currentDistanceMeters = 0
        currentSpeedMps = 0
    }

    func deleteRuns(at offsets: IndexSet) {
        runs.remove(atOffsets: offsets)
        storage.saveRuns(runs)
    }

    /// 指定距離における自己ベストタイムを返す
    func personalBestTime(forDistance meters: Double) -> TimeInterval? {
        runs
            .filter { abs($0.targetDistanceMeters - meters) < 0.5 }
            .map { $0.analysis.totalTime }
            .min()
    }
}
