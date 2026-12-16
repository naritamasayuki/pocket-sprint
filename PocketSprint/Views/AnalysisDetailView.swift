import Charts
import MapKit
import StoreKit
import SwiftUI

struct AnalysisDetailView: View {
    let run: SprintRun
    @ObservedObject var settings: SprintSettings
    @Environment(\.requestReview) private var requestReview
    @AppStorage("pocketsprint_result_view_count") private var resultViewCount = 0
    @State private var hasRequestedReviewThisAppear = false

    private var speedUnitLabel: String {
        settings.useKilometersPerHour ? "km/h" : "m/s"
    }

    private func displaySpeedValue(_ mps: Double) -> Double {
        settings.useKilometersPerHour ? mps * 3.6 : mps
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                headerCard
                if !run.routePoints.isEmpty {
                    routeMapCard
                }
                metricsGrid
                speedChartCard
                splitsTableCard
                profileAdviceCard
                recommendedGearCard
            }
            .padding()
        }
        .navigationTitle(String(format: String(localized: "title_analysis_distance"), Int(run.targetDistanceMeters)))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: shareSummaryText) {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
        .onAppear {
            requestReviewIfAppropriate()
        }
    }

    private func requestReviewIfAppropriate() {
        guard !run.isSimulated, !hasRequestedReviewThisAppear else { return }
        hasRequestedReviewThisAppear = true
        resultViewCount += 1
        guard resultViewCount == 2 || resultViewCount == 6 else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.2))
            requestReview()
        }
    }

    // MARK: - Header

    private var headerCard: some View {
        VStack(spacing: 8) {
            Text(run.date.formatted(date: .abbreviated, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(SprintAnalyzer.formatDuration(run.analysis.totalTime, longFormat: run.isLongDistance))
                    .font(.system(size: 52, weight: .black, design: .rounded))
                if !run.isLongDistance && run.analysis.totalTime < 60 {
                    Text(String(localized: "unit_seconds"))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.secondary)
                }
            }

            if run.isLongDistance {
                Text(String(format: String(localized: "label_average_pace_format"), SprintAnalyzer.formatPacePerKm(speedMps: run.analysis.averageSpeedMps)))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
            }

            if run.isSimulated {
                Text(String(localized: "badge_demo_run"))
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.purple.opacity(0.15), in: Capsule())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
    }

    // MARK: - Route Map Card

    private var routeMapCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(String(localized: "title_route_map"), systemImage: "map.fill")
                    .font(.headline)
                    .foregroundStyle(.orange)
                Spacer()
            }

            Map {
                MapPolyline(coordinates: run.routePoints.map(\.coordinate))
                    .stroke(.orange, lineWidth: 4)
                if let first = run.routePoints.first {
                    Marker(String(localized: "map_marker_start"), coordinate: first.coordinate)
                        .tint(.green)
                }
                if let last = run.routePoints.last, run.routePoints.count > 1 {
                    Marker(String(localized: "map_marker_goal"), coordinate: last.coordinate)
                        .tint(.red)
                }
            }
            .frame(height: 210)
            .clipShape(RoundedRectangle(cornerRadius: 12))

            Button {
                MapLinkHelper.openInAppleMaps(
                    routePoints: run.routePoints,
                    startName: String(localized: "map_marker_start"),
                    finishName: String(localized: "map_marker_goal")
                )
            } label: {
                Label(String(localized: "button_open_in_apple_maps"), systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Metrics Grid

    private var metricsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            metricCard(
                title: String(localized: "metric_initial_speed_detail"),
                value: settings.formatSpeed(run.analysis.initialSpeedMps),
                icon: "hare.fill",
                color: .orange
            )
            metricCard(
                title: String(localized: "metric_max_speed"),
                value: settings.formatSpeed(run.analysis.maxSpeedMps),
                subtitle: String(format: String(localized: "subtitle_at_distance"), run.analysis.maxSpeedDistanceMeters),
                icon: "bolt.fill",
                color: .red
            )
            metricCard(
                title: String(localized: "metric_speed_gain"),
                value: "+\(settings.formatSpeed(run.analysis.accelerationGainMps))",
                icon: "arrow.up.right",
                color: .green
            )
            metricCard(
                title: String(localized: "metric_average_speed"),
                value: settings.formatSpeed(run.analysis.averageSpeedMps),
                icon: "speedometer",
                color: .blue
            )
            metricCard(
                title: String(localized: "metric_reaction_time"),
                value: run.analysis.reactionTime.map { String(format: "%.2f s", $0) } ?? "--",
                icon: "waveform.path.ecg",
                color: .purple
            )
            metricCard(
                title: String(localized: "metric_maintenance_ratio"),
                value: String(format: "%.0f%%", run.analysis.speedMaintenanceRatio * 100),
                icon: "shield.checkered",
                color: .teal
            )
        }
    }

    private func metricCard(
        title: String,
        value: String,
        subtitle: String? = nil,
        icon: String,
        color: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(color)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
            if let subtitle {
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - Speed Chart

    private var speedChartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "title_speed_curve"))
                .font(.headline)

            Chart {
                ForEach(run.samples) { sample in
                    let clampedDist = min(sample.distanceMeters, run.targetDistanceMeters)
                    let speedVal = displaySpeedValue(sample.speedMps)

                    AreaMark(
                        x: .value(String(localized: "axis_distance"), clampedDist),
                        y: .value(speedUnitLabel, speedVal)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.orange.opacity(0.35), .orange.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    LineMark(
                        x: .value(String(localized: "axis_distance"), clampedDist),
                        y: .value(speedUnitLabel, speedVal)
                    )
                    .foregroundStyle(.orange)
                    .lineStyle(StrokeStyle(lineWidth: 3))
                    .interpolationMethod(.catmullRom)
                }

                PointMark(
                    x: .value(String(localized: "axis_distance"), min(run.analysis.maxSpeedDistanceMeters, run.targetDistanceMeters)),
                    y: .value(speedUnitLabel, displaySpeedValue(run.analysis.maxSpeedMps))
                )
                .foregroundStyle(.red)
                .symbolSize(70)
            }
            .chartXAxisLabel(String(localized: "axis_distance_unit"))
            .chartYAxisLabel(speedUnitLabel)
            .frame(height: 220)
        }
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Splits Table

    private var splitsTableCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "title_split_laps"))
                .font(.headline)

            ForEach(run.analysis.splits) { split in
                HStack {
                    Text("\(Int(split.fromMeters))–\(Int(split.toMeters)) m")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .frame(width: 82, alignment: .leading)
                    Spacer()
                    Text(String(format: "%.2f s", split.segmentTime))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(settings.formatSpeed(split.averageSpeedMps))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .frame(width: 96, alignment: .trailing)
                }
                .padding(.vertical, 6)
                if split.id != run.analysis.splits.last?.id {
                    Divider()
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Runner Profile Advice

    private var profileAdviceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(String(localized: "title_sprint_diagnosis"), systemImage: "lightbulb.fill")
                .font(.headline)
                .foregroundStyle(.orange)

            Text(String(localized: run.analysis.runnerProfile.localizedTitleKey))
                .font(.title3.weight(.bold))

            Text(String(localized: run.analysis.runnerProfile.localizedAdviceKey))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Recommended Gear (PR)

    private var recommendedGearCard: some View {
        let items = AffiliateHelper.recommendations(for: run.analysis.runnerProfile)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(String(localized: "title_recommended_training_gear"))
                    .font(.headline)
                Spacer()
                Text("PR")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.2), in: RoundedRectangle(cornerRadius: 4))
            }
            Text(String(localized: "subtitle_recommended_training_gear"))
                .font(.caption)
                .foregroundStyle(.secondary)

            ForEach(items) { item in
                let keyword = String(localized: item.searchKeywordKey)
                if let url = AffiliateHelper.amazonSearchURL(keyword: keyword) {
                    Link(destination: url) {
                        HStack(spacing: 12) {
                            Image(systemName: item.systemImage)
                                .font(.title3)
                                .foregroundStyle(.orange)
                                .frame(width: 28)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(String(localized: item.titleKey))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(String(localized: item.subtitleKey))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Image(systemName: "arrow.up.right.square")
                                .foregroundStyle(.secondary)
                        }
                        .padding(10)
                        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var shareSummaryText: String {
        String(
            format: String(localized: "share_summary_format"),
            Int(run.targetDistanceMeters),
            run.analysis.totalTime,
            settings.formatSpeed(run.analysis.maxSpeedMps),
            settings.formatSpeed(run.analysis.initialSpeedMps)
        )
    }
}
