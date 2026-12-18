//
//  Mission.swift
//  it
//
//  Created by hashimo ryoya on 2025/12/16.
//

import Foundation

enum MissionCategory: String, Codable, CaseIterable {
    case daily = "daily"
    case weekly = "weekly"
    case normal = "normal"

    var displayName: String {
        switch self {
        case .daily: return "デイリー"
        case .weekly: return "ウィークリー"
        case .normal: return "通常"
        }
    }
}

enum MissionType: String, Codable {
    case answer = "answer"                   // 問題を○回解こう
    case correctAnswer = "correctAnswer"     // 正解を○回しよう
    case avatar = "avatar"                   // おともを○体仲間にしよう
    case gacha = "gacha"                     // ガチャを○回引こう
    case level = "level"                     // レベルを○にしよう
    case experience = "experience"           // 経験値を○獲得しよう
    case money = "money"                     // コインを○枚集めよう
    case story = "story"                     // ストーリーやダンジョンのバトルに○回勝利しよう
    case guerrilla = "guerrilla"             // ゲリラに○回参加しよう
    case guerrillaWin = "guerrillaWin"       // ゲリラで○回勝利しよう
    case login = "login"                     // ○日ログインしよう
    case dailyComplete = "dailyComplete"     // デイリーミッションを全クリアしよう
    case dungeonStep = "dungeonStep"         // ダンジョンを○コマ進もう
    case review = "review"                   // 復習で苦手問題を克服しよう
    case quickQuiz
    case reviewCorrect
    case themePractice
    case itPassportCorrect
    case fundamentalCorrect
    case appliedCorrect
    case embeddedCorrect
    case itStrategistCorrect
    case dungeonTravel
    case adventureTreasure
    case adventureChapter
    case leagueBattle
    case leagueWin
    case distinctCompanions
    case companionLevel

    var section: MissionSection {
        switch self {
        case .answer, .correctAnswer, .review, .quickQuiz, .reviewCorrect, .themePractice,
             .itPassportCorrect, .fundamentalCorrect, .appliedCorrect, .embeddedCorrect, .itStrategistCorrect:
            return .learning
        case .story, .dungeonStep, .dungeonTravel, .adventureTreasure, .adventureChapter:
            return .adventure
        case .guerrilla, .guerrillaWin, .leagueBattle, .leagueWin:
            return .competition
        case .avatar, .gacha, .distinctCompanions, .companionLevel:
            return .companions
        case .level, .experience, .money, .login, .dailyComplete:
            return .progress
        }
    }
}

enum MissionSection: String, CaseIterable {
    case basic = "基本ミッション"
    case learning = "学習・復習"
    case adventure = "ダンジョン・ストーリー"
    case competition = "リーグ戦・ゲリラ"
    case companions = "おとも・ガチャ"
    case progress = "プレイヤーの成長"
}

struct Mission: Identifiable, Codable {
    struct Goal: Hashable {
        let category: MissionCategory
        let type: MissionType
        let targetCount: Int

        var identifier: String { "\(category.rawValue)-\(type.rawValue)-\(targetCount)" }
    }

    let id: String
    let type: MissionType
    let category: MissionCategory
    let title: String
    let description: String
    let targetCount: Int
    var currentCount: Int
    let rewardCoin: Int
    let rewardIcon: String
    let rewardItemType: InventoryItemType?
    let rewardItemAmount: Int
    var isCompleted: Bool
    var isClaimed: Bool

    var goal: Goal { Goal(category: category, type: type, targetCount: targetCount) }

    var progressPercentage: Float {
        return min(Float(currentCount) / Float(targetCount), 1.0)
    }

    func configured(with definition: Mission, id: String, progress: Int) -> Mission {
        Mission(
            id: id,
            type: definition.type,
            category: definition.category,
            title: definition.title,
            description: definition.description,
            targetCount: targetCount,
            currentCount: progress,
            rewardCoin: definition.rewardCoin,
            rewardIcon: definition.rewardIcon,
            rewardItemType: definition.rewardItemType,
            rewardItemAmount: definition.rewardItemAmount,
            isCompleted: isCompleted || progress >= targetCount,
            isClaimed: isClaimed
        )
    }

