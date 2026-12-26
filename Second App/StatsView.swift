//
//  StatsView.swift
//  Second App
//
//  Sheet showing lifetime totals (accumulated over every recorded round, never
//  trimmed) and the most recent rounds from the stored history window.
//

import SwiftUI

struct StatsView: View {
    let summary: GameLogic.StatsSummary
    let modeSummaries: [GameMode: GameLogic.StatsSummary]
    let rounds: [RoundRecord]
    let onClear: () -> Void

    @AppStorage("com.jojeco.SecondApp.statsFilter") private var filterID: String = ""
    @State private var showingClearConfirmation = false
    @Environment(\.dismiss) private var dismiss

    private var filter: GameMode? { GameMode.mode(forID: filterID) }

    private var displayedSummary: GameLogic.StatsSummary {
        guard let filter = filter else { return summary }
        return modeSummaries[filter] ?? .zero
    }

    private var displayedRounds: [RoundRecord] {
        guard let filter = filter else { return rounds }
        return rounds.filter { $0.modeID == filter.rawValue }
    }

    private func isBest(_ round: RoundRecord) -> Bool {
        if case .newBest = round.comparison { return true }
        if case .firstScore = round.comparison { return true }
        return false
    }

    var body: some View {
        NavigationStack {
            List {
                Picker("Filter", selection: Binding(get: { filter }, set: { filterID = $0?.rawValue ?? "" })) {
                    Text("All").tag(GameMode?.none)
                    ForEach(GameMode.allCases) { mode in
                        Text(mode.displayName).tag(Optional(mode))
                    }
                }
                .pickerStyle(.segmented)

                Section("Overview") {
                    LabeledContent("Rounds played", value: "\(displayedSummary.roundsPlayed)")
                    LabeledContent("Total taps", value: "\(displayedSummary.totalTaps)")
                    LabeledContent("Best score", value: "\(displayedSummary.bestScore)")
                    LabeledContent("Average score", value: String(format: "%.1f", displayedSummary.averageScore))
                    LabeledContent("Best taps/sec", value: String(format: "%.1f", displayedSummary.bestTapsPerSecond))
                }

                Section("Recent Rounds") {
                    if displayedRounds.isEmpty {
                        if let filter = filter {
                            Text("No \(filter.displayName) rounds played yet.")
                                .foregroundColor(.secondary)
                        } else {
                            Text("No rounds played yet.")
                                .foregroundColor(.secondary)
                        }
                    } else {
                        ForEach(displayedRounds) { round in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(round.modeDisplayName)
                                        .font(.headline)
                                    Text(round.date.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    if let comparison = round.comparison, let caption = comparison.caption, !isBest(round) {
                                        Text(caption).font(.caption2).foregroundColor(comparison.color).fontWeight(comparison.fontWeight)
                                    }
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    HStack(spacing: 4) {
                                        if isBest(round) {
                                            Image(systemName: "trophy.fill")
                                                .foregroundColor(.orange)
                                                .font(.caption)
                                                .accessibilityLabel("Best")
                                        }
                                        Text("\(round.score)")
                                            .font(.headline)
                                    }
                                    Text(String(format: "%.1f taps/sec", round.tapsPerSecond))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                }

                Section {
                    Button("Clear Stats", role: .destructive) {
                        showingClearConfirmation = true
                    }
                    .disabled(summary == .zero)
                }
            }
            .navigationTitle("Stats")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .alert("Clear all stats?", isPresented: $showingClearConfirmation) {
                Button("Clear Stats", role: .destructive) { onClear() }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("This erases high scores and round history for every mode and ends any round in progress. This can't be undone.")
            }
        }
    }
}
