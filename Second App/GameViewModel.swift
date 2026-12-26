//
//  GameViewModel.swift
//  Second App
//
//  Holds all game state for ContentView so the view itself stays purely
//  presentational. Wraps GameLogic's pure functions with Timer/UserDefaults
//  side effects (via GameStatsStore).
//

import Foundation
import Combine

final class GameViewModel: ObservableObject {
    @Published private(set) var score = 0
    @Published private(set) var timeRemaining = GameMode.classic.duration
    @Published private(set) var gameActive = true
    @Published private(set) var roundStarted = false
    @Published private(set) var isNewHighScore = false
    @Published private(set) var highScore: Int
    @Published private(set) var mode: GameMode = .classic
    @Published private(set) var summary: GameLogic.StatsSummary
    @Published private(set) var modeSummaries: [GameMode: GameLogic.StatsSummary]
    @Published private(set) var recentRounds: [RoundRecord]
    @Published private(set) var scoreComparison: GameLogic.ScoreComparison? = nil

    private var timer: Timer?
    private let store: GameStatsStore

    init(defaults: UserDefaults = .standard) {
        let store = GameStatsStore(defaults: defaults)
        self.store = store
        // Reopen in whatever mode the player last picked; an unset or
        // corrupt stored value falls back to Classic via `lastSelectedMode`
        // returning nil.
        let initialMode = store.lastSelectedMode ?? .classic
        self.highScore = store.highScore(for: initialMode)
        self.summary = GameLogic.summarize(totals: store.archive.lifetime ?? .empty)
        self.modeSummaries = GameViewModel.computeModeSummaries(from: store)
        self.recentRounds = store.rounds(for: nil)
        // Override the declared Classic defaults with the restored mode.
        self.mode = initialMode
        self.timeRemaining = initialMode.duration
    }

    private static func computeModeSummaries(from store: GameStatsStore) -> [GameMode: GameLogic.StatsSummary] {
        Dictionary(uniqueKeysWithValues: GameMode.allCases.map { ($0, GameLogic.summarize(totals: store.lifetime(for: $0))) })
    }

    /// The first tap of a round arms the countdown timer (and counts as the
    /// round's first point); every tap after that just scores. This keeps a
    /// player from losing seconds of a short mode (e.g. the 10s Sprint) to
    /// the time between the screen appearing and their first tap.
    func tap() {
        guard gameActive else { return }
        score += 1
        if !roundStarted {
            roundStarted = true
            start()
        }
    }

    /// Re-arms the round timer only when a round is genuinely live and has
    /// actually been started by a tap. Without the `gameActive` guard, a
    /// stale re-appear (e.g. returning from the Stats sheet after a round
    /// already ended) would flip `gameActive` back on with the finished
    /// `score` still populated, letting the player tap for up to another
    /// second and then record a second, inflated round off the same score.
    /// `gameActive` is cleared only once `tick()` has recorded the round, so
    /// it is exactly the right thing to gate on; `reset()` restores
    /// `gameActive` to `true` and clears `roundStarted` without calling this
    /// directly, so a fresh round stays unarmed until the next tap.
    /// The `roundStarted` guard is what keeps a fresh launch, a reset, or a
    /// mode switch sitting frozen at full duration instead of silently
    /// starting to count down before the player has tapped anything — it's
    /// only flipped on by `tap()`, never by `start()` itself, so reappearing
    /// in the "ready" (not yet tapped) state stays frozen too.
    func start() {
        guard gameActive, roundStarted else { return }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    /// Switches mode. The round in progress is abandoned: nothing is recorded
    /// and no high score is written.
    func select(mode newMode: GameMode) {
        guard newMode != mode else { return }
        stop()
        mode = newMode
        store.saveLastSelectedMode(newMode)
        highScore = store.highScore(for: newMode)
        reset()
    }

    private func tick() {
        guard gameActive else { return }
        if timeRemaining > 0 {
            timeRemaining -= 1
        }
        guard timeRemaining <= 0 else { return }
        timer?.invalidate()
        timer = nil
        let previousHighScore = store.highScore(for: mode)
        let round = RoundRecord(modeID: mode.rawValue, score: score, duration: mode.duration, date: Date(), previousBest: previousHighScore)
        let outcome = store.record(round: round, mode: mode)
        isNewHighScore = outcome.isNewHighScore
        scoreComparison = round.comparison
        refreshStats()
        gameActive = false
    }

    private func refreshStats() {
        highScore = store.highScore(for: mode)
        summary = GameLogic.summarize(totals: store.archive.lifetime ?? .empty)
        modeSummaries = GameViewModel.computeModeSummaries(from: store)
        recentRounds = store.rounds(for: nil)
    }

    /// `reset()` abandons any live round, as `select(mode:)` does, so its
    /// timer can't record into the cleared history; it also dismisses a Game
    /// Over screen that would show a stale comparison.
    func clearStats() {
        store.clear()
        refreshStats()
        reset()
    }

    func reset() {
        stop()
        score = 0
        timeRemaining = mode.duration
        isNewHighScore = false
        scoreComparison = nil
        gameActive = true
        roundStarted = false
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    deinit {
        stop()
    }
}
