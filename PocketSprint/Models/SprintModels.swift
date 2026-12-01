import CoreLocation
import Foundation

/// 計測種別（短距離 / 長距離）
enum SprintCategory: String, Codable, CaseIterable, Identifiable {
    case sprint
    case longDistance

    var id: String { rawValue }

    var localizedTitleKey: String.LocalizationValue {
        switch self {
        case .sprint: return "category_sprint"
        case .longDistance: return "category_long_distance"
        }
    }
}

/// 短距離走・長距離走の距離プリセット
enum SprintDistancePreset: Hashable, Identifiable {
    case meters30
    case meters50
    case meters100
    case meters200
    case meters1000
    case meters1500
    case meters3000
    case meters5000
    case meters10000
    case custom(Double)

    var id: String {
        switch self {
        case .meters30: return "30"
        case .meters50: return "50"
        case .meters100: return "100"
        case .meters200: return "200"
        case .meters1000: return "1000"
        case .meters1500: return "1500"
        case .meters3000: return "3000"
        case .meters5000: return "5000"
        case .meters10000: return "10000"
        case .custom(let value): return "custom_\(Int(value))"
        }
    }

    var meters: Double {
        switch self {
        case .meters30: return 30
        case .meters50: return 50
        case .meters100: return 100
        case .meters200: return 200
        case .meters1000: return 1000
        case .meters1500: return 1500
        case .meters3000: return 3000
        case .meters5000: return 5000
        case .meters10000: return 10000
        case .custom(let value): return value
        }
    }

    var shortLabel: String {
        if meters >= 1000 && meters.truncatingRemainder(dividingBy: 1000) == 0 {
            return "\(Int(meters / 1000))km"
        }
        return "\(Int(meters))m"
    }

    static let sprintPresets: [SprintDistancePreset] = [
        .meters50,
        .meters100,
        .meters30,
        .meters200
    ]

    static let longDistancePresets: [SprintDistancePreset] = [
        .meters1000,
        .meters1500,
        .meters3000,
        .meters5000,
        .meters10000
    ]

    static let standardPresets: [SprintDistancePreset] = sprintPresets
}

/// 計測の進行フェーズ
enum SprintPhase: Equatable {
    case idle
    case pocketCountdown(remaining: Int)
    case onYourMarks
    case set
    case running
    case finished
    case failed(String)

    var isActive: Bool {
        switch self {
        case .pocketCountdown, .onYourMarks, .set, .running:
            return true
        case .idle, .finished, .failed:
            return false
        }
    }
}

/// 計測中の時系列サンプルデータ
struct SprintSample: Identifiable, Codable, Hashable {
    let id: UUID
    /// スタート音からの経過時間（秒）
    let elapsedTime: TimeInterval
    /// スタート地点からの累積距離（メートル）
    let distanceMeters: Double
    /// 瞬時速度（m/s）
    let speedMps: Double
    /// 合成加速度の大きさ（G）
    let accelerationG: Double

    init(
        id: UUID = UUID(),
        elapsedTime: TimeInterval,
        distanceMeters: Double,
        speedMps: Double,
        accelerationG: Double = 0
    ) {
        self.id = id
        self.elapsedTime = elapsedTime
        self.distanceMeters = distanceMeters
        self.speedMps = speedMps
        self.accelerationG = accelerationG
    }

    var speedKmh: Double {
        speedMps * 3.6
    }
}

/// 10mごとの区間スプリットデータ
struct SplitSegment: Identifiable, Codable, Hashable {
    let id: UUID
    let fromMeters: Double
    let toMeters: Double
    /// スタートからの通過タイム（秒）
    let splitTime: TimeInterval
    /// この区間のみの所要時間（秒）
    let segmentTime: TimeInterval
    /// この区間の平均速度（m/s）
    let averageSpeedMps: Double

    init(
        id: UUID = UUID(),
        fromMeters: Double,
        toMeters: Double,
        splitTime: TimeInterval,
        segmentTime: TimeInterval,
        averageSpeedMps: Double
    ) {
        self.id = id
        self.fromMeters = fromMeters
        self.toMeters = toMeters
        self.splitTime = splitTime
        self.segmentTime = segmentTime
        self.averageSpeedMps = averageSpeedMps
    }

