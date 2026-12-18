import Foundation

struct ChapterMapStoryBookmark: Codable, Equatable {
    let sceneID: String
    var page = 0
}

/// Rules for an explorable later chapter. They mirror the forest: routes cross
/// only cleared stops, a shrine key opens the sealed gate, the boss opens the
/// exit, and a battle stores its questions so a resumed quiz never rerolls.
struct ChapterMapProgress: Codable, Equatable {
    var version = 1
    let chapterID: Int
    private(set) var currentNodeID = ChapterMapWorld.startNodeID
    private(set) var returnNodeID = ChapterMapWorld.startNodeID
    private(set) var checkpointID = ChapterMapWorld.startNodeID
    private(set) var clearedNodeIDs: Set<Int> = [ChapterMapWorld.startNodeID]
    private(set) var deliveredRewardIDs: Set<Int> = []
    private(set) var battleRewards: [Int: MonsterLevelStats]? = nil
    private(set) var hp = 100
    private(set) var playerStats: AdventurePlayerStats?
    private(set) var potions = 0
    private(set) var hasKey = false
    private(set) var battle: AdventureBattle?
    private(set) var completedScenes: Set<String> = []
    private(set) var storyBookmark: ChapterMapStoryBookmark?

    init(chapterID: Int) { self.chapterID = chapterID }

    var world: ChapterMapWorld { ChapterMapWorld.world(chapterID) ?? ChapterMapWorld.all[0] }
    var currentNode: ChapterMapNode { world.node(currentNodeID) ?? world.nodes[0] }
    var maximumHP: Int { playerStats?.maximumHP ?? 100 }
    var playerAttack: Int { playerStats?.attack ?? 30 }
    var potionHealing: Int { max(1, (maximumHP + 1) / 2) }
    var hasDefeatedBoss: Bool { clearedNodeIDs.contains(ChapterMapWorld.bossNodeID) }
    var isChapterComplete: Bool { clearedNodeIDs.contains(ChapterMapWorld.exitNodeID) }
    var earnedCoins: Int { world.nodes.filter { clearedNodeIDs.contains($0.id) }.reduce(0) { $0 + rewardCoins(for: $1.id) } }
    func enemyStats(for node: ChapterMapNode) -> MonsterLevelStats? {
        if let battle, battle.nodeID == node.id { return battle.levelStats }
        if let saved = battleRewards?[node.id] { return saved }
        guard node.isBattle, !clearedNodeIDs.contains(node.id) else { return nil }
        return playerStats?.monsterDifficulty.stats(hp: node.enemyHP, attack: node.enemyAttack,
                                                   experience: node.coins, coins: node.coins)
    }

    func rewardCoins(for id: Int) -> Int { battleRewards?[id]?.coins ?? (world.node(id)?.coins ?? 0) }
    func rewardExperience(for id: Int) -> Int { battleRewards?[id]?.experience ?? 0 }

    var pendingRewardIDs: [Int] {
        world.nodes.filter { $0.coins > 0 && clearedNodeIDs.contains($0.id) && !deliveredRewardIDs.contains($0.id) }.map(\.id)
    }
    var isUntouched: Bool { clearedNodeIDs == [ChapterMapWorld.startNodeID] && completedScenes.isEmpty && storyBookmark == nil }

    // MARK: Player

    @discardableResult
    mutating func updatePlayerStats(_ stats: AdventurePlayerStats) -> Bool {
        guard battle == nil, stats.isValid, playerStats != stats else { return false }
        let missingHP = maximumHP - hp
        // Changing equipment must never revive a defeated player.
        hp = hp == 0 ? 0 : max(0, stats.maximumHP - missingHP)
        playerStats = stats
        return true
    }

    // MARK: Story

    /// Scenes still to read at a stop: arrival scenes first, then the scenes
    /// that follow a won battle.
    func pendingScenes(at nodeID: Int) -> [String] {
        guard let node = world.node(nodeID) else { return [] }
        var scenes = node.arrivalScenes
        if clearedNodeIDs.contains(nodeID) && node.isBattle { scenes += node.victoryScenes }
        return scenes.filter { !completedScenes.contains($0) }
    }

    func isSceneUnlocked(_ id: String) -> Bool { completedScenes.contains(id) }

    @discardableResult
    mutating func beginScene(_ id: String) -> Bool {
        guard battle == nil, world.scene(id) != nil else { return false }
        storyBookmark = ChapterMapStoryBookmark(sceneID: id)
        return true
    }

    @discardableResult
    mutating func setScenePage(_ page: Int) -> Bool {
        guard let bookmark = storyBookmark, let scene = world.scene(bookmark.sceneID),
              scene.lines.indices.contains(page) else { return false }
        storyBookmark?.page = page
        return true
    }

