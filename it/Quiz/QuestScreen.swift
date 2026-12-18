import Foundation

/// Only stable destinations cross the network. Never send content, titles or user input.
enum QuestScreen: String, CaseIterable, Sendable {
    case home, menu, onboarding, loginBonus
    case learning, practice, diagnostic, review, results, plan
    case weakness, topics, topicPractice, bookmarks, glossary, term
    case videos, videoTopic, video, shorts, videoPractice
    case dungeon, dungeonBattle, dungeonResult, story, storyBattle
    case league, leagueBattle, leagueResult, ranking, guild, guildBoss, raid, friends
    case companions, catalog, inventory, gacha, titles, missions
    case analysis, settings, backup, account, notifications, privacy, premium
    case basicsAreas, basicsPath, basicsGuide, basicsQuestion
    case basicsBoss, basicsRetry, basicsExplanation, basicsClear
    case basicsGameOver, basicsReview, basicsReviewAnswer, basicsReviewClear
    case basicsTreasure, basicsFlow, basicsFinish, basicsStamina
    case basicsMenu

    var isBasics: Bool { rawValue.hasPrefix("basics") }

    var usesLessonNumber: Bool {
        switch self {
        case .basicsGuide, .basicsQuestion, .basicsBoss, .basicsRetry,
             .basicsExplanation, .basicsClear, .basicsGameOver: return true
        default: return false
        }
    }
}

enum QuestPresence {
    static let databaseURL = "https://itquiz-9b027-presence.firebaseio.com"
    static let heartbeatSeconds = 20
    static let expirySeconds = 60
}

/// A stable screen key plus a bounded public lesson number. No question,
/// answer, progress payload or free-form text crosses the bridge.
struct QuestDestination: Equatable, Sendable {
    let screen: QuestScreen
    let key: String

    init(_ screen: QuestScreen) {
        self.screen = screen
        key = screen.rawValue
    }

    init?(courseKey: String) {
        let fields = courseKey.split(separator: ":", omittingEmptySubsequences: false)
        guard let name = fields.first, let screen = QuestScreen(rawValue: String(name)), screen.isBasics else { return nil }
        if screen.usesLessonNumber {
            guard fields.count == 2, let number = Int(fields[1]), (1...16).contains(number),
                  String(number) == fields[1] else { return nil }
        } else if fields.count != 1 { return nil }
        self.screen = screen
        key = courseKey
    }
}

/// A sheet or a child screen can appear before its parent. Prefer the deepest
/// visible destination, then the most recently presented one at that depth.
struct VisibleQuestScreens {
    private var stack: [(id: UUID, destination: QuestDestination, depth: Int)] = []

    var current: QuestScreen? { destination?.screen }

    var destination: QuestDestination? {
        guard let deepest = stack.map(\.depth).max() else { return nil }
        return stack.last { $0.depth == deepest }?.destination
    }

    mutating func update(_ id: UUID, screen: QuestScreen?, depth: Int) {
        update(id, destination: screen.map(QuestDestination.init), depth: depth)
    }

    mutating func update(_ id: UUID, destination: QuestDestination?, depth: Int) {
        if let index = stack.firstIndex(where: { $0.id == id }) {
            guard let destination else { stack.remove(at: index); return }
            stack[index] = (id, destination, depth)
        } else if let destination {
            stack.append((id, destination, depth))
        }
    }
}