    var averageSpeedKmh: Double {
        averageSpeedMps * 3.6
    }
}

/// 走行タイプの分類
enum SprintRunnerProfile: String, Codable, Hashable {
    case explosiveStart
    case strongAcceleration
    case highEndurance
    case balanced

    var localizedTitleKey: String.LocalizationValue {
        switch self {
        case .explosiveStart: return "profile_explosive_start_title"
        case .strongAcceleration: return "profile_strong_acceleration_title"
        case .highEndurance: return "profile_high_endurance_title"
        case .balanced: return "profile_balanced_title"
        }
    }

    var localizedAdviceKey: String.LocalizationValue {
        switch self {
        case .explosiveStart: return "profile_explosive_start_advice"
        case .strongAcceleration: return "profile_strong_acceleration_advice"
        case .highEndurance: return "profile_high_endurance_advice"
        case .balanced: return "profile_balanced_advice"
        }
    }
}

/// 詳細分析結果
struct SprintAnalysis: Codable, Hashable {
    /// ゴールタイム（秒）
    let totalTime: TimeInterval
    /// 反応時間（ピストル音から動き出しまで、秒）
    let reactionTime: TimeInterval?
    /// 初速（0〜10m区間の平均速度 m/s）
    let initialSpeedMps: Double
    /// 最高速度（m/s）
    let maxSpeedMps: Double
    /// 最高速度到達距離（m）
    let maxSpeedDistanceMeters: Double
    /// 最高速度到達時間（秒）
    let maxSpeedTime: TimeInterval
    /// 全区間平均速度（m/s）
    let averageSpeedMps: Double
    /// 初速から最高速度への伸び幅（m/s）
    let accelerationGainMps: Double
    /// 終盤の速度維持率（0.0〜1.0）
    let speedMaintenanceRatio: Double
    /// 区間スプリット
    let splits: [SplitSegment]
    /// 走行タイプ
    let runnerProfile: SprintRunnerProfile

    var maxSpeedKmh: Double { maxSpeedMps * 3.6 }
    var averageSpeedKmh: Double { averageSpeedMps * 3.6 }
    var initialSpeedKmh: Double { initialSpeedMps * 3.6 }
    var accelerationGainKmh: Double { accelerationGainMps * 3.6 }
}

/// 走行ルートのGPS座標ポイント
struct RoutePoint: Identifiable, Codable, Hashable {
    let id: UUID
    let latitude: Double
    let longitude: Double
    let elapsedTime: TimeInterval
    let speedMps: Double

    init(
        id: UUID = UUID(),
        latitude: Double,
        longitude: Double,
        elapsedTime: TimeInterval,
        speedMps: Double
    ) {
        self.id = id
        self.latitude = latitude
        self.longitude = longitude
        self.elapsedTime = elapsedTime
        self.speedMps = speedMps
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

/// 1回の計測記録
struct SprintRun: Identifiable, Codable, Hashable {
    let id: UUID
    let date: Date
    let targetDistanceMeters: Double
    let analysis: SprintAnalysis
    let samples: [SprintSample]
    let routePoints: [RoutePoint]
    let isSimulated: Bool

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        targetDistanceMeters: Double,
        analysis: SprintAnalysis,
        samples: [SprintSample],
        routePoints: [RoutePoint] = [],
        isSimulated: Bool = false
    ) {
        self.id = id
        self.date = date
        self.targetDistanceMeters = targetDistanceMeters
        self.analysis = analysis
        self.samples = samples
        self.routePoints = routePoints
        self.isSimulated = isSimulated
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        date = try container.decode(Date.self, forKey: .date)
        targetDistanceMeters = try container.decode(Double.self, forKey: .targetDistanceMeters)
        analysis = try container.decode(SprintAnalysis.self, forKey: .analysis)
        samples = try container.decode([SprintSample].self, forKey: .samples)
        routePoints = try container.decodeIfPresent([RoutePoint].self, forKey: .routePoints) ?? []
        isSimulated = try container.decodeIfPresent(Bool.self, forKey: .isSimulated) ?? false
    }

    var isLongDistance: Bool {
        targetDistanceMeters >= 800
    }
}
