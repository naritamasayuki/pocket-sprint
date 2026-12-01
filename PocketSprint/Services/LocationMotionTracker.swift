import CoreLocation
import CoreMotion
import Foundation
import os

/// 計測中の進捗スナップショット
struct TrackingProgress {
    let elapsedTime: TimeInterval
    let distanceMeters: Double
    let currentSpeedMps: Double
    let horizontalAccuracy: Double
}

/// GPSと加速度センサーを組み合わせて短距離走を計測するトラッカー
@MainActor
final class LocationMotionTracker: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let logger = Logger(subsystem: "com.pocketsprint.app", category: "LocationMotionTracker")
    private let locationManager = CLLocationManager()
    private let motionManager = CMMotionManager()
    private let motionQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "com.pocketsprint.motion"
        queue.maxConcurrentOperationCount = 1
        return queue
    }()

    @Published private(set) var authorizationStatus: CLAuthorizationStatus
    @Published private(set) var latestAccuracy: Double?
    @Published private(set) var routePoints: [RoutePoint] = []

    private var isTracking = false
    private var isDemoMode = false
    private var targetDistanceMeters: Double = 50.0
    private var sprintStartDate: Date?
    private var lastValidLocation: CLLocation?
    private var accumulatedDistance: Double = 0.0
    private var currentSpeedMps: Double = 0.0
    private var currentAccelerationG: Double = 0.0
    private var detectedReactionTime: TimeInterval?

    private var samples: [SprintSample] = []
    private var samplingTimer: Timer?
    private var onProgress: ((TrackingProgress) -> Void)?
    private var onGoalReached: ((_ samples: [SprintSample], _ routePoints: [RoutePoint], _ reactionTime: TimeInterval?) -> Void)?

    // デモモード用の仮想パラメータ
    private var demoPeakSpeedMps: Double = 8.4
    private var demoElapsedVirtual: TimeInterval = 0.0

    override init() {
        self.authorizationStatus = locationManager.authorizationStatus
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        locationManager.distanceFilter = kCLDistanceFilterNone
        locationManager.activityType = .fitness
        locationManager.pausesLocationUpdatesAutomatically = false
    }

    func requestPermissions() {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            locationManager.requestAlwaysAuthorization()
        default:
            break
        }
    }

    /// スタート前のGPSウォームアップ（ポケットに入れるカウントダウン中に位置精度を安定させる）
    func startWarmup() {
        guard authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways else {
            return
        }
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.startUpdatingLocation()
    }

    /// ピストル音と同時に本計測を開始する
    func startSprint(
        targetDistanceMeters: Double,
        isDemoMode: Bool,
        onProgress: @escaping (TrackingProgress) -> Void,
        onGoalReached: @escaping (_ samples: [SprintSample], _ routePoints: [RoutePoint], _ reactionTime: TimeInterval?) -> Void
    ) {
        self.targetDistanceMeters = targetDistanceMeters
        self.isDemoMode = isDemoMode
        self.onProgress = onProgress
        self.onGoalReached = onGoalReached

        self.sprintStartDate = Date()
        self.accumulatedDistance = 0.0
        self.currentSpeedMps = 0.0
        self.currentAccelerationG = 0.0
        self.detectedReactionTime = nil
        self.lastValidLocation = nil
        self.routePoints = []
        self.samples = [SprintSample(elapsedTime: 0, distanceMeters: 0, speedMps: 0, accelerationG: 0)]
        self.demoElapsedVirtual = 0.0
        self.isTracking = true

        if isDemoMode {
            if targetDistanceMeters >= 800 {
                // 長距離デモはキロ4分〜4分30秒ペース相当（3.7〜4.2 m/s）
                self.demoPeakSpeedMps = Double.random(in: 3.7...4.2)
            } else {
                // 短距離デモは 7.6〜9.1 m/s
                self.demoPeakSpeedMps = Double.random(in: 7.6...9.1)
            }
            startDemoTimer()
            return
        }

        // 本番センサー計測
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.startUpdatingLocation()
        startAccelerometer()
        startLiveSamplingTimer()
    }

    /// 手動で即座にゴール確定させる（GPS受信が不安定な場合のフォールバック）
    func forceFinish() {
        guard isTracking else { return }
        finishSprint()
    }

    /// 計測をキャンセルする
    func cancel() {
        isTracking = false
        samplingTimer?.invalidate()
        samplingTimer = nil
        motionManager.stopDeviceMotionUpdates()
        locationManager.stopUpdatingLocation()
        onProgress = nil
        onGoalReached = nil
    }

    // MARK: - Private Sensor Logic

    private func startAccelerometer() {
        guard motionManager.isDeviceMotionAvailable else {
            logger.info("DeviceMotion が利用できない端末です。")
            return
        }
        motionManager.deviceMotionUpdateInterval = 0.02 // 50Hz
        motionManager.startDeviceMotionUpdates(to: motionQueue) { [weak self] motion, error in
            if let error {
                Task { @MainActor in
                    self?.logger.error("モーションセンサーエラー: \(error.localizedDescription, privacy: .public)")
                }
                return
            }
            guard let motion else { return }
            let ax = motion.userAcceleration.x
            let ay = motion.userAcceleration.y
            let az = motion.userAcceleration.z
            let magnitude = sqrt(ax * ax + ay * ay + az * az)

            Task { @MainActor [weak self] in
                guard let self, self.isTracking, let startDate = self.sprintStartDate else { return }
                self.currentAccelerationG = magnitude
                // 0.35G以上の踏み出し加速度を検知したらリアクションタイムとして記録
                if self.detectedReactionTime == nil && magnitude >= 0.35 {
                    let elapsed = Date().timeIntervalSince(startDate)
                    if elapsed >= 0.05 && elapsed <= 2.0 {
                        self.detectedReactionTime = elapsed
                    }
                }
            }
        }
    }

    private func startLiveSamplingTimer() {
        samplingTimer?.invalidate()
        samplingTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.recordLiveTick()
            }
        }
    }

    private func recordLiveTick() {
        guard isTracking, let startDate = sprintStartDate else { return }
        let elapsed = Date().timeIntervalSince(startDate)

        let sample = SprintSample(
            elapsedTime: elapsed,
            distanceMeters: accumulatedDistance,
            speedMps: currentSpeedMps,
            accelerationG: currentAccelerationG
        )
        samples.append(sample)

        onProgress?(TrackingProgress(
            elapsedTime: elapsed,
            distanceMeters: accumulatedDistance,
            currentSpeedMps: currentSpeedMps,
            horizontalAccuracy: latestAccuracy ?? -1
        ))

        if accumulatedDistance >= targetDistanceMeters {
            finishSprint()
        }
    }

    private func startDemoTimer() {
        samplingTimer?.invalidate()
        samplingTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.recordDemoTick()
            }
        }
    }

    private func recordDemoTick() {
        guard isTracking else { return }
        let isLong = targetDistanceMeters >= 800
        // 長距離デモは屋内テストしやすいよう仮想時間を速めて進める
        let dt: TimeInterval = isLong ? 2.5 : 0.1
        demoElapsedVirtual += dt
        let elapsed = demoElapsedVirtual

        let reaction: TimeInterval = 0.18
        if detectedReactionTime == nil && elapsed >= reaction {
            detectedReactionTime = reaction
        }

        let runTime = max(0.0, elapsed - reaction)
        let speed: Double
        if runTime <= 0 {
            speed = 0
        } else if isLong {
            let rise = 1.0 - exp(-runTime / 4.0)
            let wave = 1.0 + 0.04 * sin(runTime / 25.0)
            speed = demoPeakSpeedMps * rise * wave
        } else {
            let rise = 1.0 - exp(-runTime / 1.45)
            let fatigue = max(0.84, 1.0 - max(0.0, runTime - 4.2) * 0.018)
            speed = demoPeakSpeedMps * rise * fatigue
        }

        accumulatedDistance += speed * dt
        currentSpeedMps = speed

        let sample = SprintSample(
            elapsedTime: elapsed,
            distanceMeters: accumulatedDistance,
            speedMps: speed,
            accelerationG: runTime < 1.5 ? 0.65 : 0.25
        )
        samples.append(sample)

        // デモ用模擬ルート（東京・皇居外苑周回付近のループ）を記録
        if routePoints.isEmpty || Int(elapsed) % (isLong ? 5 : 1) == 0 {
            let angle = (accumulatedDistance / 1200.0) * 2.0 * .pi
            let baseLat = 35.681236
            let baseLon = 139.757125
            let radiusLat = 0.0022
            let radiusLon = 0.0028
            let point = RoutePoint(
                latitude: baseLat + radiusLat * sin(angle),
                longitude: baseLon + radiusLon * (1.0 - cos(angle)),
                elapsedTime: elapsed,
                speedMps: speed
            )
            routePoints.append(point)
        }

        onProgress?(TrackingProgress(
            elapsedTime: elapsed,
            distanceMeters: accumulatedDistance,
            currentSpeedMps: speed,
            horizontalAccuracy: 3.0
        ))

        if accumulatedDistance >= targetDistanceMeters {
            finishSprint()
        }
    }

    private func finishSprint() {
        guard isTracking else { return }
        isTracking = false
        samplingTimer?.invalidate()
        samplingTimer = nil
        motionManager.stopDeviceMotionUpdates()
        locationManager.stopUpdatingLocation()

        let finalSamples = samples
        let finalRoute = routePoints
        let reaction = detectedReactionTime
        let callback = onGoalReached
        onProgress = nil
        onGoalReached = nil
        callback?(finalSamples, finalRoute, reaction)
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in
            guard let newest = locations.last else { return }
            self.latestAccuracy = newest.horizontalAccuracy

            guard self.isTracking, !self.isDemoMode else { return }
            // 精度が極端に悪い位置情報は外れ値として除外
            guard newest.horizontalAccuracy >= 0 && newest.horizontalAccuracy <= 25.0 else {
                return
            }

            if let previous = self.lastValidLocation {
                let deltaDistance = newest.distance(from: previous)
                let deltaTime = newest.timestamp.timeIntervalSince(previous.timestamp)

                if deltaTime > 0.05 {
                    let instantSpeed = deltaDistance / deltaTime
                    // 人間の短距離走の上限(約13m/s = 46.8km/h)を超えるGPSジャンプは除外
                    if instantSpeed <= 14.5 {
                        self.accumulatedDistance += deltaDistance
                        let reportedSpeed = newest.speed >= 0 ? newest.speed : instantSpeed
                        self.currentSpeedMps = min(reportedSpeed, 14.0)
                        self.lastValidLocation = newest

                        if let startDate = self.sprintStartDate {
                            self.routePoints.append(RoutePoint(
                                latitude: newest.coordinate.latitude,
                                longitude: newest.coordinate.longitude,
                                elapsedTime: Date().timeIntervalSince(startDate),
                                speedMps: self.currentSpeedMps
                            ))
                        }
                    }
                }
            } else {
                self.lastValidLocation = newest
                self.routePoints.append(RoutePoint(
                    latitude: newest.coordinate.latitude,
                    longitude: newest.coordinate.longitude,
                    elapsedTime: 0,
                    speedMps: 0
                ))
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.logger.error("位置情報取得エラー: \(error.localizedDescription, privacy: .public)")
        }
    }
}
