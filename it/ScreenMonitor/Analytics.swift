import Foundation

// Names describe the actual Analytics event, including actions that can occur
// on more than one screen. A user may appear in several rows.
enum UsageEvent: String, CaseIterable, Sendable {
    case quiz = "learning_set_start"
    case home = "daily_learning_card_view"
    case weakness = "course_home_view"
    case completed = "learning_set_complete"
    case onboarding = "onboarding_start"
    case diagnostic = "diagnostic_start"
    case review = "review_preview_complete"
    case premium = "paywall_view"
    case videos = "learning_video_library_open"
    case topic = "learning_video_topic_open"
    case playback = "learning_video_start"
    case watched = "learning_video_complete"
    case practice = "learning_video_practice_open"
    case course = "course_session_start"

    var label: (name: String, icon: String) {
        switch self {
        case .quiz: return ("クイズ開始（ストーリー含む）", "pencil.and.list.clipboard")
        case .home: return ("ホームの学習カード表示", "house.fill")
        case .weakness: return ("苦手克服の一覧表示", "target")
        case .completed: return ("クイズ完了", "checkmark.seal.fill")
        case .onboarding: return ("初回の案内表示", "hand.wave.fill")
        case .diagnostic: return ("初回の3問を開始", "checklist")
        case .review: return ("復習のお試しを完了", "arrow.counterclockwise")
        case .premium: return ("プレミアムの案内表示", "crown.fill")
        case .videos: return ("動画一覧を開く", "rectangle.stack.badge.play.fill")
        case .topic: return ("動画の詳細を開く", "play.rectangle.on.rectangle.fill")
        case .playback: return ("動画の再生開始", "play.rectangle.fill")
        case .watched: return ("動画の再生完了", "checkmark.circle.fill")
        case .practice: return ("動画の確認問題を開く", "list.bullet.clipboard.fill")
        case .course: return ("テーマ別の練習・確認を開始", "square.and.pencil")
        }
    }
}

enum UsageSource: String, CaseIterable, Sendable {
    case analytics = "画面と操作の実績"
    case modes = "モード別"
    case basics = "基礎から学ぶ"
    case presence = "画面別"
}

struct AnalyticsReport: Decodable {
    struct Field: Decodable { let value: String }
    struct Row: Decodable {
        let dimensionValues: [Field]
        let metricValues: [Field]
        func users() throws -> Int {
            guard let value = metricValues.first?.value, let count = Int(value), count >= 0
            else { throw MonitorFailure.invalidData }
            return count
        }
    }
    let kind: String?
    let rows: [Row]?
    let totals: [Row]?
    let rowCount: Int?

    static func request(for period: ActivityPeriod) throws -> URLRequest {
        let url = URL(string: "https://analyticsdata.googleapis.com/v1beta/properties/407170075:runReport")!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("itquiz-9b027", forHTTPHeaderField: "x-goog-user-project")
        // Keep all events in the denominator. TOTAL is provided by GA4 for
        // the entire iOS stream and is not the sum of the per-event users.
        let body: [String: Any] = [
            "dateRanges": [["startDate": period == .today ? "today" : "\(period.days - 1)daysAgo", "endDate": "today"]],
            "dimensionFilter": ["filter": ["fieldName": "streamId", "stringFilter": ["matchType": "EXACT", "value": "6109181726"]]],
            "dimensions": [["name": "eventName"]], "metrics": [["name": "totalUsers"]],
            "metricAggregations": ["TOTAL"]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    func counts() throws -> (total: Int, rows: [ScreenRow]) {
        if kind == "analyticsData#runReport", (rowCount ?? 0) == 0, rows == nil, totals == nil {
            return (0, [])
        }
        guard let aggregate = totals?.first, (rowCount ?? 0) == (rows?.count ?? 0) else {
            throw MonitorFailure.invalidData
        }
        let total = try aggregate.users()
        var result: [ScreenRow] = []
        for row in rows ?? [] {
            guard let key = row.dimensionValues.first?.value, let event = UsageEvent(rawValue: key) else { continue }
            let count = try row.users()
            guard count <= total else { throw MonitorFailure.invalidData }
            result.append(ScreenRow(screen: nil, count: count, event: event))
        }
        return (total, result.sorted { $0.count > $1.count })
    }
}
