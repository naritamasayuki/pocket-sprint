import XCTest
@testable import PocketSprint

final class PocketSprintTests: XCTestCase {

    func testInterpolateTimeAtExactAndIntermediateDistance() {
        let samples = [
            SprintSample(elapsedTime: 0.0, distanceMeters: 0.0, speedMps: 0.0),
            SprintSample(elapsedTime: 2.0, distanceMeters: 10.0, speedMps: 6.0),
            SprintSample(elapsedTime: 5.0, distanceMeters: 35.0, speedMps: 8.5),
            SprintSample(elapsedTime: 7.0, distanceMeters: 55.0, speedMps: 8.0)
        ]

        // 50m地点は (35m, 5.0s) と (55m, 7.0s) の間の 75% -> 6.5s
        let time50 = SprintAnalyzer.interpolateTime(atDistance: 50.0, in: samples)
        XCTAssertNotNil(time50)
        XCTAssertEqual(time50!, 6.5, accuracy: 0.001)

        // 10m地点はちょうど 2.0s
        let time10 = SprintAnalyzer.interpolateTime(atDistance: 10.0, in: samples)
        XCTAssertNotNil(time10)
        XCTAssertEqual(time10!, 2.0, accuracy: 0.001)
    }

    func testAnalyze50mSprintMetricsAndSplits() {
        let samples = [
            SprintSample(elapsedTime: 0.0, distanceMeters: 0.0, speedMps: 0.0),
            SprintSample(elapsedTime: 2.0, distanceMeters: 10.0, speedMps: 6.2),
            SprintSample(elapsedTime: 3.3, distanceMeters: 20.0, speedMps: 8.0),
            SprintSample(elapsedTime: 4.5, distanceMeters: 30.0, speedMps: 8.8),
            SprintSample(elapsedTime: 5.7, distanceMeters: 40.0, speedMps: 8.4),
            SprintSample(elapsedTime: 7.0, distanceMeters: 50.0, speedMps: 7.8)
        ]

        let analysis = SprintAnalyzer.analyze(
            samples: samples,
            targetDistanceMeters: 50.0,
            reactionTime: 0.18
        )

        XCTAssertEqual(analysis.totalTime, 7.0, accuracy: 0.01)
        XCTAssertEqual(analysis.reactionTime ?? 0, 0.18, accuracy: 0.001)
        XCTAssertEqual(analysis.initialSpeedMps, 5.0, accuracy: 0.05) // 10m / 2.0s
        XCTAssertEqual(analysis.maxSpeedMps, 8.8, accuracy: 0.01)
        XCTAssertEqual(analysis.maxSpeedDistanceMeters, 30.0, accuracy: 0.01)
        XCTAssertEqual(analysis.accelerationGainMps, 3.8, accuracy: 0.05)
        XCTAssertEqual(analysis.splits.count, 5) // 0-10, 10-20, 20-30, 30-40, 40-50
        XCTAssertGreaterThan(analysis.speedMaintenanceRatio, 0.7)
        XCTAssertLessThanOrEqual(analysis.speedMaintenanceRatio, 1.0)
    }

    func testPistolSoundGeneratorProducesValidWAV() {
        let wav = PistolSoundGenerator.generatePistolCrackWAV(durationSeconds: 0.5)
        XCTAssertGreaterThan(wav.count, 44)
        let riff = String(data: wav.subdata(in: 0..<4), encoding: .ascii)
        let wave = String(data: wav.subdata(in: 8..<12), encoding: .ascii)
        XCTAssertEqual(riff, "RIFF")
        XCTAssertEqual(wave, "WAVE")
    }

    @MainActor
    func testPreferredSpeechLanguageCode() {
        XCTAssertEqual(AudioCoachService.preferredSpeechLanguageCode(locale: Locale(identifier: "ja_JP")), "ja-JP")
        XCTAssertEqual(AudioCoachService.preferredSpeechLanguageCode(locale: Locale(identifier: "en_US")), "en-US")
        XCTAssertEqual(AudioCoachService.preferredSpeechLanguageCode(locale: Locale(identifier: "zh_CN")), "zh-CN")
        XCTAssertEqual(AudioCoachService.preferredSpeechLanguageCode(locale: Locale(identifier: "zh_TW")), "zh-TW")
    }