    /// Skipping counts as read but never grants rewards or clears a stop.
    @discardableResult
    mutating func finishScene() -> Bool {
        guard let bookmark = storyBookmark else { return false }
        completedScenes.insert(bookmark.sceneID)
        storyBookmark = nil
        return true
    }

    // MARK: Movement

    func blockedReason(for id: Int) -> String? {
        guard world.node(id) != nil else { return "行き先が見つかりません" }
        if id == ChapterMapWorld.gateNodeID && !hasKey { return "\(world.keyName)を手に入れよう" }
        if id == ChapterMapWorld.exitNodeID && !hasDefeatedBoss { return "\(world.node(ChapterMapWorld.bossNodeID)?.name ?? "守り手")を倒すと道が開きます" }
        if route(to: id) == nil { return "手前のマスから道をつなごう" }
        return nil
    }

    func route(to target: Int) -> [Int]? {
        guard world.node(target) != nil, battle == nil else { return nil }
        if target == currentNodeID { return [currentNodeID] }
        guard target != ChapterMapWorld.gateNodeID || hasKey,
              target != ChapterMapWorld.exitNodeID || hasDefeatedBoss else { return nil }
        var queue = [[currentNodeID]]
        var seen: Set<Int> = [currentNodeID]
        var cursor = 0
        while cursor < queue.count {
            let path = queue[cursor]
            cursor += 1
            guard let last = path.last else { continue }
            for next in ChapterMapWorld.neighbors(of: last) where !seen.contains(next) {
                if last == currentNodeID && !clearedNodeIDs.contains(last) && !clearedNodeIDs.contains(next) { continue }
                let newPath = path + [next]
                if next == target { return newPath }
                if clearedNodeIDs.contains(next) {
                    seen.insert(next)
                    queue.append(newPath)
                }
            }
        }
        return nil
    }

    func mapRoutes(selectedNodeID: Int) -> [[Int]] {
        guard battle == nil else { return [] }
        if route(to: selectedNodeID) == nil {
            return world.guidanceRoute(from: currentNodeID, to: selectedNodeID).map { [$0] } ?? []
        }
        return world.nodes.compactMap { node in
            guard node.id != currentNodeID, !clearedNodeIDs.contains(node.id),
                  let route = route(to: node.id), route.count > 1 else { return nil }
            return route
        }
    }

    private mutating func clearPassableStop() {
        switch currentNode.kind {
        case .road, .camp: clearedNodeIDs.insert(currentNodeID)
        case .bridge where hasKey: clearedNodeIDs.insert(currentNodeID)
        case .port where hasDefeatedBoss: clearedNodeIDs.insert(currentNodeID)
        default: break
        }
    }

    @discardableResult
    mutating func arrive(at target: Int) -> Bool {
        guard let path = route(to: target) else { return false }
        if path.count > 1 {
            returnNodeID = path[path.count - 2]
            currentNodeID = target
        }
        clearPassableStop()
        return true
    }

#if DEBUG
    func routeForDebug(to target: Int) -> [Int]? {
        guard battle == nil else { return nil }
        return world.guidanceRoute(from: currentNodeID, to: target)
    }

    /// Developer builds may visit any stop. Skipped bosses never queue coins.
    @discardableResult
    mutating func arriveForDebug(at target: Int) -> Bool {
        guard let path = routeForDebug(to: target) else { return false }
        let gate = ChapterMapWorld.gateNodeID, boss = ChapterMapWorld.bossNodeID, exit = ChapterMapWorld.exitNodeID
        if [gate, boss, exit].contains(target) {
            hasKey = true
            clearedNodeIDs.insert(ChapterMapWorld.keyNodeID)
        }
        if [boss, exit].contains(target) { clearedNodeIDs.insert(gate) }
        if target == exit, clearedNodeIDs.insert(boss).inserted { deliveredRewardIDs.insert(boss) }
        if path.count > 1 {
            returnNodeID = path[path.count - 2]
            currentNodeID = target
        }
        clearPassableStop()
        return true
    }
#endif

    // MARK: Events

    @discardableResult
    mutating func collectTreasure() -> Bool {
        guard currentNode.kind == .treasure, !clearedNodeIDs.contains(currentNodeID), battle == nil else { return false }
        clearedNodeIDs.insert(currentNodeID)
        if currentNode.grantsPotion { potions += 1 }
        return true
    }

    @discardableResult
    mutating func collectKey() -> Bool {
        guard currentNode.kind == .shrine, battle == nil, !hasKey else { return false }
        hasKey = true
        clearedNodeIDs.insert(currentNodeID)
        return true
    }

