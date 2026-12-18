import Foundation

enum LimeCostume: String, Codable, CaseIterable, Identifiable, Sendable {
    case wizard, ninja, pirate, chef, detective, scientist, artist, musician, gardener, samurai
    case dragon, raincoat, santa, cheer, party, hero, study, space, sleepy, classic

    var id: String { rawValue }
    var title: String {
        switch self {
        case .wizard: return "魔法使い"
        case .ninja: return "忍者"
        case .pirate: return "海賊"
        case .chef: return "シェフ"
        case .detective: return "探偵"
        case .scientist: return "研究者"
        case .artist: return "画家"
        case .musician: return "音楽家"
        case .gardener: return "庭師"
        case .samurai: return "侍"
        case .dragon: return "ドラゴン"
        case .raincoat: return "レインコート"
        case .santa: return "サンタ"
        case .cheer: return "応援団"
        case .party: return "お祝い"
        case .hero: return "勇者"
        case .study: return "読書"
        case .space: return "宇宙飛行士"
        case .sleepy: return "おやすみ"
        case .classic: return "いつものライム"
        }
    }

    var counterStyle: Int { Self.allCases.firstIndex(of: self)! % 10 }
    func artwork(for phase: LimeStreakPhase) -> String {
        "LimeStreak-\(rawValue)-\(phase.artworkPhase)"
    }
}

enum LimeStreakPhase: String, Codable, CaseIterable, Sendable {
    case evening, night, urgent, done, expired, unavailable

    var artworkPhase: String {
        switch self {
        case .expired: return "night"
        case .unavailable: return "evening"
        default: return rawValue
        }
    }

    var expression: String {
        switch self {
        case .evening, .unavailable: return "やさしく手を振るライム"
        case .night, .expired: return "心配そうに手を合わせるライム"
        case .urgent: return "汗をかいて大慌てで走るライム"
        case .done: return "喜んで飛び跳ねるライム"
        }
    }
}

struct LimeStreakSnapshot: Codable, Equatable {
    static let maximumCount = 500
    var ownerID: String?
    var count: Int
    var lastClaimAt: Date?
    var costume: LimeCostume
    var updatedAt: Date

    static var empty: Self {
        .init(ownerID: nil, count: 0, lastClaimAt: nil, costume: .wizard, updatedAt: .distantPast)
    }

    func presentation(at now: Date, calendar: Calendar = .current) -> LimeStreakPresentation {
        let start = calendar.startOfDay(for: now)
        let deadline = calendar.date(byAdding: .day, value: 1, to: start) ?? now
        guard let ownerID, !ownerID.isEmpty else {
            return .init(count: 0, phase: .unavailable, deadline: deadline, costume: costume)
        }
        let boundedCount = min(max(count, 0), Self.maximumCount)
        guard boundedCount > 0, let lastClaimAt, lastClaimAt <= now.addingTimeInterval(300) else {
            return .init(count: 0, phase: .expired, deadline: deadline, costume: costume)
        }
        if calendar.isDate(lastClaimAt, inSameDayAs: now) {
            return .init(count: boundedCount, phase: .done, deadline: deadline, costume: costume)
        }
        let yesterday = calendar.date(byAdding: .day, value: -1, to: start) ?? start
        guard calendar.isDate(lastClaimAt, inSameDayAs: yesterday) else {
            return .init(count: 0, phase: .expired, deadline: deadline, costume: costume)
        }
        let phase: LimeStreakPhase = deadline.timeIntervalSince(now) <= 15 * 60 ? .urgent
            : calendar.component(.hour, from: now) >= 22 ? .night : .evening
        return .init(count: boundedCount, phase: phase, deadline: deadline, costume: costume)
    }

    /// Includes both phase boundaries and midnight; WidgetKit can change the art without the app running.
    func timelineDates(from now: Date, calendar: Calendar = .current) -> [Date] {
        let start = calendar.startOfDay(for: now)
        var dates = [now]
        for offset in 0...2 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
            for (hour, minute) in [(0, 0), (18, 0), (22, 0), (23, 45)] {
                if let date = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day), date > now {
                    dates.append(date)
                }
            }
        }
        return Array(Set(dates)).sorted()
    }
}

struct LimeStreakPresentation: Equatable {
    var count: Int
    var phase: LimeStreakPhase
    var deadline: Date
    var costume: LimeCostume

    var nextCount: Int { min(count + 1, LimeStreakSnapshot.maximumCount) }
    var nudge: String {
        switch phase {
        case .evening: return count < 500 ? "今日も開いて、\(nextCount)日目へ" : "今日の記録もつなごう"
        case .night: return count < 500 ? "今日もつないで、\(nextCount)日目へ" : "500日の積み重ね。今日もつなごう"
        case .urgent: return count < 500 ? "まだ間に合う。\(nextCount)日目へ！" : "まだ間に合う。今日もつなごう！"
        case .done: return "また明日、ライムと。"
        case .expired: return "また今日から、ライムと始めよう"
        case .unavailable: return "アプリを開いて始めよう"
        }
    }
}

enum LimeStreakStorage {
    static let appGroup = "group.Swift-Beginners-app.it.streak"
    static let snapshotKey = "limeStreak.snapshot.v1"
    static let costumeKey = "limeStreak.costume.v1"
    static let enabledKey = "limeStreak.liveActivities.v1"
    static let widgetKind = "LimeStreakWidget"
    static let deepLink = URL(string: "itquest://streak")!

    static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    static func load(from defaults: UserDefaults? = Self.defaults) -> LimeStreakSnapshot {
        guard let data = defaults?.data(forKey: snapshotKey),
              let snapshot = try? JSONDecoder().decode(LimeStreakSnapshot.self, from: data) else { return .empty }
        return snapshot
    }

    static func save(_ snapshot: LimeStreakSnapshot, to defaults: UserDefaults? = Self.defaults) {
        if let data = try? JSONEncoder().encode(snapshot) { defaults?.set(data, forKey: snapshotKey) }
    }

    static func clear(from defaults: UserDefaults? = Self.defaults) {
        defaults?.removeObject(forKey: snapshotKey)
    }
}
