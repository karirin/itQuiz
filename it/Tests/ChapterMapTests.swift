import Foundation

@main enum ChapterMapTests {
    static var checks = 0
    static let question = AdventureQuestion(id: "map-test", question: "記録を守るには？", choices: ["別の場所にもコピーする", "全部消す"], correctAnswerIndex: 0, explanation: "複数の記録を照らし合わせます。")
    static func check(_ condition: @autoclosure () -> Bool, _ message: String) {
        checks += 1
        precondition(condition(), message)
    }

    static func readScenes(_ progress: inout ChapterMapProgress) {
        while let scene = progress.pendingScenes(at: progress.currentNodeID).first {
            check(progress.beginScene(scene) && progress.finishScene(), "Read scene \(scene)")
        }
    }

    static func win(_ progress: inout ChapterMapProgress) {
        check(progress.startBattle(questions: [question]), "Battle starts at \(progress.currentNodeID)")
        while progress.battle != nil {
            check(progress.answer(0) == true, "Correct answer applies")
            check(progress.isValid, "Battle remains saveable")
            let step = progress.advanceBattle()
            check(step == .question || step == .victory, "Battle advances")
        }
    }

    static func go(_ progress: inout ChapterMapProgress, _ target: Int) {
        check(progress.arrive(at: target), "Reach \(target) from \(progress.currentNodeID)")
        readScenes(&progress)
        let node = progress.currentNode
        if node.isBattle && !progress.clearedNodeIDs.contains(node.id) { win(&progress); readScenes(&progress) }
        if node.kind == .treasure { _ = progress.collectTreasure() }
        if node.kind == .shrine { check(progress.collectKey(), "Take the key") }
        check(progress.isValid, "Progress valid at \(target)")
    }