    /// The town and every camp restore HP and become the checkpoint.
    @discardableResult
    mutating func rest() -> Bool {
        guard [.village, .camp].contains(currentNode.kind), battle == nil else { return false }
        hp = maximumHP
        checkpointID = currentNodeID
        clearedNodeIDs.insert(currentNodeID)
        return true
    }

    @discardableResult
    mutating func usePotion() -> Bool {
        guard potions > 0, hp < maximumHP, battle == nil else { return false }
        potions -= 1
        hp = min(maximumHP, hp + potionHealing)
        return true
    }

    // MARK: Battle

    @discardableResult
    mutating func startBattle(questions: [AdventureQuestion]) -> Bool {
        guard currentNode.isBattle, !clearedNodeIDs.contains(currentNodeID), hp > 0 else { return false }
        if battle != nil { return battle?.nodeID == currentNodeID }
        let validQuestions = questions.filter(\.isValid)
        guard !validQuestions.isEmpty else { return false }
        let stats = enemyStats(for: currentNode)
        battle = AdventureBattle(nodeID: currentNodeID, questions: validQuestions, enemyHP: stats?.hp ?? currentNode.enemyHP,
                                 enemyMaximumHP: stats?.hp ?? currentNode.enemyHP, enemyAttack: stats?.attack ?? currentNode.enemyAttack,
                                 levelStats: stats,
                                 otomo: OtomoSkill(companionName: playerStats?.companionName).map {
                                     OtomoBattle(skill: $0, maxHP: maximumHP)
                                 },
                                 otomoGrowth: playerStats?.companionName.map(OtomoBattleGrowth.init(name:)),
                                 playerAttackForReaction: playerAttack)
        return true
    }

    @discardableResult
    mutating func answer(_ index: Int) -> Bool? {
        guard var next = battle, next.selectedAnswer == nil, next.enemyHP > 0, hp > 0,
              let question = next.currentQuestion, question.choices.indices.contains(index) else { return nil }
        let correct = index == question.correctAnswerIndex
        next.selectedAnswer = index
        let maxHP = maximumHP
        let attack = playerAttack
        next.resolveAnswer(correct: correct, playerHP: &hp, maximumHP: maxHP, playerAttack: attack)
        battle = next
        return correct
    }

#if DEBUG
    @discardableResult
    mutating func answerForDebug(_ index: Int) -> Bool? {
        guard var next = battle, next.selectedAnswer == nil, next.enemyHP > 0, hp > 0,
              let question = next.currentQuestion, question.choices.indices.contains(index) else { return nil }
        let correct = index == question.correctAnswerIndex
        next.selectedAnswer = index
        if correct { next.enemyHP = 0 }
        battle = next
        return correct
    }

    @discardableResult
    mutating func restoreHealthForDebug() -> Bool {
        guard battle == nil, hp < maximumHP else { return false }
        hp = maximumHP
        return true
    }
#endif

    /// Defeat returns the player one stop back with their HP at zero, like the forest.
    mutating func advanceBattle() -> AdventureBattleStep {
        guard var next = battle, next.selectedAnswer != nil else { return .unavailable }
        if hp == 0 {
            battle = nil
            currentNodeID = clearedNodeIDs.contains(returnNodeID) ? returnNodeID : checkpointID
            return .defeat
        }
        if next.enemyHP == 0 {
            if let stats = next.levelStats {
                if battleRewards == nil { battleRewards = [:] }
                battleRewards?[next.nodeID] = stats
            }
            clearedNodeIDs.insert(next.nodeID)
            battle = nil
            return .victory
        }
        next.questionIndex = (next.questionIndex + 1) % next.questions.count
        next.selectedAnswer = nil
        battle = next
        return .question
    }

    mutating func retreat() {
        guard currentNode.isBattle, !clearedNodeIDs.contains(currentNodeID) else { return }
        battle = nil
        currentNodeID = clearedNodeIDs.contains(returnNodeID) ? returnNodeID : checkpointID
    }

    mutating func acknowledgeReward(_ id: Int) {
        guard clearedNodeIDs.contains(id), (world.node(id)?.coins ?? 0) > 0 else { return }
        deliveredRewardIDs.insert(id)
    }

    // MARK: Validation & migration

