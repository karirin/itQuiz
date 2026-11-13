import FirebaseAuth
import FirebaseCore
import Foundation

struct LeagueStandings: Decodable {
    private static let minimums = [0, 100, 300, 600, 1_000]

    let lp: Int
    let rank: Int
    let rankMinimum: Int
    let nextRankMinimum: Int?

    init(lp: Int) {
        self.lp = lp
        let rank = Self.rank(for: lp)
        self.rank = rank
        rankMinimum = Self.minimums[rank]
        nextRankMinimum = Self.minimums.indices.contains(rank + 1) ? Self.minimums[rank + 1] : nil
    }

    static func title(for rank: Int) -> String {
        let titles = ["ブロンズ", "シルバー", "ゴールド", "プラチナ", "マスター"]
        return titles.indices.contains(rank) ? titles[rank] : "ランク \(rank + 1)"
    }

    static func rank(for lp: Int) -> Int {
        minimums.lastIndex(where: { $0 <= lp }) ?? 0
    }

    var title: String { Self.title(for: rank) }

    var progress: Double {
        guard let nextRankMinimum else { return 1 }
        return Double(lp - rankMinimum) / Double(nextRankMinimum - rankMinimum)
    }

    var promotionCaption: String {
        guard let nextRankMinimum else { return "最高ランクに到達しています" }
        return "\(Self.title(for: rank + 1))まで あと\(nextRankMinimum - lp) LP"
    }
}

struct LeagueProfile: Decodable {
    let name: String
    let avatarName: String
}

struct LeagueQuizRun: Decodable, Identifiable {
    enum Status: String, Decodable {
        case answering, waiting, won, lost, draw, expired, cancelled
    }

    struct Question: Decodable {
        let prompt: String
        let choices: [String]
    }

    struct Review: Decodable {
        let prompt: String
        let choices: [String]
        let correctAnswerIndex: Int
        let selected: Int
        let explanation: String
    }

    let id: String
    let status: Status
    let expiresAtMillis: Double
    let profile: LeagueProfile
    let opponent: LeagueProfile?
    let result: LeagueQuizResult?
    let defense: Bool
    let review: [Review]
    let canCancel: Bool
    let questions: [Question]
    let usesLearningScore: Bool?

    var expiresAt: Date { Date(timeIntervalSince1970: expiresAtMillis / 1_000) }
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

struct LeagueLeaderboard: Decodable {
    struct Entry: Decodable, Identifiable {
        let id: String
        let position: Int
        let lp: Int
        let name: String
        let avatarName: String?
        let isCurrentUser: Bool
    }

    struct PersonalStanding: Decodable {
        let position: Int
        let lp: Int
    }

    let rows: [Entry]
    let personal: PersonalStanding?
}

struct LeagueLobby: Decodable {
    let standings: LeagueStandings
    let hasCompanion: Bool
    let run: LeagueQuizRun?
    let latest: LeagueHistoryRecord?
    let battle: LeagueBattle?
}

struct LeagueBattle: Decodable, Identifiable {
    enum Status: String, Decodable { case active, won, lost, expired }

    struct Combatant: Decodable {
        let name: String
        let avatarName: String
        let maxHP: Int

        var profile: LeagueProfile { LeagueProfile(name: name, avatarName: avatarName) }
    }

    struct Turn: Decodable {
        let prompt: String
        let choices: [String]
        let correctAnswerIndex: Int
        let selected: Int
        let explanation: String
        let correct: Bool
        let dealt: Int
        let received: Int
    }

    let id: String
    let turn: Int
    let status: Status
    let player: Combatant
    let opponent: Combatant
    let playerHP: Int
    let opponentHP: Int
    let startingRank: Int
    let forfeited: Bool
    let question: LeagueQuizRun.Question?
    let lastTurn: Turn?
    let result: LeagueQuizResult?
}

struct LeagueBattleUpdate: Decodable {
    let standings: LeagueStandings
    let battle: LeagueBattle
}

struct RankedLeagueService {
    private struct Response<Value: Decodable>: Decodable { let result: Value }

    struct Failure: Decodable, LocalizedError {
        let status: String
        let message: String

        var errorDescription: String? {
            switch (status, message) {
            case ("UNAUTHENTICATED", _): return "リーグ戦に参加するにはログインしてください。"
            case (_, "LEAGUE_NOT_OPEN"): return "リーグ戦は現在準備中です。"
            case (_, "SELECT_COMPANION"): return "代表のおともを選んでください。"
            case (_, "NO_LEAGUE_OPPONENT"): return "対戦できる相手が見つかりませんでした。時間をおいてもう一度お試しください。"
            case (_, "MATCH_CHANGED"): return "対戦の状態が変わりました。最新の状態を確認してください。"
            default: return "接続できませんでした。時間をおいてお試しください。"
            }
        }
    }

    private struct ErrorResponse: Decodable { let error: Failure }

    func lobby() async throws -> LeagueLobby {
        try await call(["action": "quizLobby", "supportsHP": true])
    }

    func begin(requestID: UUID) async throws -> LeagueBattleUpdate {
        try await call(["action": "beginBattle", "requestID": requestID.uuidString])
    }

    func answer(_ battle: LeagueBattle, choice: Int) async throws -> LeagueBattleUpdate {
        try await call(["action": "answerBattle", "matchID": battle.id, "turn": battle.turn, "choice": choice])
    }

    func forfeit(_ battle: LeagueBattle) async throws -> LeagueBattleUpdate {
        try await call(["action": "forfeitBattle", "matchID": battle.id, "turn": battle.turn])
    }

    func history(after cursor: String?) async throws -> LeagueHistoryPage {
        var request: [String: Any] = ["action": "quizHistory", "supportsHP": true]
        request["cursor"] = cursor
        return try await call(request)
    }

    func leaderboard() async throws -> LeagueLeaderboard {
        try await call(["action": "quizLeaderboard"])
    }

    private func call<Value: Decodable>(_ body: [String: Any]) async throws -> Value {
        guard let user = Auth.auth().currentUser else {
            throw Failure(status: "UNAUTHENTICATED", message: "")
        }
        guard let project = FirebaseApp.app()?.options.projectID,
              let url = URL(string: "https://us-central1-\(project).cloudfunctions.net/rankedLeagueQuiz") else {
            throw Failure(status: "UNAVAILABLE", message: "")
        }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(try await user.getIDToken())", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["data": body])
        let (data, response) = try await URLSession.shared.data(for: request)
        try Task.checkCancellation()
        guard Auth.auth().currentUser?.uid == user.uid else { throw CancellationError() }
        let decoder = JSONDecoder()
        if let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
           let payload = try? decoder.decode(Response<Value>.self, from: data) {
            return payload.result
        }
        throw (try? decoder.decode(ErrorResponse.self, from: data))?.error
            ?? Failure(status: "UNAVAILABLE", message: "")
    }
}