    init(id: String = UUID().uuidString,
         type: MissionType,
         category: MissionCategory = .normal,
         title: String,
         description: String,
         targetCount: Int,
         currentCount: Int = 0,
         rewardCoin: Int,
         rewardIcon: String,
         rewardItemType: InventoryItemType? = nil,
         rewardItemAmount: Int = 0,
         isCompleted: Bool = false,
         isClaimed: Bool = false) {
        self.id = id
        self.type = type
        self.category = category
        self.title = title
        self.description = description
        self.targetCount = targetCount
        self.currentCount = currentCount
        self.rewardCoin = rewardCoin
        self.rewardIcon = rewardIcon
        self.rewardItemType = rewardItemType
        self.rewardItemAmount = rewardItemAmount
        self.isCompleted = isCompleted
        self.isClaimed = isClaimed
    }
}

enum MissionCatalog {
    static let definitions = daily + additionalDaily + weekly + additionalWeekly + normal + variedMissions

    private static let bonusGoals = Set((daily + weekly).map(\.goal))

    static func section(for mission: Mission) -> MissionSection {
        bonusGoals.contains(mission.goal) ? .basic : mission.type.section
    }

    static func bonusProgress(in missions: [Mission], for category: MissionCategory) -> (cleared: Int, total: Int) {
        let goals = bonusGoals.filter { $0.category == category }
        let completed = Set(missions.filter(\.isCompleted).map(\.goal))
        return (goals.intersection(completed).count, goals.count)
    }

    static func periodStart(for category: MissionCategory, containing date: Date, calendar: Calendar) -> Date {
        let component: Calendar.Component = category == .weekly ? .weekOfYear : .day
        return calendar.dateInterval(of: component, for: date)?.start ?? date
    }

    static func missions(for date: Date, calendar: Calendar, merging saved: [Mission]) -> [Mission] {
        MissionCategory.allCases.flatMap { category in
            let periodStart = periodStart(for: category, containing: date, calendar: calendar)
            let periodKey = category == .normal ? "lifetime" : String(Int64(periodStart.timeIntervalSince1970))
            return merge(
                saved.filter { $0.category == category },
                adding: definitions.filter { $0.category == category },
                periodKey: periodKey
            )
        }
    }

    @discardableResult
    static func updateProgress(in missions: inout [Mission], type: MissionType, category: MissionCategory? = nil,
                               value: (Int) -> Int) -> Bool {
        var changed = false
        for index in missions.indices where missions[index].type == type && !missions[index].isCompleted {
            let mission = missions[index]
            guard category == nil || mission.category == category else { continue }
            let progress = min(max(0, value(mission.currentCount)), mission.targetCount)
            guard progress != mission.currentCount else { continue }
            missions[index].currentCount = progress
            missions[index].isCompleted = progress >= mission.targetCount
            changed = true
        }
        return changed
    }

    static func recordEvent(_ id: String, types: [MissionType], occurredAt: Date, now: Date, calendar: Calendar,
                            missions: inout [Mission], countedEvents: inout [MissionCategory: Set<String>]) -> Bool {
        var changed = false
        let distinctTypes = Set(types)
        for category in MissionCategory.allCases {
            guard occurredAt <= now,
                  category == .normal || occurredAt >= periodStart(for: category, containing: now, calendar: calendar),
                  countedEvents[category]?.contains(id) != true else { continue }
            var counted = false
            for type in distinctTypes {
                if updateProgress(in: &missions, type: type, category: category, value: { $0 + 1 }) {
                    counted = true
                }
            }
            if counted {
                countedEvents[category, default: []].insert(id)
                changed = true
            }
        }
        return changed
    }

