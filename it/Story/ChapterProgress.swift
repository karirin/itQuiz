import Foundation

struct ChapterBattle: Codable, Equatable {
    let encounter: ChapterEncounter
    let questions: [AdventureQuestion]
    var questionIndex = 0
    var enemyHP: Int
    var selectedAnswer: Int?
    var currentQuestion: AdventureQuestion? {
        guard questions.indices.contains(questionIndex) else { return nil }
        return questions[questionIndex]
    }
    var wasCorrect: Bool? {
        guard let selectedAnswer, let currentQuestion else { return nil }
        return selectedAnswer == currentQuestion.correctAnswerIndex
    }
}

enum ChapterBattleStep { case question, victory, defeat, unavailable }

struct ChapterProgress: Codable, Equatable {
    var version = 1
    let chapterID: Int
    private(set) var stageIndex = 0
    private(set) var page = 0
    private(set) var hp = 100
    private(set) var battle: ChapterBattle?

    var chapter: StoryChapter? { StoryChapter.chapter(chapterID) }
    var isComplete: Bool { chapter.map { stageIndex == $0.stages.count } ?? false }
    var stage: ChapterStage? {
        guard let stages = chapter?.stages, stages.indices.contains(stageIndex) else { return nil }
        return stages[stageIndex]
    }
    var scene: ChapterScene? {
        guard case .scene(let scene)? = stage else { return nil }
        return scene
    }
    var encounter: ChapterEncounter? {
        guard case .battle(let encounter)? = stage else { return nil }
        return encounter
    }
    @discardableResult mutating func advanceScene() -> Bool {
        guard let scene else { return false }
        if page + 1 < scene.lines.count { page += 1 }
        else { stageIndex += 1; page = 0 }
        return true
    }
    @discardableResult mutating func previousPage() -> Bool {
        guard scene != nil, page > 0 else { return false }
        page -= 1
        return true
    }
    @discardableResult mutating func skipScene() -> Bool {
        guard scene != nil else { return false }
        stageIndex += 1
        page = 0
        return true
    }
    @discardableResult mutating func rest() -> Bool {
        guard encounter != nil, battle == nil, hp < 100 else { return false }
        hp = 100
        return true
    }
    @discardableResult mutating func startBattle(questions: [AdventureQuestion]) -> Bool {
        guard let encounter, battle == nil, hp > 0 else { return false }
        let valid = questions.filter(\.isValid)
        guard !valid.isEmpty else { return false }
        battle = ChapterBattle(encounter: encounter, questions: valid, enemyHP: encounter.hp)
        return true
    }
    @discardableResult mutating func answer(_ index: Int) -> Bool? {
        guard var battle, battle.selectedAnswer == nil, hp > 0, battle.enemyHP > 0,
              let question = battle.currentQuestion, question.choices.indices.contains(index) else { return nil }
        let correct = index == question.correctAnswerIndex
        battle.selectedAnswer = index
        if correct { battle.enemyHP = max(0, battle.enemyHP - 30) }
        else { hp = max(0, hp - battle.encounter.attack) }
        self.battle = battle
        return correct
    }
#if DEBUG
    /// Developer builds never take damage and defeat the enemy with one correct answer.
    @discardableResult mutating func answerForDebug(_ index: Int) -> Bool? {
        guard var battle, battle.selectedAnswer == nil, hp > 0, battle.enemyHP > 0,
              let question = battle.currentQuestion, question.choices.indices.contains(index) else { return nil }
        let correct = index == question.correctAnswerIndex
        battle.selectedAnswer = index
        if correct { battle.enemyHP = 0 }
        self.battle = battle
        return correct
    }
    /// Developer builds may open any scene, battle, or the chapter ending directly.
    @discardableResult mutating func moveToStageForDebug(_ index: Int) -> Bool {
        guard let chapter, (0...chapter.stages.count).contains(index) else { return false }
        stageIndex = index
        page = 0
        hp = 100
        battle = nil
        return true
    }
#endif
    mutating func advanceBattle() -> ChapterBattleStep {
        guard var battle, battle.selectedAnswer != nil else { return .unavailable }
        if hp == 0 {
            self.battle = nil
            hp = 100
            return .defeat
        }
        if battle.enemyHP == 0 {
            self.battle = nil
            stageIndex += 1
            page = 0
            return .victory
        }
        battle.questionIndex = (battle.questionIndex + 1) % battle.questions.count
        battle.selectedAnswer = nil
        self.battle = battle
        return .question
    }
    var isValid: Bool {
        guard version == 1, let chapter, (0...chapter.stages.count).contains(stageIndex),
              (0...100).contains(hp) else { return false }
        if let scene { return scene.lines.indices.contains(page) && battle == nil && hp > 0 }
        if let encounter {
            guard page == 0 else { return false }
            guard let battle else { return hp > 0 }
            guard battle.encounter == encounter, !battle.questions.isEmpty,
                  battle.questions.allSatisfy(\.isValid), let question = battle.currentQuestion,
                  (0...encounter.hp).contains(battle.enemyHP),
                  battle.selectedAnswer.map({ question.choices.indices.contains($0) }) ?? true else { return false }
            if hp == 0 { return battle.wasCorrect == false && battle.enemyHP > 0 }
            if battle.enemyHP == 0 { return battle.wasCorrect == true }
            return true
        }
        return isComplete && hp > 0 && page == 0 && battle == nil
    }
}

