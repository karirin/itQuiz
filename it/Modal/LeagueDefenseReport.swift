import Foundation

struct LeagueProfile: Decodable {
    let name: String
    let avatarName: String
}

struct LeagueQuizResult: Decodable {
    enum Outcome: String, Decodable {
        case won, lost, draw

        var title: String {
            switch self {
            case .won: return "勝利"
            case .lost: return "敗北"
            case .draw: return "引き分け"
            }
        }
    }

    let outcome: Outcome
    let correct: Int?
    let opponentCorrect: Int?
    let lpBefore: Int
    let lpAfter: Int
    let remainingHP: Int?
    let opponentRemainingHP: Int?

    var lpChange: Int { lpAfter - lpBefore }
}

struct LeagueHistoryRecord: Decodable, Identifiable {
    let id: String
    let result: LeagueQuizResult
    let opponent: LeagueProfile
    let defense: Bool
    let finishedAtMillis: Double
    let usesLearningScore: Bool?

    var finishedAt: Date { Date(timeIntervalSince1970: finishedAtMillis / 1_000) }
}

struct LeagueHistoryPage: Decodable {
    let rows: [LeagueHistoryRecord]
    let nextCursor: String?
}

/// A snapshot of unread defense results. Acknowledging a snapshot never consumes a later result.
struct LeagueDefenseReport: Identifiable {
    let userID: String
    let rows: [LeagueHistoryRecord]
    let checkpoint: Checkpoint

    struct Checkpoint: Codable {
        let finishedAtMillis: Double
        let ids: Set<String>

        func includes(_ row: LeagueHistoryRecord) -> Bool {
            row.finishedAtMillis < finishedAtMillis
                || (row.finishedAtMillis == finishedAtMillis && ids.contains(row.id))
        }
    }

    enum HistoryError: Error { case repeatedCursor }

    var id: String { "\(userID):\(rows.first?.id ?? ""):\(rows.count)" }
    var wins: Int { rows.filter { $0.result.outcome == .won }.count }
    var losses: Int { rows.filter { $0.result.outcome == .lost }.count }
    var draws: Int { rows.filter { $0.result.outcome == .draw }.count }
    var lpChange: Int { rows.reduce(0) { $0 + $1.result.lpChange } }
    var score: String { "\(wins)勝 \(losses)敗" + (draws > 0 ? " \(draws)分" : "") }

    private static func key(_ userID: String) -> String { "leagueDefense.readCheckpoint.v1.\(userID)" }

    static func readCheckpoint(for userID: String, defaults: UserDefaults) -> Checkpoint {
        guard let data = defaults.data(forKey: key(userID)),
              let checkpoint = try? JSONDecoder().decode(Checkpoint.self, from: data),
              checkpoint.finishedAtMillis.isFinite else {
            return Checkpoint(finishedAtMillis: 0, ids: [])
        }
        return checkpoint
    }

    var lpLabel: String { lpChange >= 0 ? "+\(lpChange)" : "−\(abs(lpChange))" }

    func isUnread(defaults: UserDefaults = .standard) -> Bool {
        let read = Self.readCheckpoint(for: userID, defaults: defaults)
        return rows.contains { !read.includes($0) }
    }

    func markRead(defaults: UserDefaults = .standard) {
        Self.save(checkpoint, userID: userID, defaults: defaults)
    }

    private static func save(_ checkpoint: Checkpoint, userID: String, defaults: UserDefaults) {
        let previous = readCheckpoint(for: userID, defaults: defaults)
        guard checkpoint.finishedAtMillis >= previous.finishedAtMillis else { return }
        let next = Checkpoint(finishedAtMillis: checkpoint.finishedAtMillis,
                              ids: checkpoint.ids.union(checkpoint.finishedAtMillis == previous.finishedAtMillis ? previous.ids : []))
        if let data = try? JSONEncoder().encode(next) { defaults.set(data, forKey: key(userID)) }
    }

    @MainActor
    static func load(
        for userID: String,
        defaults: UserDefaults = .standard,
        loadPage: (String?) async throws -> LeagueHistoryPage
    ) async throws -> Self? {
        let read = readCheckpoint(for: userID, defaults: defaults)
        var rows: [LeagueHistoryRecord] = []
        var seenIDs = Set<String>()
        var cursors = Set<String>()
        var cursor: String?
        var newestMillis = read.finishedAtMillis
        var newestIDs = Set<String>()

        repeat {
            let page = try await loadPage(cursor)
            try Task.checkCancellation()
            var reachedReadHistory = false
            for row in page.rows where row.finishedAtMillis.isFinite && row.finishedAtMillis > 0 {
                if row.finishedAtMillis > newestMillis {
                    newestMillis = row.finishedAtMillis
                    newestIDs = [row.id]
                } else if row.finishedAtMillis == newestMillis {
                    newestIDs.insert(row.id)
                }
                if row.finishedAtMillis < read.finishedAtMillis { reachedReadHistory = true }
                if row.defense && !read.includes(row) && seenIDs.insert(row.id).inserted { rows.append(row) }
            }
            cursor = reachedReadHistory ? nil : page.nextCursor
            if let cursor, !cursors.insert(cursor).inserted { throw HistoryError.repeatedCursor }
        } while cursor != nil

        try Task.checkCancellation()
        let snapshot = Checkpoint(finishedAtMillis: newestMillis, ids: newestIDs)
        guard !rows.isEmpty else {
            save(snapshot, userID: userID, defaults: defaults)
            return nil
        }
        return Self(userID: userID, rows: rows, checkpoint: snapshot)
    }
}