    /// 引き継げるのは同じ期間、同じ種類で保存されている進捗まで。
    private static func merge(_ saved: [Mission], adding definitions: [Mission], periodKey: String) -> [Mission] {
        let definedGoals = Set(definitions.map(\.goal))
        let savedByType = Dictionary(grouping: saved, by: \.type)
        let savedByGoal = Dictionary(grouping: saved, by: \.goal)

        let configured = definitions.flatMap { definition -> [Mission] in
            if let existing = savedByGoal[definition.goal] {
                return existing.map { $0.configured(with: definition, id: $0.id, progress: $0.currentCount) }
            }
            let progress = savedByType[definition.type]?.map { mission in
                mission.isCompleted ? max(mission.currentCount, mission.targetCount) : mission.currentCount
            }.max() ?? 0
            return [definition.configured(
                with: definition,
                id: "mission-\(definition.goal.identifier)-\(periodKey)",
                progress: min(progress, definition.targetCount)
            )]
        }
        return configured + saved.filter { !definedGoals.contains($0.goal) }
    }

    private static let daily = [
        Mission(type: .answer,
                category: .daily,
                title: "問題を5回解こう",
                description: "今日中に問題を5回解答しましょう",
                targetCount: 5,
                rewardCoin: 50,
                rewardIcon: "ミッション問題"),

        Mission(type: .correctAnswer,
                category: .daily,
                title: "正解を3回しよう",
                description: "今日中に問題に3回正解しましょう",
                targetCount: 3,
                rewardCoin: 30,
                rewardIcon: "ミッション正解"),

        Mission(type: .gacha,
                category: .daily,
                title: "ガチャを1回引こう",
                description: "今日中にガチャを1回引きましょう",
                targetCount: 1,
                rewardCoin: 20,
                rewardIcon: "ミッションガチャ"),
    ]

    private static let additionalDaily = [
        Mission(type: .answer,
                category: .daily,
                title: "問題を10回解こう",
                description: "今日中に問題を10回解答しましょう",
                targetCount: 10,
                rewardCoin: 60,
                rewardIcon: "ミッション問題"),

        Mission(type: .story,
                category: .daily,
                title: "バトルに1回勝利しよう",
                description: "今日中にストーリーかダンジョンのバトルに1回勝利しましょう",
                targetCount: 1,
                rewardCoin: 40,
                rewardIcon: "足場1"),
    ]

    private static let weekly = [
        Mission(type: .answer,
                category: .weekly,
                title: "問題を30回解こう",
                description: "今週中に問題を30回解答しましょう",
                targetCount: 30,
                rewardCoin: 200,
                rewardIcon: "ミッション問題",
                rewardItemType: .staminaPotion,
                rewardItemAmount: 2),

        Mission(type: .correctAnswer,
                category: .weekly,
                title: "正解を15回しよう",
                description: "今週中に問題に15回正解しましょう",
                targetCount: 15,
                rewardCoin: 150,
                rewardIcon: "ミッション正解",
                rewardItemType: .normalGachaTicket,
                rewardItemAmount: 1),

        Mission(type: .guerrilla,
                category: .weekly,
                title: "ゲリラに3回参加しよう",
                description: "今週中にゲリラバトルに3回参加しましょう",
                targetCount: 3,
                rewardCoin: 200,
                rewardIcon: "ミッションゲリラ",
                rewardItemType: .rareGachaTicket,
                rewardItemAmount: 1),

        Mission(type: .dailyComplete,
                category: .weekly,
                title: "デイリーボーナスの条件を3日達成しよう",
                description: "基本のデイリーミッション3件をクリアした日が、今週中に3日になると達成です",
                targetCount: 3,
                rewardCoin: 300,
                rewardIcon: "デイリー全クリア",
                rewardItemType: .mekaGachaTicket,
                rewardItemAmount: 1),
    ]

    private static let additionalWeekly = [
        Mission(type: .answer,
                category: .weekly,
                title: "問題を60回解こう",
                description: "今週中に問題を60回解答しましょう",
                targetCount: 60,
                rewardCoin: 300,
                rewardIcon: "ミッション問題",
                rewardItemType: .staminaPotion,
                rewardItemAmount: 2),

        Mission(type: .correctAnswer,
                category: .weekly,
                title: "正解を35回しよう",
                description: "今週中に問題に35回正解しましょう",
                targetCount: 35,
                rewardCoin: 250,
                rewardIcon: "ミッション正解",
                rewardItemType: .normalGachaTicket,
                rewardItemAmount: 1),

        Mission(type: .story,
                category: .weekly,
                title: "バトルに5回勝利しよう",
                description: "今週中にストーリーやダンジョンのバトルに合計5回勝利しましょう",
                targetCount: 5,
                rewardCoin: 200,
                rewardIcon: "足場1",
                rewardItemType: .staminaPotion,
                rewardItemAmount: 1),
    ]