    func testSprintStorageSaveAndLoad() {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("test_sprint_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let storage = SprintStorageService(fileURL: tempURL)
        let samples = [
            SprintSample(elapsedTime: 0, distanceMeters: 0, speedMps: 0),
            SprintSample(elapsedTime: 7.2, distanceMeters: 50, speedMps: 7.5)
        ]
        let analysis = SprintAnalyzer.analyze(samples: samples, targetDistanceMeters: 50, reactionTime: 0.2)
        let run = SprintRun(targetDistanceMeters: 50, analysis: analysis, samples: samples, isSimulated: true)

        storage.saveRuns([run])
        let loaded = storage.loadRuns()

        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.targetDistanceMeters, 50)
        XCTAssertEqual(loaded.first?.analysis.totalTime ?? 0, 7.2, accuracy: 0.01)
    }

    func testAffiliateURLBuilder() {
        let jpURL = AffiliateHelper.amazonSearchURL(keyword: "陸上 ラダー", locale: Locale(identifier: "ja_JP"))
        XCTAssertNotNil(jpURL)
        XCTAssertEqual(jpURL?.host, "www.amazon.co.jp")
        XCTAssertTrue(jpURL?.absoluteString.contains("tag=shirokumacamp-22") == true)

        let usURL = AffiliateHelper.amazonSearchURL(keyword: "sprint ladder", locale: Locale(identifier: "en_US"))
        XCTAssertNotNil(usURL)
        XCTAssertEqual(usURL?.host, "www.amazon.com")
    }

    func testDailyUsageLimitThreeRunsAndNextDayReset() {
        let suiteName = "PocketSprintTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let service = UsageLimitService(defaults: defaults)
        let day1 = Date(timeIntervalSince1970: 1_700_000_000) // ある日
        let day2 = day1.addingTimeInterval(86_400)           // 翌日

        XCTAssertTrue(service.canStartSprint(now: day1))
        XCTAssertEqual(service.remainingFreeRunsToday(now: day1), 3)

        service.recordCompletedSprint(now: day1)
        service.recordCompletedSprint(now: day1)
        service.recordCompletedSprint(now: day1)

        XCTAssertEqual(service.usedCountToday(now: day1), 3)
        XCTAssertEqual(service.remainingFreeRunsToday(now: day1), 0)
        XCTAssertFalse(service.canStartSprint(now: day1))

        // 翌日になるとリセットされる
        XCTAssertEqual(service.usedCountToday(now: day2), 0)
        XCTAssertEqual(service.remainingFreeRunsToday(now: day2), 3)
        XCTAssertTrue(service.canStartSprint(now: day2))

        // Pro（100円買い切り）アンロック後は同日でも無制限
        service.isProUnlocked = true
        XCTAssertTrue(service.canStartSprint(now: day1))
    }

    func testAdVisibilityForFreeAndPaidUsers() {
        XCTAssertTrue(AdConfig.shouldShowAds(isProUnlocked: false))
        XCTAssertFalse(AdConfig.shouldShowAds(isProUnlocked: true))
    }

    func testProfileSpecificRecommendations() {
        let recs = AffiliateHelper.recommendations(for: .explosiveStart)
        XCTAssertEqual(recs.count, 3)
        XCTAssertEqual(recs.first?.id, "spikes")
    }

    func testLongDistanceSplitsAndPaceFormatting() {
        let samples = [
            SprintSample(elapsedTime: 0, distanceMeters: 0, speedMps: 0),
            SprintSample(elapsedTime: 240, distanceMeters: 1000, speedMps: 4.16),
            SprintSample(elapsedTime: 490, distanceMeters: 2000, speedMps: 4.00)
        ]
        let analysis = SprintAnalyzer.analyze(samples: samples, targetDistanceMeters: 2000, reactionTime: 0.2)
        XCTAssertEqual(analysis.splits.count, 2) // 0-1000m, 1000-2000m
        XCTAssertEqual(SprintAnalyzer.formatDuration(240.5, longFormat: true), "4:00.5")
        XCTAssertEqual(SprintAnalyzer.formatPacePerKm(speedMps: 4.0), "4'10\"/km")
    }

    func testAppleMapsRouteURLGeneration() {
        let start = RoutePoint(latitude: 35.6812, longitude: 139.7571, elapsedTime: 0, speedMps: 0)
        let goal = RoutePoint(latitude: 35.6850, longitude: 139.7600, elapsedTime: 240, speedMps: 4.0)
        let url = MapLinkHelper.appleMapsRouteURL(from: start, to: goal)
        XCTAssertNotNil(url)
        XCTAssertEqual(url?.host, "maps.apple.com")
        XCTAssertTrue(url?.absoluteString.contains("saddr=35.6812,139.7571") == true)
        XCTAssertTrue(url?.absoluteString.contains("daddr=35.685,139.76") == true)
    }
}
