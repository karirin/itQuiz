import Foundation

struct ScreenRow: Identifiable, Equatable {
    let screen: QuestScreen?
    let count: Int

    var event: UsageEvent? = nil

    var id: String { event?.rawValue ?? screen?.rawValue ?? "other" }
    var name: String { event?.label.name ?? screen?.label.name ?? "その他の画面" }
    var icon: String { event?.label.icon ?? screen?.label.icon ?? "rectangle.dashed" }
}

extension QuestScreen {
    var label: (name: String, icon: String) {
        switch self {
        case .basicsAreas: return ("基礎・エリア一覧", "square.grid.2x2.fill")
        case .basicsPath: return ("基礎・レッスン選択", "map.fill")
        case .basicsGuide: return ("基礎・レッスンの説明", "book.fill")
        case .basicsQuestion: return ("基礎・問題演習", "pencil.and.list.clipboard")
        case .basicsBoss: return ("基礎・ボス戦の問題演習", "bolt.fill")
        case .basicsRetry: return ("基礎・解き直し", "arrow.counterclockwise")
        case .basicsExplanation: return ("基礎・解答・解説", "text.book.closed.fill")
        case .basicsClear: return ("基礎・レッスンクリア", "checkmark.seal.fill")
        case .basicsGameOver: return ("基礎・ゲームオーバー", "heart.slash.fill")
        case .basicsReview: return ("基礎・復習問題", "arrow.clockwise")
        case .basicsReviewAnswer: return ("基礎・復習の解答・解説", "book.fill")
        case .basicsReviewClear: return ("基礎・復習完了", "checkmark.circle.fill")
        case .basicsTreasure: return ("基礎・宝箱", "gift.fill")
        case .basicsFlow: return ("基礎・まとめ", "list.bullet.rectangle.fill")
        case .basicsFinish: return ("基礎・全レッスン完了", "flag.checkered")
        case .basicsStamina: return ("基礎・スタミナ", "heart.fill")
        case .basicsMenu: return ("基礎・バトルメニュー", "line.3.horizontal")
        case .home: return ("ホーム", "house.fill")
        case .menu: return ("ホームメニュー", "square.grid.2x2.fill")
        case .onboarding: return ("初回の案内", "hand.wave.fill")
        case .loginBonus: return ("ログインボーナス", "gift.fill")
        case .learning: return ("学習モード", "book.fill")
        case .practice: return ("問題演習", "pencil.and.list.clipboard")
        case .diagnostic: return ("初回の3問", "checklist")
        case .review: return ("間違えた問題の復習", "arrow.counterclockwise")
        case .results: return ("学習結果", "checkmark.seal.fill")
        case .plan: return ("学習計画", "calendar")
        case .weakness: return ("苦手克服", "target")
        case .topics: return ("テーマ別学習", "rectangle.stack.fill")
        case .topicPractice: return ("テーマ別演習", "square.and.pencil")
        case .bookmarks: return ("ブックマークした問題", "bookmark.fill")
        case .glossary: return ("用語集", "character.book.closed.fill")
        case .term: return ("用語の解説", "text.book.closed.fill")
        case .videos: return ("動画一覧", "rectangle.stack.badge.play.fill")
        case .videoTopic: return ("動画の詳細", "play.rectangle.on.rectangle.fill")
        case .video: return ("動画再生", "play.rectangle.fill")
        case .shorts: return ("ショート動画", "play.square.stack.fill")
        case .videoPractice: return ("動画の確認問題", "list.bullet.clipboard.fill")
        case .dungeon: return ("ダンジョン", "mountain.2.fill")
        case .dungeonBattle: return ("ダンジョンのバトル", "bolt.fill")
        case .dungeonResult: return ("ダンジョンの結果", "flag.checkered")
        case .story: return ("ストーリー", "map.fill")
        case .storyBattle: return ("ストーリーのバトル", "bolt.shield.fill")
        case .league: return ("リーグ戦", "shield.fill")
        case .leagueBattle: return ("リーグ戦の対戦中", "person.2.fill")
        case .leagueResult: return ("リーグ戦の結果", "medal.fill")
        case .ranking: return ("ランキング", "trophy.fill")
        case .guild: return ("ギルド", "person.3.fill")
        case .guildBoss: return ("ギルドボス戦", "flame.fill")
        case .raid: return ("ゲリラボス戦", "bolt.circle.fill")
        case .friends: return ("フレンド", "person.2.circle.fill")
        case .companions: return ("おとも一覧", "pawprint.fill")
        case .catalog: return ("図鑑", "square.grid.3x3.fill")
        case .inventory: return ("持ち物", "bag.fill")
        case .gacha: return ("ガチャ", "sparkles")
        case .titles: return ("称号", "rosette")
        case .missions: return ("ミッション", "list.bullet.rectangle.fill")
        case .analysis: return ("学習分析", "chart.bar.fill")
        case .settings: return ("設定", "gearshape.fill")
        case .backup: return ("クラウド保存・復元", "icloud.fill")
        case .account: return ("データの引き継ぎ", "arrow.left.arrow.right")
        case .notifications: return ("通知設定", "bell.fill")
        case .privacy: return ("プライバシーポリシー", "hand.raised.fill")
        case .premium: return ("プレミアムの案内", "crown.fill")
        }
    }
}

enum ActivityPeriod: String, CaseIterable, Sendable {
    case today = "今日", week = "直近7日", month = "直近30日", live = "現在"

    var days: Int {
        switch self {
        case .today: return 1
        case .week: return 7
        case .month: return 30
        case .live: return 0
        }
    }

    var refreshSeconds: Int { self == .live ? 5 : 30 }
}

