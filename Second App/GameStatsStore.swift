//
//  GameStatsStore.swift
//  Second App
//
//  Persists per-mode high scores and a newest-first round history as a single
//  Codable archive in UserDefaults. UserDefaults is injectable so the store can
//  be tested against a throwaway suite.
//

import Foundation

struct StatsArchive: Codable, Equatable {
    var version: Int
    var highScores: [String: Int]
    var rounds: [RoundRecord]
    // Optional with a default: synthesized Decodable uses decodeIfPresent, so
    // pre-existing v1 JSON blobs (no "lifetime" key) decode cleanly instead of
    // throwing keyNotFound. Do not make this non-optional.
    var lifetime: LifetimeTotals? = nil
    // Same reasoning as `lifetime` above: optional with a nil default so
    // archives saved before per-mode totals existed still decode cleanly.
    // Do not make this non-optional.
    var lifetimeByMode: [String: LifetimeTotals]? = nil

    static let empty = StatsArchive(version: 1, highScores: [:], rounds: [])
}

final class GameStatsStore {
    static let archiveKey = "com.jojeco.SecondApp.stats.v1"
    static let lastModeKey = "com.jojeco.SecondApp.lastMode"

    private let defaults: UserDefaults
    private(set) var archive: StatsArchive

    /// The last mode the player explicitly selected, so the app can reopen
    /// in it. Separate from `StatsArchive` — this is UI preference, not
    /// stats, and doesn't touch the archive's schema. A corrupt/unknown
    /// stored value (or none at all) decodes to `nil` rather than crashing.
    var lastSelectedMode: GameMode? {
        guard let id = defaults.string(forKey: GameStatsStore.lastModeKey) else { return nil }
        return GameMode.mode(forID: id)
    }

    func saveLastSelectedMode(_ mode: GameMode) {
        defaults.set(mode.rawValue, forKey: GameStatsStore.lastModeKey)
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        var loaded = StatsArchive.empty
        if let data = defaults.data(forKey: GameStatsStore.archiveKey),
           let decoded = try? JSONDecoder().decode(StatsArchive.self, from: data) {
            loaded = decoded
        }

        // Migrate the pre-modes single high score into Classic.
        let legacy = defaults.integer(forKey: GameLogic.highScoreKey)
        loaded.highScores["classic"] = max(loaded.highScores["classic"] ?? 0, legacy)
        loaded = GameLogic.migrated(archive: loaded, legacyHighScore: legacy)
        loaded = GameLogic.migratedPerMode(archive: loaded)
        self.archive = loaded
    }

    func highScore(for mode: GameMode) -> Int {
        return archive.highScores[mode.rawValue] ?? 0
    }

    func lifetime(for mode: GameMode) -> LifetimeTotals {
        return archive.lifetimeByMode?[mode.rawValue] ?? .empty
    }

    /// Newest-first. Pass nil for every mode.
    func rounds(for mode: GameMode?) -> [RoundRecord] {
        guard let mode = mode else { return archive.rounds }
        return archive.rounds.filter { $0.modeID == mode.rawValue }
    }

    @discardableResult
    func record(round: RoundRecord, mode: GameMode) -> GameLogic.RoundOutcome {
        let outcome = GameLogic.resolveRound(score: round.score, previousHighScore: highScore(for: mode))
        archive.highScores[mode.rawValue] = outcome.highScore
        // Deliberate decision: a zero-tap round counts toward nothing — not
        // the stored history, not the lifetime totals. The high-score update
        // above still runs unconditionally, but a score of 0 can never beat
        // an existing high score, so this can't manufacture a spurious one.
        if GameLogic.shouldRecord(round: round) {
            archive.rounds.insert(round, at: 0)
            archive.rounds = GameLogic.trimmed(rounds: archive.rounds)
            archive.lifetime = GameLogic.accumulate(totals: archive.lifetime ?? .empty, round: round)
            var byMode = archive.lifetimeByMode ?? [:]
            byMode[mode.rawValue] = GameLogic.accumulate(totals: byMode[mode.rawValue] ?? .empty, round: round)
            archive.lifetimeByMode = byMode
        }
        persist()
        if mode == .classic {
            // Keep the legacy key in sync for anything still reading it.
            defaults.set(outcome.highScore, forKey: GameLogic.highScoreKey)
        }
        return outcome
    }

    /// Wipes every stat back to a fresh install. The legacy key must go too,
    /// otherwise `init` migrates the old Classic score back in on next launch.
    /// `lastModeKey` is kept because it is a UI preference, not a stat.
    /// Doesn't call `persist()`: it returns silently on encode failure, which
    /// would leave the old data on disk. Removing the keys is enough.
    func clear() {
        defaults.removeObject(forKey: GameStatsStore.archiveKey)
        defaults.removeObject(forKey: GameLogic.highScoreKey)
        archive = GameLogic.migratedPerMode(archive: GameLogic.migrated(archive: .empty, legacyHighScore: 0))
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(archive) else { return }
        defaults.set(data, forKey: GameStatsStore.archiveKey)
    }
}
