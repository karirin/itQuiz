import SwiftUI
import Combine

enum ChapterMapPresentation: Identifiable {
    case encounter(Int), treasure(Int), reward(Int), victory(Int), defeat, world, inventory, journal, chapterClear

    var id: String {
        switch self {
        case .encounter(let id): return "encounter-\(id)"
        case .treasure(let id): return "treasure-\(id)"
        case .reward(let id): return "reward-\(id)"
        case .victory(let id): return "victory-\(id)"
        case .defeat: return "defeat"
        case .world: return "world"
        case .inventory: return "inventory"
        case .journal: return "journal"
        case .chapterClear: return "chapter-clear"
        }
    }
}

struct ChapterMapStoryPlayback: Identifiable {
    let scene: ChapterScene
    var page: Int
    let isReplay: Bool
    /// One cover stays on screen while consecutive scenes play.
    let id = "chapter-story"
}

/// Drives a later chapter's map: movement, story scenes, quiz battles and
/// idempotent coin rewards. Rules live in `ChapterMapProgress`.
@MainActor
final class ChapterMapStore: ObservableObject {
    @Published private(set) var progress: ChapterMapProgress
    @Published var selectedNodeID = 1
    @Published var presentation: ChapterMapPresentation?
    @Published var storyPlayback: ChapterMapStoryPlayback?
    @Published private(set) var visualNodeID = ChapterMapWorld.startNodeID
    @Published private(set) var isMoving = false
    @Published private(set) var loadError: String?
    @Published private(set) var battleError: String?
    @Published private(set) var isDeliveringRewards = false
    @Published private(set) var rewardMessage: String?
    @Published private(set) var otomoAward: OtomoExperienceAward?
    @Published private var latestPlayerStats: AdventurePlayerStats?

    let world: ChapterMapWorld
    let accountID: String
    let isPreview: Bool
    private let repository: ChapterMapSaveRepository
    private var movement: Task<Void, Never>?
    private var rewardTimeout: Task<Void, Never>?
    private var rewardAttempt = UUID()
    private var queuedStory: ChapterMapStoryPlayback?
    private var storyContinuation: ChapterMapPresentation?

    var hasLoadedPlayerStats: Bool { latestPlayerStats != nil }
    var selectedNode: ChapterMapNode { world.node(selectedNodeID) ?? world.nodes[0] }
    var canMove: Bool { !isMoving && storyPlayback == nil && queuedStory == nil && loadError == nil && route(to: selectedNodeID) != nil }

    init(world: ChapterMapWorld, accountID: String, defaults: UserDefaults = .standard, isPreview: Bool = false) {
        self.world = world
        self.accountID = accountID
        self.isPreview = isPreview
        progress = ChapterMapProgress(chapterID: world.id)
        repository = ChapterMapSaveRepository(defaults: defaults, accountID: accountID, chapterID: world.id)
        reload()
    }

    deinit { movement?.cancel(); rewardTimeout?.cancel() }

    // MARK: Loading & saving

    func reload() {
        do {
            progress = try repository.load()
            loadError = nil
            applyLatestPlayerStats()
#if DEBUG
            if StoryDeveloperMode.usesBattleCheats && progress.restoreHealthForDebug() { save() }
#endif
            visualNodeID = progress.currentNodeID
            selectedNodeID = defaultSelection()
        } catch { loadError = error.localizedDescription }
    }

    private func save() {
        do { try repository.save(progress) }
        catch { loadError = "第\(world.id)章の記録を保存できませんでした。画面を閉じずに、もう一度お試しください。" }
    }

    /// Suggest the next unexplored stop on the main route.
    private func defaultSelection() -> Int {
        if progress.currentNodeID != ChapterMapWorld.startNodeID { return progress.currentNodeID }
        return ChapterMapWorld.mainRoute.first { !progress.clearedNodeIDs.contains($0) && progress.route(to: $0) != nil } ?? 1
    }

    // MARK: Player stats

    func loadPlayerStats() {
        guard !isPreview, AuthManager.shared.currentUserId == accountID else { return }
        AuthManager.shared.fetchAdventurePlayerStats { [weak self] stats in
            Task { @MainActor in
                guard let self, AuthManager.shared.currentUserId == self.accountID else { return }
                if let stats { self.syncPlayerStats(stats) }
                else if let saved = self.progress.playerStats { self.syncPlayerStats(saved) }
                else { self.syncPlayerStats(AdventurePlayerStats(level: AuthManager.shared.level)) }
            }
        }
    }