struct ActivitySnapshot: Equatable, Sendable {
    private struct Session: Decodable {
        let screen: String
        let at: Int64
    }

    let updated: Date
    let rows: [ScreenRow]
    let total: Int
    let period: ActivityPeriod
    let source: UsageSource
    let coverage: String
    private(set) var groups: [String: Int] = [:]

    func screenCount(_ screen: QuestScreen) -> Int {
        rows.first { $0.screen == screen }?.count ?? 0
    }

    var modeRows: [ModeRow] {
        [
            ModeRow("学習モード", .learning, "学習モードの一覧を開いた人", screenCount(.learning)),
            ModeRow("問題演習", .practice, "通常の演習画面を開いた人", screenCount(.practice)),
            ModeRow("ダンジョン", .dungeon, "マップ・バトル・結果", groups["dungeon"] ?? 0),
            ModeRow("リーグ戦", .league, "リーグ画面・対戦・結果", groups["league"] ?? 0),
            ModeRow("ガチャ", .gacha, "ガチャ画面を開いた人", screenCount(.gacha)),
            ModeRow("ストーリーモード", .story, "マップ・バトル", groups["story"] ?? 0),
            ModeRow("基礎から学ぶ", .basicsAreas, "エリア一覧から復習まで", groups["basics"] ?? 0)
        ].sorted { $0.count > $1.count }
    }
    var occupied: Int { rows.filter { $0.count > 0 }.count }

    func matching(search: String, occupiedOnly: Bool) -> [ScreenRow] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return rows.filter {
            (!occupiedOnly || $0.count > 0) && (query.isEmpty || $0.name.localizedStandardContains(query))
        }
    }

    private struct Audience: Decodable {
        let startedAt: Int64
        let days: [String: [String: Int]]?
        let groups: [String: [String: Int]]?
    }

    init(data: Data, serverTime: Date, period: ActivityPeriod = .live, source: UsageSource = .presence) throws {
        self.source = source
        self.period = period
        updated = serverTime
        if source == .analytics {
            let report = try JSONDecoder().decode(AnalyticsReport.self, from: data)
            (total, rows) = try report.counts()
            coverage = "Google Analytics（日本時間）"
            return
        }
        var totals: [QuestScreen?: Int] = [:]
        if period == .live {
            totals = try Self.currentScreens(data, serverTime: serverTime)
            total = totals.values.reduce(0, +)
            coverage = "現在表示中の画面"
        } else {
            // Each bucket contains accounts whose *latest* visit to that screen
            // was on that date. The independent "all" bucket counts app users.
            let audience = try JSONDecoder().decode(Audience?.self, from: data)
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
            let today = calendar.startOfDay(for: serverTime)
            let first = calendar.date(byAdding: .day, value: 1 - period.days, to: today)!
            let format = DateFormatter()
            format.locale = Locale(identifier: "en_US_POSIX")
            format.timeZone = calendar.timeZone
            format.dateFormat = "yyyy-MM-dd"
            var users = 0
            for offset in 0..<period.days {
                let date = calendar.date(byAdding: .day, value: -offset, to: today)!
                let key = format.string(from: date)
                for (name, count) in audience?.groups?[key] ?? [:] {
                    guard count >= 0 else { throw MonitorFailure.invalidData }
                    groups[name, default: 0] += count
                }
                for (name, count) in audience?.days?[key] ?? [:] {
                    guard count >= 0 else { throw MonitorFailure.invalidData }
                    if name == "all" { users += count }
                    else { totals[QuestScreen(rawValue: name), default: 0] += count }
                }
            }
            guard groups.values.allSatisfy({ $0 <= users }), totals.values.allSatisfy({ $0 <= users }) else { throw MonitorFailure.invalidData }
            total = users
            if let audience {
                let started = Date(timeIntervalSince1970: Double(audience.startedAt) / 1000)
                format.dateFormat = started > first ? "M/d HH:mm" : "M/d"
                coverage = format.string(from: max(started, first)) + "から現在まで（日本時間）"
            } else {
                coverage = "最初の利用データを待っています"
            }
        }
        var items = QuestScreen.allCases.map { ScreenRow(screen: $0, count: totals[$0, default: 0]) }
        if let unknown = totals[nil] { items.append(ScreenRow(screen: nil, count: unknown)) }
        rows = items.sorted { $0.count > $1.count }
    }

    private static func currentScreens(_ data: Data, serverTime: Date) throws -> [QuestScreen?: Int] {
        typealias Connections = [String: [String: Session]]
        let users = try JSONDecoder().decode(Connections?.self, from: data) ?? [:]
        let now = Int64(serverTime.timeIntervalSince1970 * 1000)
        let cutoff = now - Int64(QuestPresence.expirySeconds * 1000)
        var totals: [QuestScreen?: Int] = [:]
        for sessions in users.values {
            // HTTP Date has second precision. Break exact ties consistently.
            let mostRecent = sessions.filter { $0.value.at > cutoff && $0.value.at < now + 1000 }
                .max { ($0.value.at, $0.key) < ($1.value.at, $1.key) }
            if let session = mostRecent?.value {
                let screen = QuestDestination(courseKey: session.screen)?.screen ?? QuestScreen(rawValue: session.screen)
                totals[screen, default: 0] += 1
            }
        }
        return totals
    }
}

struct ModeRow: Identifiable {
    let id: String
    let screen: QuestScreen
    let detail: String
    let count: Int

    init(_ name: String, _ screen: QuestScreen, _ detail: String, _ count: Int) {
        id = name
        self.screen = screen
        self.detail = detail
        self.count = count
    }
}