    private static let variedMissions = [
        // デイリー
        Mission(type: .quickQuiz, category: .daily, title: "今日の3問を解き終えよう",
                description: "学習ホームの「今日の3問」を最後まで解きましょう",
                targetCount: 1, rewardCoin: 30, rewardIcon: "ミッション問題"),
        Mission(type: .reviewCorrect, category: .daily, title: "復習で1問正解しよう",
                description: "苦手克服ホームや資格別の復習問題で、今日1問正解しましょう",
                targetCount: 1, rewardCoin: 30, rewardIcon: "ミッション正解"),
        Mission(type: .itPassportCorrect, category: .daily, title: "ITパスポートで3問正解しよう",
                description: "今日中に学習モードのITパスポートの問題に3問正解しましょう",
                targetCount: 3, rewardCoin: 35, rewardIcon: "ミッション正解"),
        Mission(type: .dungeonTravel, category: .daily, title: "ダンジョンで3コマ進もう",
                description: "今日中にダンジョンを3コマ進みましょう",
                targetCount: 3, rewardCoin: 35, rewardIcon: "足場1"),
        Mission(type: .leagueBattle, category: .daily, title: "リーグ戦を1試合戦い抜こう",
                description: "今日中にリーグ戦を1試合、勝敗が決まるまで戦いましょう",
                targetCount: 1, rewardCoin: 35, rewardIcon: "ミッションゲリラ"),

        // ウィークリー
        Mission(type: .quickQuiz, category: .weekly, title: "今日の3問を3日クリアしよう",
                description: "今週のうち3日、学習ホームの「今日の3問」を最後まで解きましょう",
                targetCount: 3, rewardCoin: 150, rewardIcon: "ミッション問題"),
        Mission(type: .reviewCorrect, category: .weekly, title: "復習で8問正解しよう",
                description: "苦手克服ホームや資格別の復習問題で、今週中に8問正解しましょう",
                targetCount: 8, rewardCoin: 160, rewardIcon: "ミッション正解"),
        Mission(type: .themePractice, category: .weekly, title: "テーマ別特訓を1回終えよう",
                description: "今週中に苦手克服ホームのテーマ別特訓を1回最後まで解きましょう",
                targetCount: 1, rewardCoin: 100, rewardIcon: "ミッション正解"),
        Mission(type: .itPassportCorrect, category: .weekly, title: "ITパスポートで15問正解しよう",
                description: "今週中に学習モードのITパスポートの問題に15問正解しましょう",
                targetCount: 15, rewardCoin: 140, rewardIcon: "ミッション正解"),
        Mission(type: .fundamentalCorrect, category: .weekly, title: "基本情報技術者で10問正解しよう",
                description: "今週中に学習モードの基本情報技術者の問題に10問正解しましょう",
                targetCount: 10, rewardCoin: 140, rewardIcon: "ミッション正解"),
        Mission(type: .appliedCorrect, category: .weekly, title: "応用情報技術者で10問正解しよう",
                description: "今週中に学習モードの応用情報技術者の問題に10問正解しましょう",
                targetCount: 10, rewardCoin: 140, rewardIcon: "ミッション正解"),
        Mission(type: .dungeonTravel, category: .weekly, title: "今週はダンジョンを10コマ進もう",
                description: "今週中にダンジョンを10コマ進みましょう",
                targetCount: 10, rewardCoin: 150, rewardIcon: "足場1",
                rewardItemType: .staminaPotion, rewardItemAmount: 1),
        Mission(type: .leagueBattle, category: .weekly, title: "リーグ戦を3試合戦い抜こう",
                description: "今週中にリーグ戦を3試合、勝敗が決まるまで戦いましょう",
                targetCount: 3, rewardCoin: 150, rewardIcon: "ミッションゲリラ"),
        Mission(type: .leagueWin, category: .weekly, title: "リーグ戦で2勝しよう",
                description: "今週中にリーグ戦で2勝しましょう",
                targetCount: 2, rewardCoin: 180, rewardIcon: "ミッションゲリラ勝利"),

        // 通常
        Mission(type: .quickQuiz, title: "今日の3問を7日クリアしよう",
                description: "学習ホームの「今日の3問」を合計7日、最後まで解きましょう",
                targetCount: 7, rewardCoin: 250, rewardIcon: "ミッション問題"),
        Mission(type: .reviewCorrect, title: "復習で20問正解しよう",
                description: "苦手克服ホームや資格別の復習問題で、合計20問正解しましょう",
                targetCount: 20, rewardCoin: 250, rewardIcon: "ミッション正解"),
        Mission(type: .themePractice, title: "テーマ別特訓を3回終えよう",
                description: "苦手克服ホームのテーマ別特訓を合計3回、最後まで解きましょう",
                targetCount: 3, rewardCoin: 220, rewardIcon: "ミッション正解"),
        Mission(type: .itPassportCorrect, title: "ITパスポートで50問正解しよう",
                description: "学習モードのITパスポートの問題に合計50問正解しましょう",
                targetCount: 50, rewardCoin: 300, rewardIcon: "ミッション正解"),
        Mission(type: .fundamentalCorrect, title: "基本情報技術者で30問正解しよう",
                description: "学習モードの基本情報技術者の問題に合計30問正解しましょう",
                targetCount: 30, rewardCoin: 250, rewardIcon: "ミッション正解"),
        Mission(type: .appliedCorrect, title: "応用情報技術者で30問正解しよう",
                description: "学習モードの応用情報技術者の問題に合計30問正解しましょう",
                targetCount: 30, rewardCoin: 250, rewardIcon: "ミッション正解"),
        Mission(type: .embeddedCorrect, title: "エンベデッドシステムで15問正解しよう",
                description: "学習モードのエンベデッドシステムスペシャリストの問題に合計15問正解しましょう",
                targetCount: 15, rewardCoin: 200, rewardIcon: "ミッション正解"),
        Mission(type: .itStrategistCorrect, title: "ITストラテジストで15問正解しよう",
                description: "学習モードのITストラテジストの問題に合計15問正解しましょう",
                targetCount: 15, rewardCoin: 200, rewardIcon: "ミッション正解"),
        Mission(type: .adventureTreasure, title: "ストーリーで宝箱を1個開けよう",
                description: "ストーリーの探索マップで宝箱を1個開けましょう",
                targetCount: 1, rewardCoin: 100, rewardIcon: "宝箱1"),
        Mission(type: .adventureTreasure, title: "ストーリーで宝箱を5個開けよう",
                description: "ストーリーの探索マップで宝箱を合計5個開けましょう",
                targetCount: 5, rewardCoin: 300, rewardIcon: "宝箱1",
                rewardItemType: .rareGachaTicket, rewardItemAmount: 1),
        Mission(type: .adventureChapter, title: "ストーリーを1章クリアしよう",
                description: "ストーリーでボスを倒し、いずれか1章を最後のマスまで進めましょう",
                targetCount: 1, rewardCoin: 250, rewardIcon: "足場1"),
        Mission(type: .adventureChapter, title: "ストーリーを3章クリアしよう",
                description: "ストーリーで合計3章を最後のマスまで進めましょう",
                targetCount: 3, rewardCoin: 450, rewardIcon: "足場1",
                rewardItemType: .rareGachaTicket, rewardItemAmount: 1),
        Mission(type: .leagueBattle, title: "リーグ戦を10試合戦い抜こう",
                description: "リーグ戦を合計10試合、勝敗が決まるまで戦いましょう",
                targetCount: 10, rewardCoin: 300, rewardIcon: "ミッションゲリラ"),
        Mission(type: .leagueWin, title: "リーグ戦で初勝利しよう",
                description: "リーグ戦で1勝しましょう",
                targetCount: 1, rewardCoin: 150, rewardIcon: "ミッションゲリラ勝利"),
        Mission(type: .leagueWin, title: "リーグ戦で5勝しよう",
                description: "リーグ戦で合計5勝しましょう",
                targetCount: 5, rewardCoin: 350, rewardIcon: "ミッションゲリラ勝利",
                rewardItemType: .rareGachaTicket, rewardItemAmount: 1),
        Mission(type: .distinctCompanions, title: "おともを5種類集めよう",
                description: "異なる種類のおともを5種類仲間にしましょう",
                targetCount: 5, rewardCoin: 150, rewardIcon: "ライム"),
        Mission(type: .distinctCompanions, title: "おともを15種類集めよう",
                description: "異なる種類のおともを15種類仲間にしましょう",
                targetCount: 15, rewardCoin: 300, rewardIcon: "ライム"),
        Mission(type: .companionLevel, title: "おともをレベル3に育てよう",
                description: "どれか1体のおともをレベル3まで育てましょう",
                targetCount: 3, rewardCoin: 175, rewardIcon: "ミッションレベル"),
        Mission(type: .companionLevel, title: "おともをレベル8に育てよう",
                description: "どれか1体のおともをレベル8まで育てましょう",
                targetCount: 8, rewardCoin: 350, rewardIcon: "ミッションレベル",
                rewardItemType: .boostTicket, rewardItemAmount: 1),
    ]