    func syncPlayerStats(_ stats: AdventurePlayerStats) {
        if latestPlayerStats != stats { latestPlayerStats = stats }
        guard loadError == nil else { return }
        if progress.updatePlayerStats(stats) { save() }
    }

    private func applyLatestPlayerStats() {
        if let latestPlayerStats { _ = progress.updatePlayerStats(latestPlayerStats) }
    }

    // MARK: Routes

    func route(to nodeID: Int) -> [Int]? {
#if DEBUG
        return progress.routeForDebug(to: nodeID)
#else
        return progress.route(to: nodeID)
#endif
    }

    func blockedReason(for nodeID: Int) -> String? {
        route(to: nodeID) != nil ? nil : progress.blockedReason(for: nodeID)
    }

    var mapRoutes: [[Int]] {
#if DEBUG
        return route(to: selectedNodeID).map { [$0] } ?? []
#else
        return progress.mapRoutes(selectedNodeID: selectedNodeID)
#endif
    }

    /// The current objective shown above the map.
    var questTitle: String {
        if progress.isChapterComplete { return "第\(world.id)章 踏破！" }
        if progress.hasDefeatedBoss { return "道がひらけた！" }
        if progress.hasKey { return "\(world.node(ChapterMapWorld.gateNodeID)?.name ?? "封印")をひらこう" }
        return world.quest
    }

    var questDetail: String {
        if progress.isChapterComplete { return "残りの宝箱を探したり、次の章へ進んだりできます" }
        if progress.hasDefeatedBoss { return "\(world.node(ChapterMapWorld.exitNodeID)?.name ?? "次の土地")へ進もう" }
        if progress.hasKey { return "\(world.keyName)で封印を解き、\(world.node(ChapterMapWorld.bossNodeID)?.name ?? "守り手")のもとへ" }
        return "\(world.node(ChapterMapWorld.keyNodeID)?.name ?? "祠")で\(world.keyName)を手に入れよう"
    }

    // MARK: Movement