    static func main() throws {
        let suite = "chapter-map-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        check(ChapterMapWorld.all.map(\.id) == [2, 3, 4, 5], "Chapters 2–5 have maps")
        for world in ChapterMapWorld.all {
            let ids = Set(world.nodes.map(\.id))
            check(ids.count == world.nodes.count && ids.count == 23, "Chapter \(world.id) has 23 unique stops")
            check(ChapterMapWorld.edges.allSatisfy { ids.contains($0.0) && ids.contains($0.1) }, "Edges reference stops")
            check(ids.allSatisfy { world.guidanceRoute(from: 0, to: $0) != nil }, "Every stop is connected")
            check(Set(world.storyOrder) == Set(world.scenes.map(\.id)) && world.storyOrder.count == world.scenes.count,
                  "Chapter \(world.id) places every scene exactly once")
            check(world.nodes.filter(\.isBattle).allSatisfy { $0.enemyHP > 0 && $0.enemyAttack > 0 && $0.monster != nil },
                  "Battles have stats and artwork")
            check(world.node(ChapterMapWorld.keyNodeID)?.kind == .shrine && world.node(ChapterMapWorld.gateNodeID)?.kind == .bridge
                  && world.node(ChapterMapWorld.bossNodeID)?.kind == .boss && world.node(ChapterMapWorld.exitNodeID)?.kind == .port,
                  "Key, gate, boss and exit are in place")
            check(Set(world.nodes.map { world.rewardKey(for: $0.id) }).count == world.nodes.count, "Reward keys are unique")
        }
        let rewardKeys = ChapterMapWorld.all.flatMap { world in world.nodes.map { world.rewardKey(for: $0.id) } }
        check(Set(rewardKeys).count == rewardKeys.count, "Reward keys never collide across chapters")

        for world in ChapterMapWorld.all {
            let repository = ChapterMapSaveRepository(defaults: defaults, accountID: "alice", chapterID: world.id)
            var progress = try repository.load()
            check(progress.isUntouched && progress.isValid, "New map starts at the town")
            let opening = progress.pendingScenes(at: 0)
            check(opening == world.node(0)!.arrivalScenes && !opening.isEmpty, "Town plays the opening")
            check(progress.beginScene(opening[0]) && progress.setScenePage(1), "Dialogue page advances")
            try repository.save(progress)
            let bookmarked = try repository.load()
            check(bookmarked == progress, "Dialogue bookmark persists")
            check(progress.finishScene(), "Opening can be finished")
            readScenes(&progress)

            check(progress.route(to: 1) == [0, 1] && progress.route(to: 2) == nil, "Unvisited stops cannot be crossed")
            go(&progress, 1)
            check(progress.route(to: 2) == [1, 2], "Story battle reachable after the road")
            check(progress.route(to: 3) == nil, "Unresolved battle cannot be crossed")
            check(progress.blockedReason(for: ChapterMapWorld.gateNodeID) != nil, "Gate starts locked")
            check(progress.route(to: ChapterMapWorld.exitNodeID) == nil, "Exit starts locked")

            // Defeat returns one stop back with HP at zero; rest at town restores it.
            check(progress.arrive(at: 2), "Walk to the first battle")
            check(progress.pendingScenes(at: 2) == world.node(2)!.arrivalScenes, "Battle intro waits")
            readScenes(&progress)
            check(progress.startBattle(questions: [question]), "First battle starts")
            check(!progress.usePotion() && progress.route(to: 1) == nil, "No moving or potions mid-battle")
            check(progress.answer(-1) == nil && progress.answer(1) == false, "Invalid answer ignored; wrong hurts")
            let hp = progress.hp
            check(progress.answer(0) == nil && progress.hp == hp, "Duplicate tap ignored")
            try repository.save(progress)
            progress = try repository.load()
            check(progress.advanceBattle() == .question, "Explanation advances")
            while progress.hp > 0 {
                _ = progress.answer(1)
                if progress.hp > 0 { _ = progress.advanceBattle() }
            }
            check(progress.isValid, "Lethal answer saveable")
            check(progress.advanceBattle() == .defeat && progress.currentNodeID == 1 && progress.hp == 0, "Defeat returns one stop")
            check(progress.arrive(at: 2) && !progress.startBattle(questions: [question]), "Cannot fight at zero HP")
            check(progress.arrive(at: 0) && progress.rest() && progress.hp == progress.maximumHP, "Town rest restores HP")

            go(&progress, 2)
            check(progress.clearedNodeIDs.contains(2) && progress.completedScenes.isSuperset(of: world.node(2)!.victoryScenes),
                  "Victory scenes are read after the first battle")
            check(progress.pendingRewardIDs.contains(2), "Battle reward queued")
            progress.acknowledgeReward(2)
            check(!progress.pendingRewardIDs.contains(2), "Reward acknowledged once")

            // Optional treasure grants coins and a potion.
            go(&progress, 13)
            check(progress.potions == 1 && progress.pendingRewardIDs.contains(13), "Treasure grants a potion and coins")
            check(!progress.collectTreasure(), "Treasure opens only once")

            for stop in [3, 10, 11, 9] { go(&progress, stop) }
            check(progress.hasKey, "Shrine grants the key")
            for stop in [4, 5, 12] { go(&progress, stop) }
            check(progress.clearedNodeIDs.contains(12), "Camp clears on arrival")
            _ = progress.answer(0)
            check(progress.rest() && progress.checkpointID == 12, "Camp becomes the checkpoint")
            check(progress.route(to: ChapterMapWorld.exitNodeID) == nil, "Exit still locked before the boss")
            go(&progress, ChapterMapWorld.gateNodeID)
            check(progress.clearedNodeIDs.contains(ChapterMapWorld.gateNodeID), "Key opens the gate")
            go(&progress, ChapterMapWorld.bossNodeID)
            check(progress.hasDefeatedBoss, "Boss defeated")
            go(&progress, ChapterMapWorld.exitNodeID)
            check(progress.isChapterComplete, "Exit completes the chapter")
            check(progress.completedScenes == Set(world.scenes.map(\.id)), "Every scene was reached along the map")
            try repository.save(progress)
            let finished = try repository.load()
            check(finished == progress, "Completion persists")
            check(ChapterJourneyAccess.isComplete(world.id, defaults: defaults, accountID: "alice"), "Access sees completion")
            let other = try ChapterMapSaveRepository(defaults: defaults, accountID: "bob", chapterID: world.id).load()
            check(other.isUntouched,
                  "Accounts are independent")
        }

        // Saves from the linear chapters carry over without paying for skipped battles.
        let legacyDefaults = UserDefaults(suiteName: suite + "-legacy")!
        defer { legacyDefaults.removePersistentDomain(forName: suite + "-legacy") }
        var two = ChapterTwoProgress()
        while !two.isComplete {
            if two.scene != nil { _ = two.skipScene() }
            else { _ = two.startBattle(questions: [question]); _ = two.answer(0); _ = two.advanceBattle() }
        }
        try ChapterTwoSaveRepository(defaults: legacyDefaults, accountID: "carol").save(two)
        let migrated = try ChapterMapSaveRepository(defaults: legacyDefaults, accountID: "carol", chapterID: 2).load()
        check(migrated.isValid && migrated.isChapterComplete && migrated.pendingRewardIDs.isEmpty,
              "Finished linear chapter stays finished without coin payouts")
        check(migrated.route(to: 13) != nil, "Optional stops remain explorable after migration")
        var three = ChapterProgress(chapterID: 3)
        _ = three.skipScene(); _ = three.skipScene()
        try ChapterSaveRepository(defaults: legacyDefaults, accountID: "carol", chapterID: 3).save(three)
        let partial = try ChapterMapSaveRepository(defaults: legacyDefaults, accountID: "carol", chapterID: 3).load()
        check(partial.completedScenes == ["arrival", "witness"] && !partial.isChapterComplete, "Read scenes carry over")
        check(ChapterJourneyAccess.isUnlocked(3, forestComplete: true, defaults: legacyDefaults, accountID: "carol"),
              "Legacy chapter 2 completion unlocks chapter 3")

        // Corrupt or cross-chapter saves are reported and preserved.
        let threeKey = ChapterMapSaveRepository(defaults: defaults, accountID: "alice", chapterID: 3)
        let fourKey = ChapterMapSaveRepository(defaults: defaults, accountID: "alice", chapterID: 4)
        let fourData = defaults.data(forKey: fourKey.key)
        defaults.set(defaults.data(forKey: threeKey.key), forKey: fourKey.key)
        do { _ = try fourKey.load(); preconditionFailure("Cross-chapter save must fail") }
        catch { check(defaults.data(forKey: fourKey.key) == defaults.data(forKey: threeKey.key), "Invalid data preserved") }
        defaults.set(fourData, forKey: fourKey.key)
        let corrupt = Data("broken".utf8)
        defaults.set(corrupt, forKey: threeKey.key)
        do { _ = try threeKey.load(); preconditionFailure("Corrupt save must fail") }
        catch { check(defaults.data(forKey: threeKey.key) == corrupt, "Corrupt saves are never reset") }
        print("Chapter maps: \(checks) checks passed")
    }
}