    private static let normal = [
        Mission(type: .answer,
                category: .normal,
                title: "問題を14回解こう",
                description: "ダンジョンで問題を14回解答しましょう",
                targetCount: 14,
                rewardCoin: 100,
                rewardIcon: "ミッション問題",
                rewardItemType: .staminaPotion,
                rewardItemAmount: 1),

        Mission(type: .correctAnswer,
                category: .normal,
                title: "正解を4回しよう",
                description: "問題に4回正解しましょう",
                targetCount: 4,
                rewardCoin: 50,
                rewardIcon: "ミッション正解",
                rewardItemType: .normalGachaTicket,
                rewardItemAmount: 1),

        Mission(type: .avatar,
                category: .normal,
                title: "おともを9体仲間にしよう",
                description: "ガチャでおともを9体獲得しましょう",
                targetCount: 9,
                rewardCoin: 200,
                rewardIcon: "ライム",
                rewardItemType: .rareGachaTicket,
                rewardItemAmount: 1),

        Mission(type: .gacha,
                category: .normal,
                title: "ガチャを10回引こう",
                description: "ガチャを10回引いてみましょう",
                targetCount: 10,
                rewardCoin: 150,
                rewardIcon: "ミッションガチャ",
                rewardItemType: .rareGachaTicket,
                rewardItemAmount: 1),

        Mission(type: .level,
                category: .normal,
                title: "レベル4に到達しよう",
                description: "経験値を貯めてレベル4に到達しましょう",
                targetCount: 4,
                rewardCoin: 300,
                rewardIcon: "ミッションレベル",
                rewardItemType: .boostTicket,
                rewardItemAmount: 1),

        Mission(type: .experience,
                category: .normal,
                title: "経験値を500獲得しよう",
                description: "問題に答えて経験値を500獲得しましょう",
                targetCount: 500,
                rewardCoin: 250,
                rewardIcon: "ミッション経験値",
                rewardItemType: .staminaPotion,
                rewardItemAmount: 2),

        Mission(type: .money,
                category: .normal,
                title: "コインを1000枚集めよう",
                description: "様々な方法でコインを1000枚集めましょう",
                targetCount: 1000,
                rewardCoin: 500,
                rewardIcon: "ミッションコイン",
                rewardItemType: .mekaGachaTicket,
                rewardItemAmount: 1),

        Mission(type: .guerrilla,
                category: .normal,
                title: "ゲリラに5回参加しよう",
                description: "ゲリラバトルに5回参加しましょう",
                targetCount: 5,
                rewardCoin: 300,
                rewardIcon: "ミッションゲリラ",
                rewardItemType: .rareGachaTicket,
                rewardItemAmount: 1),

        Mission(type: .guerrillaWin,
                category: .normal,
                title: "ゲリラボス1位勝利を3回しよう",
                description: "ゲリラバトルで1位で勝利を3回達成しましょう",
                targetCount: 3,
                rewardCoin: 500,
                rewardIcon: "ミッションゲリラ勝利",
                rewardItemType: .godGachaTicket,
                rewardItemAmount: 1),

        Mission(type: .login,
                category: .normal,
                title: "7日連続ログインしよう",
                description: "7日連続でログインしましょう",
                targetCount: 7,
                rewardCoin: 200,
                rewardIcon: "ミッションログイン",
                rewardItemType: .normalGachaTicket,
                rewardItemAmount: 2),

        Mission(type: .dungeonStep,
                category: .normal,
                title: "ダンジョンを30コマ進もう",
                description: "ダンジョンで30コマ以上進みましょう",
                targetCount: 30,
                rewardCoin: 200,
                rewardIcon: "足場1",
                rewardItemType: .staminaPotion,
                rewardItemAmount: 2),

        Mission(type: .review,
                category: .normal,
                title: "苦手問題を1問克服しよう",
                description: "1日後・3日後・7日後の復習に正解して、苦手問題を克服しましょう",
                targetCount: 1,
                rewardCoin: 300,
                rewardIcon: "ミッション正解",
                rewardItemType: .rareGachaTicket,
                rewardItemAmount: 1),

        Mission(type: .answer,
                category: .normal,
                title: "問題を100回解こう",
                description: "問題を合計100回解答しましょう",
                targetCount: 100,
                rewardCoin: 300,
                rewardIcon: "ミッション問題",
                rewardItemType: .staminaPotion,
                rewardItemAmount: 2),

        Mission(type: .correctAnswer,
                category: .normal,
                title: "正解を50回しよう",
                description: "問題に合計50回正解しましょう",
                targetCount: 50,
                rewardCoin: 250,
                rewardIcon: "ミッション正解",
                rewardItemType: .rareGachaTicket,
                rewardItemAmount: 1),

        Mission(type: .avatar,
                category: .normal,
                title: "おともを合計20体集めよう",
                description: "仲間にしたおともの所持数を合計20体にしましょう",
                targetCount: 20,
                rewardCoin: 300,
                rewardIcon: "ライム",
                rewardItemType: .rareGachaTicket,
                rewardItemAmount: 1),

        Mission(type: .level,
                category: .normal,
                title: "レベル10に到達しよう",
                description: "経験値を貯めてレベル10に到達しましょう",
                targetCount: 10,
                rewardCoin: 450,
                rewardIcon: "ミッションレベル",
                rewardItemType: .boostTicket,
                rewardItemAmount: 1),

        Mission(type: .dungeonStep,
                category: .normal,
                title: "ダンジョンの75コマ目に到達しよう",
                description: "ダンジョンを進んで75コマ目に到達しましょう",
                targetCount: 75,
                rewardCoin: 350,
                rewardIcon: "足場1",
                rewardItemType: .staminaPotion,
                rewardItemAmount: 2),

        Mission(type: .story,
                category: .normal,
                title: "バトルに5回勝利しよう",
                description: "ストーリーやダンジョンのバトルに合計5回勝利しましょう",
                targetCount: 5,
                rewardCoin: 150,
                rewardIcon: "足場1",
                rewardItemType: .staminaPotion,
                rewardItemAmount: 1),

        Mission(type: .story,
                category: .normal,
                title: "バトルに20回勝利しよう",
                description: "ストーリーやダンジョンのバトルに合計20回勝利しましょう",
                targetCount: 20,
                rewardCoin: 350,
                rewardIcon: "足場1",
                rewardItemType: .staminaPotion,
                rewardItemAmount: 2),

        Mission(type: .review,
                category: .normal,
                title: "苦手問題を5問克服しよう",
                description: "1日後・3日後・7日後の復習に正解して、苦手問題を合計5問克服しましょう",
                targetCount: 5,
                rewardCoin: 450,
                rewardIcon: "ミッション正解",
                rewardItemType: .rareGachaTicket,
                rewardItemAmount: 2),
    ]
}
