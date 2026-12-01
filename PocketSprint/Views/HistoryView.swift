import SwiftUI

struct HistoryView: View {
    @ObservedObject var viewModel: SprintViewModel
    @State private var filterDistance: Double? = nil

    private var filteredRuns: [SprintRun] {
        guard let filterDistance else { return viewModel.runs }
        return viewModel.runs.filter { abs($0.targetDistanceMeters - filterDistance) < 0.5 }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                filterBar

                if filteredRuns.isEmpty {
                    ContentUnavailableView(
                        String(localized: "empty_history_title"),
                        systemImage: "figure.run.circle",
                        description: Text(String(localized: "empty_history_description"))
                    )
                } else {
                    List {
                        ForEach(filteredRuns) { run in
                            NavigationLink {
                                AnalysisDetailView(run: run, settings: viewModel.settings)
                            } label: {
                                historyRow(run: run)
                            }
                        }
                        .onDelete(perform: deleteFilteredRuns)
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .safeAreaInset(edge: .bottom) {
                AdBannerView(isProUnlocked: viewModel.isProUnlocked) {
                    viewModel.showPaywall = true
                }
                .background(.ultraThinMaterial)
            }
            .navigationTitle(String(localized: "tab_history"))
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip(title: String(localized: "filter_all"), distance: nil)
                filterChip(title: "50m", distance: 50)
                filterChip(title: "100m", distance: 100)
                filterChip(title: "1km", distance: 1000)
                filterChip(title: "5km", distance: 5000)
                filterChip(title: "10km", distance: 10000)
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
        }
    }

    private func filterChip(title: String, distance: Double?) -> some View {
        let isSelected = filterDistance == distance
        return Button {
            filterDistance = distance
        } label: {
            Text(title)
                .font(.caption.weight(.bold))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(isSelected ? Color.orange : Color(.secondarySystemBackground), in: Capsule())
                .foregroundStyle(isSelected ? .white : .primary)
        }
    }

    private func historyRow(run: SprintRun) -> some View {
        let best = viewModel.personalBestTime(forDistance: run.targetDistanceMeters)
        let isBest = best.map { abs($0 - run.analysis.totalTime) < 0.001 } ?? false

        return HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("\(Int(run.targetDistanceMeters))m")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.15), in: Capsule())
                        .foregroundStyle(.orange)

                    if isBest {
                        Image(systemName: "crown.fill")
                            .font(.caption)
                            .foregroundStyle(.yellow)
                    }

                    if run.isSimulated {
                        Text(String(localized: "badge_demo"))
                            .font(.caption2)
                            .foregroundStyle(.purple)
                    }
                }

                Text(run.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(SprintAnalyzer.formatDuration(run.analysis.totalTime, longFormat: run.isLongDistance))
                    .font(.title3.weight(.bold).monospacedDigit())
                Text(run.isLongDistance
                     ? SprintAnalyzer.formatPacePerKm(speedMps: run.analysis.averageSpeedMps)
                     : viewModel.settings.formatSpeed(run.analysis.maxSpeedMps))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func deleteFilteredRuns(at offsets: IndexSet) {
        let idsToDelete = Set(offsets.map { filteredRuns[$0].id })
        let mainOffsets = IndexSet(
            viewModel.runs.enumerated().compactMap { index, item in
                idsToDelete.contains(item.id) ? index : nil
            }
        )
        viewModel.deleteRuns(at: mainOffsets)
    }
}