    func move(reduceMotion: Bool) {
        guard canMove, let route = route(to: selectedNodeID) else { return }
        let target = selectedNodeID
        if target == progress.currentNodeID { inspectCurrentNode(); return }
        isMoving = true
        movement = Task { [weak self] in
            guard let self else { return }
            do {
                for id in route.dropFirst() {
                    try Task.checkCancellation()
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.38)) { self.visualNodeID = id }
                    if !reduceMotion { try await Task.sleep(nanoseconds: 390_000_000) }
                }
                let wasComplete = self.progress.isChapterComplete
#if DEBUG
                let arrived = self.progress.arriveForDebug(at: target)
#else
                let arrived = self.progress.arrive(at: target)
#endif
                guard arrived else { self.cancelMovement(); return }
                self.isMoving = false
                self.save()
                if !wasComplete, self.progress.isChapterComplete { self.refreshMissionProgress() }
                self.inspectCurrentNode()
                self.syncRewards()
            } catch { self.isMoving = false; self.visualNodeID = self.progress.currentNodeID }
        }
    }

    func cancelMovement() {
        movement?.cancel()
        movement = nil
        isMoving = false
        visualNodeID = progress.currentNodeID
    }

    /// Opens the stop's story or event. Road stops show nothing extra.
    func inspectCurrentNode() {
        guard loadError == nil else { return }
        let node = progress.currentNode
        if progress.battle != nil { return }
        if let scene = progress.pendingScenes(at: node.id).first {
            beginStory(scene, queued: false)
            return
        }
        if let event = event(after: node) { presentation = event }
    }

    private func event(after node: ChapterMapNode) -> ChapterMapPresentation? {
        let cleared = progress.clearedNodeIDs.contains(node.id)
        switch node.kind {
        case .road: return nil
        case .treasure: return cleared ? nil : .treasure(node.id)
        case .monster, .boss: return cleared ? nil : .encounter(node.id)
        case .shrine: return progress.hasKey ? nil : .encounter(node.id)
        case .port: return progress.isChapterComplete ? .chapterClear : .encounter(node.id)
        case .village, .camp, .bridge: return .encounter(node.id)
        }
    }

    // MARK: Story

    /// Restores an interrupted scene, or plays the town's opening on first visit.
    func presentStoryIfNeeded() {
        guard loadError == nil, progress.battle == nil, presentation == nil,
              storyPlayback == nil, queuedStory == nil, !isMoving else { return }
        if let bookmark = progress.storyBookmark, let scene = world.scene(bookmark.sceneID) {
            storyPlayback = ChapterMapStoryPlayback(scene: scene, page: bookmark.page, isReplay: false)
        } else if let scene = progress.pendingScenes(at: progress.currentNodeID).first {
            beginStory(scene, queued: false)
        }
    }

    /// A queued scene waits until the current sheet or battle has closed.
    private func beginStory(_ id: String, queued: Bool) {
        guard let scene = world.scene(id), progress.beginScene(id) else { return }
        save()
        guard loadError == nil else { return }
        let playback = ChapterMapStoryPlayback(scene: scene, page: 0, isReplay: false)
        if queued {
            queuedStory = playback
            presentation = nil
        } else {
            storyPlayback = playback
        }
    }

    func replayStory(_ id: String) {
        guard let scene = world.scene(id), progress.isSceneUnlocked(id), progress.battle == nil,
              !isMoving, storyPlayback == nil else { return }
        queuedStory = ChapterMapStoryPlayback(scene: scene, page: 0, isReplay: true)
        storyContinuation = .journal
        presentation = nil
    }

    func advanceStory() {
        guard let playback = storyPlayback else { return }
        if playback.page + 1 < playback.scene.lines.count { setStoryPage(playback.page + 1) }
        else { finishStory() }
    }

    func previousStoryPage() {
        guard let playback = storyPlayback, playback.page > 0 else { return }
        setStoryPage(playback.page - 1)
    }

    private func setStoryPage(_ page: Int) {
        guard var playback = storyPlayback, playback.scene.lines.indices.contains(page) else { return }
        if !playback.isReplay {
            guard progress.setScenePage(page) else { return }
            save()
        }
        playback.page = page
        storyPlayback = playback
    }

    /// Plays the stop's next scene in place, or closes the story and opens
    /// the stop's event. Skipping never grants rewards.
    func finishStory() {
        guard let playback = storyPlayback else { return }
        if playback.isReplay {
            storyPlayback = nil
            return
        }
        progress.finishScene()
        save()
        if let next = progress.pendingScenes(at: progress.currentNodeID).first, let scene = world.scene(next),
           progress.beginScene(next) {
            save()
            storyPlayback = ChapterMapStoryPlayback(scene: scene, page: 0, isReplay: false)
            return
        }
        let node = progress.currentNode
        if node.isBattle && progress.clearedNodeIDs.contains(node.id) {
            storyContinuation = .victory(node.id)
        } else if [.village, .camp].contains(node.kind) {
            // Like the forest's opening, return to the map; resting is one tap away.
            storyContinuation = nil
        } else {
            storyContinuation = event(after: node)
        }
        storyPlayback = nil
    }

    func storyDidDismiss() {
        let continuation = storyContinuation
        storyContinuation = nil
        if loadError == nil { presentation = continuation }
    }

    /// Called after any sheet or the battle cover closes.
    func eventDidDismiss() {
        if let queuedStory {
            self.queuedStory = nil
            storyPlayback = queuedStory
        }
    }

    // MARK: Events

    func openTreasure() {
        guard progress.collectTreasure() else { return }
        save()
        refreshMissionProgress()
        presentation = .reward(progress.currentNodeID)
        AudioManager.shared.playTittleSound()
        syncRewards()
    }

    private func refreshMissionProgress() {
        guard !isPreview, loadError == nil else { return }
        MissionManager.shared.refreshAdventureMissions(userId: accountID)
    }

    func takeKey() {
        guard progress.collectKey() else { return }
        save()
        AudioManager.shared.playTittleSound()
    }

    func rest() {
        applyLatestPlayerStats()
        if progress.rest() { save() }
    }

    func usePotion() { if progress.usePotion() { save() } }

    // MARK: Battle

    func startBattle() -> Bool {
        guard hasLoadedPlayerStats || progress.battle != nil || isPreview else { return false }
        applyLatestPlayerStats()
        let questions = isPreview ? AdventureQuizBank.preview : AdventureQuizBank.questions(for: .itPassport).shuffled()
        guard progress.startBattle(questions: Array(questions.prefix(20))) else {
            battleError = progress.hp == 0 ? "HPが0です。回復してから挑もう。" : "問題を準備できませんでした。もう一度お試しください。"
            return false
        }
        battleError = nil
        save()
        return true
    }

    func answer(_ index: Int) {
#if DEBUG
        let result = StoryDeveloperMode.usesBattleCheats ? progress.answerForDebug(index) : progress.answer(index)
#else
        let result = progress.answer(index)
#endif
        guard let question = progress.battle?.currentQuestion, let correct = result else { return }
        save()
        guard !isPreview, AuthManager.shared.currentUserId == accountID else { return }
        question.recordFirstWeekAnswer(userID: accountID, correct: correct, course: .itPassport)
        AuthManager.shared.recordAnswer(isCorrect: correct)
        if !correct {
            let level = AdventureQuizBank.level(for: .itPassport)
            let answer = IncorrectAnswer(userId: accountID, quizQuestion: question.question, choices: question.choices,
                                         correctAnswerIndex: question.correctAnswerIndex, explanation: question.explanation,
                                         sourceQuizLevel: level.description)
            _ = LocalIncorrectAnswerStore.save(answer, quizLevel: level)
        }
    }

    func nextQuestion() {
        let nodeID = progress.currentNodeID
        if !isPreview, let battle = progress.battle, battle.selectedAnswer != nil,
           battle.enemyHP == 0 || progress.hp == 0 {
            otomoAward = battle.otomoGrowth?.enqueueReward(userID: accountID)
        }
        switch progress.advanceBattle() {
        case .question: break
        case .victory:
            AudioManager.shared.playGameClearSound()
            if !isPreview, AuthManager.shared.currentUserId == accountID {
                AuthManager.shared.recordStoryCompleted(isBoss: nodeID == ChapterMapWorld.bossNodeID)
            }
            if let scene = progress.pendingScenes(at: nodeID).first {
                beginStory(scene, queued: true)
            } else {
                presentation = .victory(nodeID)
            }
        case .defeat:
            visualNodeID = progress.currentNodeID
            selectedNodeID = progress.currentNodeID
            presentation = .defeat
        case .unavailable: return
        }
        applyLatestPlayerStats()
        save()
        syncRewards()
    }

    func retreat() {
        progress.retreat()
        applyLatestPlayerStats()
        visualNodeID = progress.currentNodeID
        selectedNodeID = progress.currentNodeID
        save()
        presentation = nil
    }

    // MARK: Rewards

    /// Coins are acknowledged only after the idempotent reward transaction
    /// succeeds; retries reuse the same chapter/stop key.
    func syncRewards() {
        guard !isPreview, loadError == nil, !isDeliveringRewards,
              AuthManager.shared.currentUserId == accountID,
              ConnectivityMonitor.shared.isConnected,
              let id = progress.pendingRewardIDs.first,
              let node = world.node(id) else { return }
        isDeliveringRewards = true
        rewardMessage = nil
        let attempt = UUID()
        rewardAttempt = attempt
        rewardTimeout?.cancel()
        rewardTimeout = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 15_000_000_000)
            guard !Task.isCancelled, let self, self.rewardAttempt == attempt else { return }
            self.isDeliveringRewards = false
            self.rewardMessage = "報酬は保管されています。接続後に受け取れます。"
            self.rewardAttempt = UUID()
        }
        AuthManager.shared.grantRewardBundle(idempotencyKey: world.rewardKey(for: id), coinAmount: progress.rewardCoins(for: id), itemRewards: [],
                                                   experienceAmount: progress.rewardExperience(for: id)) { [weak self] success in
            Task { @MainActor in
                guard let self, self.rewardAttempt == attempt else { return }
                self.rewardTimeout?.cancel()
                self.isDeliveringRewards = false
                guard AuthManager.shared.currentUserId == self.accountID else { return }
                if success {
                    self.progress.acknowledgeReward(id)
                    self.save()
                    self.syncRewards()
                } else {
                    self.rewardMessage = "報酬は保管されています。もう一度受け取れます。"
                }
            }
        }
    }
}
