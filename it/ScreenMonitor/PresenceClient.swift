import Foundation

enum MonitorFailure: LocalizedError {
    case missingCLI, signedOut, denied, unavailable, invalidData, analyticsLogin, analyticsUnavailable

    var errorDescription: String? {
        switch self {
        case .analyticsLogin: return "Google Analyticsに接続できません。読み取り権限のあるアカウントの認証を確認してください。"
        case .analyticsUnavailable: return "Google Analyticsから利用実績を取得できませんでした。"
        case .missingCLI: return "このMacにGoogle Cloud CLIが見つかりません。"
        case .signedOut: return "Google Cloudに接続できません。ターミナルで gcloud auth login を実行してください。"
        case .denied: return "このGoogleアカウントには利用状況を読み取る権限がありません。"
        case .unavailable: return "Firebaseに接続できません。ネットワークを確認してください。"
        case .invalidData: return "利用状況を読み取れませんでした。"
        }
    }
}

/// The dashboard uses the Mac's existing Google Cloud login. Only aggregate
/// counts leave this actor. Neither session data nor credentials go to disk.
actor PresenceClient {
    private let session: URLSession
    private var tokens: [UsageSource: (value: String, expires: Date)] = [:]

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 15
        session = URLSession(configuration: config)
    }

    func snapshot(period: ActivityPeriod = .live, source: UsageSource = .presence) async throws -> ActivitySnapshot {
        let source: UsageSource = period == .live ? .presence : source
        let login: UsageSource = source == .analytics ? .analytics : .presence
        for attempt in 0...1 {
            try Task.checkCancellation()
            let path = period == .live ? "/active.json" : "/screenAudienceV1/summary.json"
            let endpoint = URL(string: QuestPresence.databaseURL + path)!
            var request = source == .analytics ? try AnalyticsReport.request(for: period)
                : URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData)
            request.setValue("Bearer " + (try accessToken(for: login)), forHTTPHeaderField: "Authorization")
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw MonitorFailure.unavailable }
            if http.statusCode == 401 || http.statusCode == 403 {
                tokens[login] = nil
                if attempt == 0 { continue }
                throw source == .analytics ? MonitorFailure.analyticsLogin : MonitorFailure.denied
            }
            guard http.statusCode == 200 else {
                throw source == .analytics ? MonitorFailure.analyticsUnavailable : MonitorFailure.unavailable
            }
            let format = DateFormatter()
            format.locale = Locale(identifier: "en_US_POSIX")
            format.timeZone = TimeZone(secondsFromGMT: 0)
            format.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
            guard let header = http.value(forHTTPHeaderField: "Date"),
                  let time = format.date(from: header),
                  let snapshot = try? ActivitySnapshot(data: data, serverTime: time, period: period, source: source)
            else { throw MonitorFailure.invalidData }
            return snapshot
        }
        throw source == .analytics ? MonitorFailure.analyticsLogin : MonitorFailure.denied
    }

    private func accessToken(for source: UsageSource) throws -> String {
        if let token = tokens[source], token.expires > Date() { return token.value }
        let candidates = ["/opt/homebrew/bin/gcloud", "/usr/local/bin/gcloud"]
        guard let cli = candidates.first(where: FileManager.default.isExecutableFile) else {
            throw MonitorFailure.missingCLI
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: cli)
        process.arguments = source == .analytics
            ? ["auth", "application-default", "print-access-token", "--quiet"]
            : ["auth", "print-access-token", "--quiet"]
        process.environment = [
            "HOME": NSHomeDirectory(), "PATH": "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin",
            "CLOUDSDK_CORE_DISABLE_PROMPTS": "1", "CLOUDSDK_COMPONENT_MANAGER_DISABLE_UPDATE_CHECK": "1"
        ]
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let output = Pipe()
        process.standardOutput = output
        do { try process.run() } catch { throw MonitorFailure.missingCLI }
        DispatchQueue.global().asyncAfter(deadline: .now() + 20) {
            if process.isRunning { process.terminate() }
        }
        process.waitUntilExit()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        guard process.terminationStatus == 0,
              let value = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else { throw source == .analytics ? MonitorFailure.analyticsLogin : MonitorFailure.signedOut }
        tokens[source] = (value, Date().addingTimeInterval(2400))
        return value
    }
}