enum ChapterSaveError: LocalizedError {
    case invalid(Int)
    var errorDescription: String? {
        switch self {
        case .invalid(let number): return "第\(number)章の記録を読み込めませんでした。記録は残したまま、もう一度読み込めます。"
        }
    }
}

struct ChapterSaveRepository {
    let defaults: UserDefaults
    let accountID: String
    let chapterID: Int
    var key: String { "storyAdventure.chapter\(String(format: "%02d", chapterID)).v1.\(Data(accountID.utf8).base64EncodedString())" }
    func load() throws -> ChapterProgress {
        guard StoryChapter.chapter(chapterID) != nil else { throw ChapterSaveError.invalid(chapterID) }
        guard let data = defaults.data(forKey: key) else { return ChapterProgress(chapterID: chapterID) }
        guard let progress = try? JSONDecoder().decode(ChapterProgress.self, from: data),
              progress.chapterID == chapterID, progress.isValid else { throw ChapterSaveError.invalid(chapterID) }
        return progress
    }
    func save(_ progress: ChapterProgress) throws {
        guard progress.chapterID == chapterID, progress.isValid else { throw ChapterSaveError.invalid(chapterID) }
        defaults.set(try JSONEncoder().encode(progress), forKey: key)
    }
}

enum ChapterJourneyAccess {
    static func isUnlocked(_ number: Int, forestComplete: Bool, defaults: UserDefaults, accountID: String) -> Bool {
#if DEBUG
        // Developer builds may open every chapter without clearing the previous one.
        return (2...5).contains(number)
#else
        guard forestComplete, (2...5).contains(number) else { return false }
        return (2..<number).allSatisfy { isComplete($0, defaults: defaults, accountID: accountID) }
#endif
    }

    /// A chapter counts as finished on its map or in the earlier, linear save.
    static func isComplete(_ number: Int, defaults: UserDefaults, accountID: String) -> Bool {
        if (try? ChapterMapSaveRepository(defaults: defaults, accountID: accountID, chapterID: number).load().isChapterComplete) == true {
            return true
        }
        if number == 2 {
            return (try? ChapterTwoSaveRepository(defaults: defaults, accountID: accountID).load().isComplete) == true
        }
        return (try? ChapterSaveRepository(defaults: defaults, accountID: accountID, chapterID: number).load().isComplete) == true
    }

    /// Short status for world-map rows.
    static func status(_ number: Int, forestComplete: Bool, defaults: UserDefaults, accountID: String) -> String {
        guard isUnlocked(number, forestComplete: forestComplete, defaults: defaults, accountID: accountID) else {
            return number == 2 ? "第1章クリアで開放" : "第\(number - 1)章クリアで開放"
        }
        guard let progress = try? ChapterMapSaveRepository(defaults: defaults, accountID: accountID, chapterID: number).load() else {
            return "記録を確認"
        }
        if progress.isChapterComplete { return "踏破" }
        return progress.isUntouched ? "冒険へ" : "探索中 \(progress.clearedNodeIDs.count)/\(progress.world.nodes.count)"
    }
}
