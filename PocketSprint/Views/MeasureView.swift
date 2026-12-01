import MapKit
import SwiftUI

struct MeasureView: View {
    @ObservedObject var viewModel: SprintViewModel
    @State private var showCustomDistanceSheet = false
    @State private var customDistanceText = "60"
    @State private var selectedRunForAnalysis: SprintRun?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    statusHeaderBanner
                    distanceSelectorSection
                    mainActionCard

                    if case .finished = viewModel.phase, let run = viewModel.latestRun {
                        finishedSummaryCard(run: run)
                    }
                }
                .padding()
            }
            .safeAreaInset(edge: .bottom) {
                AdBannerView(isProUnlocked: viewModel.isProUnlocked) {
                    viewModel.showPaywall = true
                }
                .background(.ultraThinMaterial)
            }
            .navigationTitle(String(localized: "app_title"))
            .sheet(isPresented: $showCustomDistanceSheet) {
                customDistanceSheet
            }
            .sheet(isPresented: $viewModel.showPaywall) {
                PaywallView(storeService: viewModel.storeService)
            }
            .navigationDestination(item: $selectedRunForAnalysis) { run in
                AnalysisDetailView(run: run, settings: viewModel.settings)
            }
        }
    }

    // MARK: - Status Banner

    @ViewBuilder
    private var statusHeaderBanner: some View {
        VStack(spacing: 8) {
            if !viewModel.isProUnlocked {
                HStack(spacing: 8) {
                    Image(systemName: "ticket.fill")
                        .foregroundStyle(.orange)
                    Text(String(format: String(localized: "banner_free_runs_remaining"), viewModel.remainingFreeRunsToday, UsageLimitService.dailyFreeLimit))
                        .font(.footnote.weight(.medium))
                    Spacer()
                    Button(String(localized: "button_unlock_unlimited")) {
                        viewModel.showPaywall = true
                    }
                    .font(.caption.weight(.bold))
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                }
                .padding(10)
                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            }

            if viewModel.settings.isDemoMode {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundStyle(.purple)
                Text(String(localized: "banner_demo_mode_active"))
                    .font(.footnote.weight(.medium))
                Spacer()
            }
            .padding(12)
            .background(Color.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        } else if !viewModel.permissionAuthorized {
            HStack(spacing: 10) {
                Image(systemName: "location.slash.fill")
                    .foregroundStyle(.red)
                Text(String(localized: "banner_location_permission_needed"))
                    .font(.footnote)
                Spacer()
                Button(String(localized: "button_allow")) {
                    viewModel.requestLocationPermission()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            .padding(12)
            .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
        }
        }
    }

    // MARK: - Distance Selector

    private var activePresets: [SprintDistancePreset] {
        viewModel.settings.selectedCategory == .sprint
            ? SprintDistancePreset.sprintPresets
            : SprintDistancePreset.longDistancePresets
    }

    private var distanceSelectorSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker(String(localized: "label_run_category"), selection: Binding(
                get: { viewModel.settings.selectedCategory },
                set: { newCategory in
                    viewModel.settings.selectedCategory = newCategory
                    viewModel.settings.targetDistanceMeters = (newCategory == .sprint) ? 50 : 1000
                }
            )) {
                ForEach(SprintCategory.allCases) { category in
                    Text(String(localized: category.localizedTitleKey)).tag(category)
                }
            }
            .pickerStyle(.segmented)
            .disabled(viewModel.phase.isActive)

            HStack {
                Text(String(localized: "label_target_distance"))
                    .font(.headline)
                Spacer()
                if let best = viewModel.personalBestTime(forDistance: viewModel.settings.targetDistanceMeters) {
                    Label(
                        String(format: String(localized: "label_personal_best_format"), best),
                        systemImage: "crown.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(activePresets) { preset in
                        let isSelected = abs(viewModel.settings.targetDistanceMeters - preset.meters) < 0.5
                        Button {
                            viewModel.settings.targetDistanceMeters = preset.meters
                        } label: {
                            Text(preset.shortLabel)
                                .font(.subheadline.weight(.bold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(
                                    isSelected ? Color.orange : Color(.secondarySystemBackground),
                                    in: RoundedRectangle(cornerRadius: 10)
                                )
                                .foregroundStyle(isSelected ? .white : .primary)
                        }
                        .disabled(viewModel.phase.isActive)
                    }

                    let isCustom = !activePresets.contains {
                        abs($0.meters - viewModel.settings.targetDistanceMeters) < 0.5
                    }
                    Button {
                        customDistanceText = "\(Int(viewModel.settings.targetDistanceMeters))"
                        showCustomDistanceSheet = true
                    } label: {
                        Text(isCustom ? "\(Int(viewModel.settings.targetDistanceMeters))m" : String(localized: "button_custom"))
                            .font(.subheadline.weight(.bold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(
                                isCustom ? Color.orange : Color(.secondarySystemBackground),
                                in: RoundedRectangle(cornerRadius: 10)
                            )
                            .foregroundStyle(isCustom ? .white : .primary)
                    }
                    .disabled(viewModel.phase.isActive)
                }
            }
        }
    }

    // MARK: - Main Action Card

    private var mainActionCard: some View {
        VStack(spacing: 18) {
            switch viewModel.phase {
            case .idle:
                idleContent
            case .pocketCountdown(let remaining):
                countdownContent(remaining: remaining)
            case .onYourMarks:
                cueContent(title: String(localized: "phase_on_your_marks"), icon: "figure.run", color: .blue)
            case .set:
                cueContent(title: String(localized: "phase_set"), icon: "bolt.fill", color: .orange)
            case .running:
                runningContent
            case .finished:
                idleStartButtonOnly
            case .failed(let message):
                errorContent(message: message)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
    }

    private var idleContent: some View {
        VStack(spacing: 16) {
            Text(String(format: String(localized: "subtitle_ready_to_measure"), Int(viewModel.settings.targetDistanceMeters)))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button {
                viewModel.startSprintFlow()
            } label: {
                VStack(spacing: 6) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 38))
                    Text(String(localized: "button_start_sprint"))
                        .font(.title2.weight(.bold))
                }
                .foregroundStyle(.white)
                .frame(width: 190, height: 190)
                .background(
                    LinearGradient(colors: [.orange, .red], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: Circle()
                )
                .shadow(color: .orange.opacity(0.35), radius: 12, y: 6)
            }
            .accessibilityLabel(String(localized: "button_start_sprint"))

            Text(String(format: String(localized: "hint_pocket_countdown"), viewModel.settings.pocketCountdownSeconds))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var idleStartButtonOnly: some View {
        Button {
            viewModel.resetToIdle()
            viewModel.startSprintFlow()
        } label: {
            Label(String(localized: "button_run_again"), systemImage: "arrow.clockwise")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
        }
        .buttonStyle(.borderedProminent)
    }

    private func countdownContent(remaining: Int) -> some View {
        VStack(spacing: 14) {
            Text(String(localized: "phase_put_in_pocket"))
                .font(.headline)
            Text("\(remaining)")
                .font(.system(size: 72, weight: .black, design: .rounded))
                .foregroundStyle(.orange)
                .contentTransition(.numericText())
            cancelButton
        }
    }

    private func cueContent(title: String, icon: String, color: Color) -> some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 48))
                .foregroundStyle(color)
            Text(title)
                .font(.largeTitle.weight(.bold))
            cancelButton
        }
    }

    private var runningContent: some View {
        VStack(spacing: 16) {
            Text(String(localized: "phase_running"))
                .font(.headline)
                .foregroundStyle(.green)

            Text(SprintAnalyzer.formatDuration(viewModel.elapsedTime, longFormat: viewModel.settings.targetDistanceMeters >= 800))
                .font(.system(size: 50, weight: .black, design: .monospaced))

            let progress = min(1.0, viewModel.currentDistanceMeters / max(1.0, viewModel.settings.targetDistanceMeters))
            ProgressView(value: progress)
                .tint(.orange)

            if !viewModel.tracker.routePoints.isEmpty {
                Map {
                    MapPolyline(coordinates: viewModel.tracker.routePoints.map(\.coordinate))
                        .stroke(.orange, lineWidth: 4)
                    if let first = viewModel.tracker.routePoints.first {
                        Marker(String(localized: "map_marker_start"), coordinate: first.coordinate)
                            .tint(.green)
                    }
                    if let last = viewModel.tracker.routePoints.last, viewModel.tracker.routePoints.count > 1 {
                        Marker(String(localized: "map_marker_current"), coordinate: last.coordinate)
                            .tint(.orange)
                    }
                }
                .frame(height: 170)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            HStack {
                VStack(alignment: .leading) {
                    Text(String(localized: "label_distance"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(String(format: "%.1f / %d m", viewModel.currentDistanceMeters, Int(viewModel.settings.targetDistanceMeters)))
                        .font(.headline.monospacedDigit())
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text(String(localized: "label_current_speed"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(viewModel.settings.formatSpeed(viewModel.currentSpeedMps))
                        .font(.headline.monospacedDigit())
                }
            }

            HStack(spacing: 12) {
                Button(role: .cancel) {
                    viewModel.cancelSprint()
                } label: {
                    Text(String(localized: "button_cancel"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.bordered)

                Button {
                    viewModel.manualFinish()
                } label: {
                    Text(String(localized: "button_manual_goal"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func errorContent(message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.largeTitle)
                .foregroundStyle(.red)
            Text(message)
                .font(.subheadline)
                .multilineTextAlignment(.center)
            Button(String(localized: "button_ok")) {
                viewModel.resetToIdle()
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var cancelButton: some View {
        Button(role: .cancel) {
            viewModel.cancelSprint()
        } label: {
            Text(String(localized: "button_cancel"))
                .padding(.horizontal, 24)
                .padding(.vertical, 8)
        }
        .buttonStyle(.bordered)
    }

    // MARK: - Finished Summary Card

    private func finishedSummaryCard(run: SprintRun) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(String(localized: "label_goal_result"), systemImage: "flag.checkered")
                    .font(.headline)
                    .foregroundStyle(.orange)
                Spacer()
                if run.isSimulated {
                    Text(String(localized: "badge_demo"))
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.purple.opacity(0.15), in: Capsule())
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(SprintAnalyzer.formatDuration(run.analysis.totalTime, longFormat: run.isLongDistance))
                    .font(.system(size: 46, weight: .black, design: .rounded))
                if !run.isLongDistance && run.analysis.totalTime < 60 {
                    Text(String(localized: "unit_seconds"))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 16) {
                if run.isLongDistance {
                    metricPill(
                        title: String(localized: "metric_average_pace"),
                        value: SprintAnalyzer.formatPacePerKm(speedMps: run.analysis.averageSpeedMps)
                    )
                } else {
                    metricPill(
                        title: String(localized: "metric_initial_speed"),
                        value: viewModel.settings.formatSpeed(run.analysis.initialSpeedMps)
                    )
                }
                metricPill(
                    title: String(localized: "metric_max_speed"),
                    value: viewModel.settings.formatSpeed(run.analysis.maxSpeedMps)
                )
                metricPill(
                    title: String(localized: "metric_average_speed"),
                    value: viewModel.settings.formatSpeed(run.analysis.averageSpeedMps)
                )
            }

            if !run.routePoints.isEmpty {
                Button {
                    MapLinkHelper.openInAppleMaps(
                        routePoints: run.routePoints,
                        startName: String(localized: "map_marker_start"),
                        finishName: String(localized: "map_marker_goal")
                    )
                } label: {
                    Label(String(localized: "button_open_in_apple_maps"), systemImage: "map.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
            }

            Button {
                selectedRunForAnalysis = run
            } label: {
                Label(String(localized: "button_view_detailed_analysis"), systemImage: "chart.line.uptrend.xyaxis")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(18)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
    }

    private func metricPill(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Custom Distance Sheet

    private var customDistanceSheet: some View {
        NavigationStack {
            Form {
                Section(header: Text(String(localized: "label_custom_distance_header"))) {
                    TextField("50", text: $customDistanceText)
                        .keyboardType(.numberPad)
                }
                Section {
                    Text(String(localized: "hint_custom_distance_range"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(String(localized: "title_custom_distance"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "button_cancel")) {
                        showCustomDistanceSheet = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "button_save")) {
                        if let val = Double(customDistanceText), val >= 10, val <= 42195 {
                            viewModel.settings.targetDistanceMeters = val
                            viewModel.settings.selectedCategory = val >= 800 ? .longDistance : .sprint
                        }
                        showCustomDistanceSheet = false
                    }
                }
            }
        }
    }
}
