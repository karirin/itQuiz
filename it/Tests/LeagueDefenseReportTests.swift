import Foundation

@main
struct LeagueDefenseReportTests {
    static func row(_ id: String, time: Double, defense: Bool = true,
                    outcome: LeagueQuizResult.Outcome = .won, delta: Int = 3) -> LeagueHistoryRecord {
        LeagueHistoryRecord(id: id, result: LeagueQuizResult(outcome: outcome,
            correct: nil, opponentCorrect: nil, lpBefore: 20, lpAfter: 20 + delta,
            remainingHP: nil, opponentRemainingHP: nil),
            opponent: LeagueProfile(name: "相手", avatarName: "ライム"), defense: defense,
            finishedAtMillis: time, usesLearningScore: false)
    }

    @MainActor
    static func main() async throws {
        let suite = "LeagueDefenseReportTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let empty = try await LeagueDefenseReport.load(for: "empty", defaults: defaults) { _ in
            LeagueHistoryPage(rows: [], nextCursor: nil)
        }
        precondition(empty == nil)

        let attack = row("attack", time: 5_000, defense: false, delta: 20)
        let won = row("won", time: 4_000)
        let lost = row("lost", time: 3_000, outcome: .lost, delta: -2)
        let draw = row("draw", time: 2_000, outcome: .draw, delta: 0)
        var cursors: [String?] = []
        let loader: (String?) async throws -> LeagueHistoryPage = { cursor in
            cursors.append(cursor)
            if cursor == nil { return LeagueHistoryPage(rows: [attack, won], nextCursor: "page2") }
            precondition(cursor == "page2")
            return LeagueHistoryPage(rows: [won, lost, draw], nextCursor: nil)
        }
        let report = try await LeagueDefenseReport.load(for: "alice", defaults: defaults, loadPage: loader)!
        precondition(report.rows.map(\.id) == ["won", "lost", "draw"])
        precondition(cursors.count == 2 && report.wins == 1 && report.losses == 1 && report.draws == 1)
        precondition(report.lpChange == 1 && report.lpLabel == "+1" && report.score == "1勝 1敗 1分")
        precondition(report.isUnread(defaults: defaults))
        precondition(LeagueDefenseReport.readCheckpoint(for: "alice", defaults: defaults).finishedAtMillis == 0)

        // Dismissing without acknowledging must survive a relaunch.
        let relaunched = UserDefaults(suiteName: suite)!
        let deferred = try await LeagueDefenseReport.load(for: "alice", defaults: relaunched, loadPage: loader)!
        precondition(deferred.id == report.id)
        report.markRead(defaults: relaunched)
        precondition(!report.isUnread(defaults: defaults))
        precondition(LeagueDefenseReport.readCheckpoint(for: "bob", defaults: defaults).finishedAtMillis == 0)
        let repeated = try await LeagueDefenseReport.load(for: "alice", defaults: defaults, loadPage: loader)
        precondition(repeated == nil)

        // A result arriving after the fetched snapshot must remain unread, including timestamp ties.
        let sameTimestamp = row("new-at-5000", time: 5_000)
        let tied = try await LeagueDefenseReport.load(for: "alice", defaults: defaults) { _ in
            LeagueHistoryPage(rows: [sameTimestamp, attack, won], nextCursor: "unused")
        }!
        precondition(tied.rows.map(\.id) == [sameTimestamp.id])
        tied.markRead(defaults: defaults)
        report.markRead(defaults: defaults) // An older screen cannot rewind the read cursor.
        precondition(!tied.isUnread(defaults: defaults))
        let newer = row("newer", time: 6_000, outcome: .lost, delta: -10)
        let newest = try await LeagueDefenseReport.load(for: "alice", defaults: defaults) { _ in
            LeagueHistoryPage(rows: [newer, sameTimestamp, attack, won], nextCursor: "unused")
        }!
        precondition(newest.rows.count == 1 && newest.lpChange == -10 && newest.lpLabel == "−10")
        precondition(newest.isUnread(defaults: defaults))

        // A failed later page and a repeated cursor must never mark fetched results as read.
        enum Offline: Error { case unavailable }
        do {
            _ = try await LeagueDefenseReport.load(for: "failure", defaults: defaults) { cursor in
                if cursor != nil { throw Offline.unavailable }
                return LeagueHistoryPage(rows: [won], nextCursor: "more")
            }
            preconditionFailure("Expected failure")
        } catch Offline.unavailable {}
        precondition(LeagueDefenseReport.readCheckpoint(for: "failure", defaults: defaults).finishedAtMillis == 0)
        do {
            _ = try await LeagueDefenseReport.load(for: "repeated-cursor", defaults: defaults) { _ in
                LeagueHistoryPage(rows: [won], nextCursor: "same")
            }
            preconditionFailure("Expected repeated cursor error")
        } catch LeagueDefenseReport.HistoryError.repeatedCursor {}
        precondition(LeagueDefenseReport.readCheckpoint(for: "repeated-cursor", defaults: defaults).finishedAtMillis == 0)

        // Empty defense history advances past attacks without suppressing a later same-time defense.
        let attackOnly = try await LeagueDefenseReport.load(for: "attacks", defaults: defaults) { _ in
            LeagueHistoryPage(rows: [attack], nextCursor: nil)
        }
        precondition(attackOnly == nil)
        let laterDefense = try await LeagueDefenseReport.load(for: "attacks", defaults: defaults) { _ in
            LeagueHistoryPage(rows: [sameTimestamp, attack], nextCursor: nil)
        }
        precondition(laterDefense?.rows.count == 1)

        let cancelled = Task { @MainActor in
            try await LeagueDefenseReport.load(for: "cancelled", defaults: defaults) { _ in
                withUnsafeCurrentTask { $0?.cancel() }
                return LeagueHistoryPage(rows: [attack], nextCursor: nil)
            }
        }
        do { _ = try await cancelled.value; preconditionFailure("Expected cancellation") }
        catch is CancellationError {}
        precondition(LeagueDefenseReport.readCheckpoint(for: "cancelled", defaults: defaults).finishedAtMillis == 0)
        print("LeagueDefenseReportTests passed: pagination, actual LP, draws, unread persistence, account isolation, timestamp ties, failures and cancellation")
    }
}
