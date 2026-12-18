import Foundation

struct WeeklyLeagueRecoveryNotice: Identifiable {
    let userID: String
    let coins: Int

    var id: String { userID }

    private static let installationKey = "weeklyLeagueW46RecoveryNoticeInstallation"

    private static func readKey(for userID: String) -> String {
        "weeklyLeagueW46RecoveryNoticeRead.\(userID)"
    }

    @MainActor
    static func load(
        for userID: String,
        defaults: UserDefaults,
        readCoins: (String) async throws -> Int?
    ) async throws -> Self? {
        guard !defaults.bool(forKey: readKey(for: userID)),
              let coins = try await readCoins(userID), [50, 100, 300, 500].contains(coins),
              !defaults.bool(forKey: readKey(for: userID)) else { return nil }
        return Self(userID: userID, coins: coins)
    }

    @MainActor
    func reservePresentation(
        defaults: UserDefaults,
        reserve: (String, String) async throws -> Void
    ) async throws -> Bool {
        let key = Self.readKey(for: userID)
        guard !defaults.bool(forKey: key) else { return false }
        // Keep the token so an interrupted presentation can be retried on this installation.
        let installation = defaults.string(forKey: Self.installationKey) ?? UUID().uuidString.lowercased()
        defaults.set(installation, forKey: Self.installationKey)
        try await reserve(userID, installation)
        return !defaults.bool(forKey: key)
    }

    func markRead(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: Self.readKey(for: userID))
    }
}
