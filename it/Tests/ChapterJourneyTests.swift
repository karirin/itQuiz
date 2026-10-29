import Foundation

@main enum ChapterJourneyTests {
    static var checks = 0
    static let question = AdventureQuestion(id: "journey-test", question: "記録を守るには？", choices: ["別の場所にもコピーする", "全部消す"], correctAnswerIndex: 0, explanation: "複数の記録を照らし合わせます。")
    static func check(_ condition: @autoclosure () -> Bool, _ message: String) {
        checks += 1
        precondition(condition(), message)
    }
    static func finish(_ progress: inout ChapterProgress) {
        while !progress.isComplete {
            if progress.scene != nil { check(progress.skipScene(), "Read past a scene") }
            else {
                if progress.battle == nil { check(progress.startBattle(questions: [question]), "Start an encounter") }
                if progress.battle?.selectedAnswer == nil { check(progress.answer(0) == true, "Apply a correct answer") }
                let step = progress.advanceBattle()
                check(step == .question || step == .victory, "Advance the battle")
            }
            check(progress.isValid, "Every step remains saveable")
        }
    }
    static func main() throws {
        let suite = "chapter-journey-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        func unlocked(_ number: Int, forest: Bool = true) -> Bool {
            ChapterJourneyAccess.isUnlocked(number, forestComplete: forest, defaults: defaults, accountID: "alice")
        }
        check(!unlocked(2, forest: false) && unlocked(2), "Chapter 2 requires forest completion")
        check(!unlocked(3) && !unlocked(4) && !unlocked(5), "Later chapters begin locked")
        var two = ChapterTwoProgress()
        while !two.isComplete {
            if two.scene != nil { _ = two.skipScene() }
            else {
                if two.battle == nil { _ = two.startBattle(questions: [question]) }
                _ = two.answer(0)
                _ = two.advanceBattle()
            }
        }
        try ChapterTwoSaveRepository(defaults: defaults, accountID: "alice").save(two)
        check(unlocked(3) && !unlocked(4), "Existing chapter 2 saves unlock chapter 3")
        for chapter in StoryChapter.all {
            check(chapter.scenes.count == 9 && chapter.encounters.count == 3, "Each new chapter has 9 scenes and 3 battles")
            check(Set(chapter.scenes.map(\.id)).count == chapter.scenes.count, "Scene IDs are unique")
            check(chapter.scenes.allSatisfy { !$0.lines.isEmpty && !$0.title.isEmpty }, "Scenes contain dialogue")
            check(unlocked(chapter.id), "Chapters unlock in order")
            let repository = ChapterSaveRepository(defaults: defaults, accountID: "alice", chapterID: chapter.id)
            var progress = try repository.load()
            check(progress.isValid && !progress.isComplete, "New progress starts valid")
            check(!progress.previousPage() && !progress.rest(), "Opening cannot go back or rest")
            check(progress.advanceScene() && progress.page == 1, "Dialogue advances")
            try repository.save(progress)
            let bookmark = try repository.load()
            check(bookmark == progress, "Dialogue bookmark persists")
            check(progress.previousPage() && progress.page == 0, "Previous dialogue works")
            while progress.scene != nil { _ = progress.skipScene() }
            let encounterIndex = progress.stageIndex
            check(!progress.skipScene() && !progress.startBattle(questions: []), "Battles cannot be skipped; empty bank rejected")
            check(progress.startBattle(questions: [question]), "Battle starts")
            check(!progress.rest() && !progress.startBattle(questions: [question]), "Cannot rest or replace an active battle")
            check(progress.answer(-1) == nil && progress.answer(2) == nil, "Invalid answers do not mutate progress")
            check(progress.answer(1) == false, "Wrong answers hurt")
            let hp = progress.hp
            check(progress.answer(0) == nil && progress.hp == hp, "Duplicate tap cannot apply damage twice")
            try repository.save(progress)
            let interrupted = try repository.load()
            check(interrupted == progress, "Questions, HP and selected answer survive suspension")
            progress = interrupted
            check(progress.advanceBattle() == .question, "Explanation advances only once")
            check(progress.advanceBattle() == .unavailable, "Cannot advance an unanswered question")
            while progress.hp > 0 {
                _ = progress.answer(1)
                if progress.hp > 0 { _ = progress.advanceBattle() }
            }
            check(progress.isValid, "A lethal answer can be saved before explanation closes")
            try repository.save(progress)
            progress = try repository.load()
            check(progress.advanceBattle() == .defeat, "Defeat resumes correctly")
            check(progress.stageIndex == encounterIndex && progress.hp == 100 && progress.battle == nil,
                  "Defeat retries the same encounter after recovery")
            _ = progress.startBattle(questions: [question])
            _ = progress.answer(1)
            _ = progress.advanceBattle()
            while progress.encounter != nil {
                _ = progress.answer(0)
                if progress.battle?.enemyHP == 0 {
                    try repository.save(progress)
                    let won = try repository.load()
                    check(won == progress, "Winning answer persists before transition")
                }
                _ = progress.advanceBattle()
            }
            while progress.scene != nil { _ = progress.skipScene() }
            check(progress.hp < 100 && progress.rest() && progress.hp == 100, "Rest works between encounters")
            finish(&progress)
            try repository.save(progress)
            let ending = try repository.load()
            check(ending == progress && ending.isComplete, "Chapter ending persists")
            check(!progress.skipScene() && !progress.advanceScene() && progress.answer(0) == nil, "Completion cannot advance beyond ending")
            let other = try ChapterSaveRepository(defaults: defaults, accountID: "bob", chapterID: chapter.id).load()
            check(other.stageIndex == 0, "Accounts have independent saves")
        }
        check(unlocked(5) && !unlocked(6) && !unlocked(5, forest: false), "Only chapters 2–5 open after all prerequisites")
        let three = ChapterSaveRepository(defaults: defaults, accountID: "alice", chapterID: 3)
        let four = ChapterSaveRepository(defaults: defaults, accountID: "alice", chapterID: 4)
        defaults.set(defaults.data(forKey: three.key), forKey: four.key)
        do { _ = try four.load(); preconditionFailure("Cross-chapter data must fail validation") }
        catch { check(defaults.data(forKey: four.key) == defaults.data(forKey: three.key), "Invalid data is preserved") }
        check(!unlocked(5), "Invalid prerequisite does not unlock a later chapter")
        let corrupt = Data("broken".utf8)
        defaults.set(corrupt, forKey: three.key)
        do { _ = try three.load(); preconditionFailure("Corrupt data must fail") }
        catch { check(defaults.data(forKey: three.key) == corrupt, "Corrupt saves are never reset") }
        print("Chapter journey: \(checks) checks passed")
    }
}