    var isValid: Bool {
        guard let world = ChapterMapWorld.world(chapterID) else { return false }
        let ids = Set(world.nodes.map(\.id))
        guard version == 1, ids.contains(currentNodeID), ids.contains(returnNodeID),
              world.node(checkpointID).map({ [.village, .camp].contains($0.kind) }) == true,
              clearedNodeIDs.contains(checkpointID), clearedNodeIDs.contains(ChapterMapWorld.startNodeID),
              clearedNodeIDs.isSubset(of: ids), deliveredRewardIDs.isSubset(of: clearedNodeIDs),
              maximumHP > 0, playerStats?.isValid ?? true, (0...maximumHP).contains(hp), potions >= 0,
              hasKey == clearedNodeIDs.contains(ChapterMapWorld.keyNodeID),
              !clearedNodeIDs.contains(ChapterMapWorld.gateNodeID) || hasKey,
              !hasDefeatedBoss || clearedNodeIDs.contains(ChapterMapWorld.gateNodeID),
              !isChapterComplete || hasDefeatedBoss,
              completedScenes.allSatisfy({ world.scene($0) != nil }) else { return false }
        if let bookmark = storyBookmark {
            guard battle == nil, let scene = world.scene(bookmark.sceneID),
                  scene.lines.indices.contains(bookmark.page) else { return false }
        }
        if let battle {
            guard battle.nodeID == currentNodeID, currentNode.isBattle, !clearedNodeIDs.contains(currentNodeID),
                  !battle.questions.isEmpty, battle.questions.allSatisfy(\.isValid),
                  let question = battle.currentQuestion, battle.maximumEnemyHP > 0, battle.attack > 0,
                  (0...battle.maximumEnemyHP).contains(battle.enemyHP),
                  battle.selectedAnswer.map({ question.choices.indices.contains($0) }) ?? true else { return false }
        }
        return true
    }

    /// Carries over a chapter finished or started in the earlier, linear
    /// version. Finished chapters stay finished; stops on the required route
    /// are marked delivered, so no coins are paid for battles that never
    /// happened on the map. Optional stops remain to be explored.
    static func migrated(chapterID: Int, readScenes: Set<String>, isComplete: Bool) -> ChapterMapProgress {
        var progress = ChapterMapProgress(chapterID: chapterID)
        let world = progress.world
        progress.completedScenes = readScenes.filter { world.scene($0) != nil }
        guard isComplete else { return progress }
        let required = Set(ChapterMapWorld.mainRoute + [10, 11, ChapterMapWorld.keyNodeID])
        progress.clearedNodeIDs.formUnion(required)
        progress.deliveredRewardIDs = required.filter { (world.node($0)?.coins ?? 0) > 0 }
        progress.completedScenes = Set(world.scenes.map(\.id))
        progress.hasKey = true
        progress.currentNodeID = ChapterMapWorld.exitNodeID
        progress.returnNodeID = ChapterMapWorld.bossNodeID
        return progress
    }
}

enum ChapterMapSaveError: LocalizedError {
    case unreadable(Int), invalid(Int)
    var errorDescription: String? {
        switch self {
        case .unreadable(let chapter), .invalid(let chapter):
            return "第\(chapter)章の冒険の記録を読み込めませんでした。記録を残したまま、読み込みをやり直せます。"
        }
    }
}

struct ChapterMapSaveRepository {
    let defaults: UserDefaults
    let accountID: String
    let chapterID: Int
    var key: String {
        "storyAdventure.chapterMap\(String(format: "%02d", chapterID)).v1.\(Data(accountID.utf8).base64EncodedString())"
    }

    func load() throws -> ChapterMapProgress {
        guard let data = defaults.data(forKey: key) else { return legacyProgress() }
        guard let progress = try? JSONDecoder().decode(ChapterMapProgress.self, from: data) else {
            throw ChapterMapSaveError.unreadable(chapterID)
        }
        guard progress.chapterID == chapterID, progress.isValid else { throw ChapterMapSaveError.invalid(chapterID) }
        return progress
    }

    func save(_ progress: ChapterMapProgress) throws {
        guard progress.chapterID == chapterID, progress.isValid else { throw ChapterMapSaveError.invalid(chapterID) }
        defaults.set(try JSONEncoder().encode(progress), forKey: key)
    }

    /// The linear chapter saves are read once and never modified.
    private func legacyProgress() -> ChapterMapProgress {
        if chapterID == 2, let legacy = try? ChapterTwoSaveRepository(defaults: defaults, accountID: accountID).load() {
            let read = ChapterTwoStage.all.prefix(legacy.stageIndex).compactMap { stage -> String? in
                if case .scene(let scene) = stage { return scene.rawValue }
                return nil
            }
            return .migrated(chapterID: 2, readScenes: Set(read), isComplete: legacy.isComplete)
        }
        if let chapter = StoryChapter.chapter(chapterID),
           let legacy = try? ChapterSaveRepository(defaults: defaults, accountID: accountID, chapterID: chapterID).load() {
            let read = chapter.stages.prefix(legacy.stageIndex).compactMap { stage -> String? in
                if case .scene(let scene) = stage { return scene.id }
                return nil
            }
            return .migrated(chapterID: chapterID, readScenes: Set(read), isComplete: legacy.isComplete)
        }
        return ChapterMapProgress(chapterID: chapterID)
    }
}
