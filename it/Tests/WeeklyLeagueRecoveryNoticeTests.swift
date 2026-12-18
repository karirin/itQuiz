import Foundation

@main
struct WeeklyLeagueRecoveryNoticeTests {
    @MainActor
    static func main() async throws {
        let suite = "weeklyLeagueNoticeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let uncredited = try await WeeklyLeagueRecoveryNotice.load(for: "uncredited", defaults: defaults) { _ in nil }
        let malformed = try await WeeklyLeagueRecoveryNotice.load(for: "malformed", defaults: defaults) { _ in 49 }
        precondition(uncredited == nil && malformed == nil)

        let readCoins: (String) -> Int? = { ["first": 300, "second": 50][$0] }
        let notice = try await WeeklyLeagueRecoveryNotice.load(for: "first", defaults: defaults, readCoins: readCoins)!
        precondition(notice.userID == "first" && notice.coins == 300)

        enum Unavailable: Error { case server }
        var installationToken: String?
        do {
            _ = try await notice.reservePresentation(defaults: defaults) { uid, token in
                precondition(uid == "first" && UUID(uuidString: token) != nil)
                installationToken = token
                throw Unavailable.server
            }
            preconditionFailure("Do not present without server authorization")
        } catch Unavailable.server {}

        let reopened = UserDefaults(suiteName: suite)!
        let retried = try await notice.reservePresentation(defaults: reopened) { _, token in
            precondition(token == installationToken)
        }
        precondition(retried)
        notice.markRead(defaults: reopened)

        let relaunched = UserDefaults(suiteName: suite)!
        let repeated = try await WeeklyLeagueRecoveryNotice.load(for: "first", defaults: relaunched) { _ in
            preconditionFailure("An already displayed notice should not be fetched again")
        }
        let stale = try await notice.reservePresentation(defaults: relaunched) { _, _ in
            preconditionFailure("An already displayed notice should not reserve again")
        }
        let second = try await WeeklyLeagueRecoveryNotice.load(for: "second", defaults: relaunched, readCoins: readCoins)
        precondition(repeated == nil && !stale && second?.coins == 50)
        print("WeeklyLeagueRecoveryNoticeTests passed")
    }
}
