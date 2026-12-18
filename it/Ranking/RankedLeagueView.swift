import SwiftUI

struct RankedLeagueView: View {
    @ObservedObject private var auth = AuthManager.shared

    var body: some View {
        RankedLeagueScreen()
            .id(auth.currentUserId)
    }
}

private struct RankedLeagueScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var connectivity = ConnectivityMonitor.shared
    @StateObject private var interstitial = Interstitial()
    @State private var lobby: LeagueLobby?
    @State private var lobbyRefreshID = 0
    @State private var run: LeagueQuizRun?
    @State private var error: String?
    @State private var isWorking = false
    @State private var battle: LeagueBattle?
    @State private var battleStandings: LeagueStandings?
    @State private var showingBattle = false
    @State private var showingResult = false
    @State private var lobbyRanking: LeagueLeaderboard.PersonalStanding?
    @State private var rankingBeforeBattle: LeagueLeaderboard.PersonalStanding?
    @State private var showCancel = false
    @State private var searchPhase: LeagueSearchPhase?
    @State private var needsForfeit = false
    @State private var isFinishingBattle = false
    /// 対戦直後の結果だけ効果音や紙吹雪で祝い、ロビーから見返したときは静かに表示する。
    @State private var celebratesResult = false
    @State private var pendingDefenseReport: LeagueDefenseReport?
    @State private var presentedDefenseReport: LeagueDefenseReport?
    @State private var deferredDefenseReportID: String?

    private let service = RankedLeagueService()
    private let adPresenter = AdViewControllerRepresentable()

    var body: some View {
        Group {
            if needsForfeit {
                forfeitContent
            } else if let battle, let result = battle.result, showingResult {
                LeagueResultScreen(
                    battle: battle, result: result, rankingBeforeBattle: rankingBeforeBattle, loadRanking: loadLatestLeaderboard,
                    celebrates: celebratesResult, isWorking: isWorking,
                    searchAgain: {
                        showingResult = false
                        Task { await begin() }
                    },
                    backToLobby: closeBattle
                )
                .id(battle.id)
            } else if let battle, showingBattle {
                LeagueBattleExercise(
                    battle: battle, isWorking: isWorking, error: error,
                    answer: answer, useSkill: useSkill, goBack: closeBattle,
                    forfeit: { showCancel = true }, finish: showBattleResult
                )
                .id(battle.id)
                .allowsHitTesting(!isFinishingBattle)
                .accessibilityHidden(isFinishingBattle)
            } else if lobby == nil && (isWorking || error == nil) {
                LeagueArenaLoadingView()
            } else {
                VStack(spacing: 0) {
                    header
                    ScrollView {
                        VStack(spacing: 16) {
                            if let searchPhase, let lobby {
                                searchContent(phase: searchPhase, standings: displayedStandings(lobby))
                            } else {
                                homeContent
                            }
                            if let error {
                                Label(error, systemImage: "exclamationmark.circle")
                                    .leagueFont(14)
                                    .foregroundStyle(LeagueLobbyPalette.opponentHP)
                                    .accessibilityAddTraits(.updatesFrequently)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .frame(maxWidth: 640)
                        .frame(maxWidth: .infinity)
                    }
                    .refreshable { if searchPhase == nil { await refresh() } }

                    if searchPhase != nil {
                        searchFooter
                    } else if let lobby {
                        VStack(spacing: 8) {
                            primaryAction(hasCompanion: lobby.hasCompanion)
                        }
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 12)
                        .frame(maxWidth: 640)
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .background(adPresenter)
        .background(LeagueLobbyPalette.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .questScreen(showingResult ? .leagueResult : (showingBattle ? .leagueBattle : .league))
        .accessibilityHidden(hidesBattleInAppSwitcher)
        .overlay {
            if hidesBattleInAppSwitcher { LeagueLobbyPalette.background.ignoresSafeArea() }
        }
        .task(id: lobbyRefreshID) { await refresh() }
        .fullScreenCover(item: $presentedDefenseReport) { report in
            LeagueDefenseNotice(report: report, acknowledge: {
                report.markRead()
                pendingDefenseReport = nil
                presentedDefenseReport = nil
            }, later: {
                deferredDefenseReportID = report.id
                presentedDefenseReport = nil
            })
        }
        .onChange(of: canPreloadBattleAd) { canPreload in
            if canPreload { interstitial.preloadBattleAd() }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background {
                deferredDefenseReportID = nil
                forfeitBattle()
            } else if phase == .active {
                Task {
                    if needsForfeit { await settleForfeit() }
                    else { await refresh() }
                }
            }
        }
        .onDisappear { forfeitBattle() }
        .alert("対戦を終了しますか？", isPresented: $showCancel) {
            Button("対戦をやめる", role: .destructive) { forfeitBattle() }
            Button("対戦に戻る", role: .cancel) {}
        } message: {
            Text("途中離脱すると敗北となり、最大10 LP減ります。")
        }
    }

    private var hidesBattleInAppSwitcher: Bool {
        scenePhase != .active && (showingBattle || searchPhase != nil)
    }

    private var canPreloadBattleAd: Bool {
        showingBattle && battle?.status == .active && appState.shouldShowAds && connectivity.isConnected
    }

    private var forfeitContent: some View {
        VStack(spacing: 16) {
            if isWorking || error == nil {
                ProgressView("途中離脱の結果を確認中…")
                    .tint(LeagueLobbyPalette.gold)
            } else if let error {
                Text(error)
                    .leagueFont(14)
                Button("再読み込み") { Task { await settleForfeit() } }
                    .buttonStyle(LeagueGoldButtonStyle())
                Button("ホームに戻る") { dismiss() }
                    .frame(minHeight: 44)
            }
        }
        .multilineTextAlignment(.center)
        .padding(20)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button {
                generateHapticFeedback()
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 44, height: 44)
                    .background(LeagueLobbyPalette.surface, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(searchPhase != nil)
            .opacity(searchPhase == nil ? 1 : 0)
            .accessibilityHidden(searchPhase != nil)
            .accessibilityLabel("ホームに戻る")
            Text("リーグ戦")
                .leagueFont(20, weight: .heavy)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            LeagueHelpButton()
                .frame(width: 44, height: 44)
                .background(LeagueLobbyPalette.surface, in: Circle())
                .opacity(searchPhase == nil ? 1 : 0)
                .disabled(searchPhase != nil)
                .accessibilityHidden(searchPhase != nil)
        }
        .frame(maxWidth: 640)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var homeContent: some View {
        if let lobby {
            LeagueRankCard(
                rank: displayedStandings(lobby).rank, lp: Double(displayedStandings(lobby).lp),
                progress: displayedStandings(lobby).progress, caption: displayedStandings(lobby).promotionCaption
            )

            LeagueHomeRankingCard(load: loadLatestLeaderboard)
                .id(lobby.latest?.id)
            if let report = pendingDefenseReport, report.isUnread() {
                Button {
                    presentedDefenseReport = report
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "shield.checkered")
                        Text("未確認の防衛結果 \(report.rows.count)件")
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                    }
                    .leagueFont(14, weight: .bold)
                    .foregroundStyle(LeagueLobbyPalette.gold)
                    .padding(14)
                    .background(LeagueLobbyPalette.surface, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("leagueDefense.unread")
            }
            NavigationLink {
                LeagueHistoryScreen(load: service.history)
            } label: {
                LeagueHomeHistoryLabel(latest: lobby.latest)
            }
            .buttonStyle(.plain)
            if let battle, let result = battle.result {
                Button {
                    celebratesResult = false
                    showingResult = true
                } label: {
                    VStack(spacing: 8) {
                        LeagueResultCard(result: result, opponent: battle.opponent.profile, defense: false, usesLearningScore: false)
                        if battle.forfeited {
                            Text("途中離脱により敗北しました")
                                .leagueFont(13)
                                .foregroundStyle(LeagueLobbyPalette.secondary)
                        }
                        Label("前回の対戦結果", systemImage: "chevron.right")
                            .leagueFont(14, weight: .bold)
                            .foregroundStyle(LeagueLobbyPalette.goldText)
                            .frame(minHeight: 44)
                    }
                }
                .buttonStyle(.plain)
                .disabled(isWorking)
            } else if battle == nil, let run, let result = run.result, let opponent = run.opponent {
                LeagueResultCard(result: result, opponent: opponent, defense: run.defense,
                                 usesLearningScore: run.usesLearningScore == true)
                if !run.review.isEmpty {
                    LeagueQuizReview(questions: run.review)
                }
            }

        } else if error != nil {
            Button("再読み込み") { Task { await refresh() } }
                .buttonStyle(LeagueGoldButtonStyle())
        }
    }

    private func displayedStandings(_ lobby: LeagueLobby) -> LeagueStandings {
        battleStandings ?? lobby.standings
    }

    private func loadLatestLeaderboard() async throws -> LeagueLeaderboard {
        let leaderboard = try await fetchLeagueLeaderboard()
        try Task.checkCancellation()
        lobbyRanking = leaderboard.personal
        return leaderboard
    }

    @ViewBuilder
    private func primaryAction(hasCompanion: Bool) -> some View {
        if hasCompanion {
            Text("対戦中にアプリを離れると敗北になります")
                .leagueFont(13)
                .foregroundStyle(LeagueLobbyPalette.secondary)
            Button {
                generateHapticFeedback()
                Task { await begin() }
            } label: {
                Label { Text("対戦相手を探す") } icon: { LeagueSwordIcon() }
            }
                .buttonStyle(LeagueGoldButtonStyle())
                .disabled(isWorking)
        } else {
            Text("ホームで代表のおともを選ぶと参加できます")
                .leagueFont(14)
                .foregroundStyle(LeagueLobbyPalette.secondary)
        }
    }

    private func refresh() async {
        guard scenePhase == .active, !showingBattle, !showingResult, !needsForfeit else { return }
        await perform {
            try await loadLobby()
        }
        await loadDefenseReport()
    }

    private func loadDefenseReport() async {
        guard scenePhase == .active, !showingBattle, !showingResult, !needsForfeit,
              presentedDefenseReport == nil, let userID = auth.currentUserId else { return }
        do {
            let report = try await LeagueDefenseReport.load(for: userID, loadPage: service.history)
            guard !Task.isCancelled, auth.currentUserId == userID else { return }
            pendingDefenseReport = report
            if let report, report.id != deferredDefenseReportID,
               scenePhase == .active, !showingBattle, !showingResult, !needsForfeit {
                presentedDefenseReport = report
            }
        } catch {
            // The existing history remains available; retry the report on the next lobby refresh.
        }
    }

    private func loadLobby() async throws {
        let userId = auth.currentUserId
        let updated = try await service.lobby()
        try Task.checkCancellation()
        guard let userId, auth.currentUserId == userId else { return }
        lobby = updated
        run = updated.run
        battleStandings = nil
        battle = updated.battle
        if let battle = updated.battle, let latest = updated.latest, latest.id == battle.id {
            recordMissionResult(battle, userId: userId, finishedAt: min(latest.finishedAt, Date()))
        }
    }

    private func begin() async {
        guard scenePhase == .active, !isWorking, !needsForfeit, !showingBattle else { return }
        var receivedStart = false
        await perform {
            searchPhase = .searching
            defer { searchPhase = nil }
            let started = try await service.begin(requestID: UUID())
            receivedStart = true
            if battle?.id != started.battle.id {
                rankingBeforeBattle = started.battle.turn == 1 && lobbyRanking?.lp == started.standings.lp ? lobbyRanking : nil
            }
            updateBattle(started)
            guard !needsForfeit else { return }
            guard started.battle.status == .active else {
                showBattleResult()
                return
            }
            searchPhase = .matched
            if !reduceMotion { try await Task.sleep(for: .milliseconds(950)) }
            if !needsForfeit { showingBattle = true }
        }
        if needsForfeit {
            if !receivedStart { battle = nil }
            await settleForfeit()
        }
    }

    private func searchContent(phase: LeagueSearchPhase, standings: LeagueStandings) -> some View {
        VStack(spacing: 16) {
            LeagueLobbyRank(standings: standings)
            LeagueSearchHeadline(phase: phase)
            LeagueMatchStage(
                playerAvatar: battle?.player.avatarName ?? auth.avatars.first(where: { $0.usedFlag == 1 })?.name,
                opponent: phase == .matched ? battle?.opponent.profile : nil,
                phase: phase
            )
        }
    }

    private var searchFooter: some View {
        ProgressView()
            .tint(LeagueLobbyPalette.gold)
            .frame(maxWidth: .infinity, minHeight: 60)
            .accessibilityLabel(searchPhase == .matched ? "対戦を準備しています" : "対戦相手を検索中")
    }

    private func updateBattle(_ update: LeagueBattleUpdate) {
        battle = update.battle
        battleStandings = update.standings
    }

    private func answer(_ battle: LeagueBattle, choice: Int) async -> LeagueBattle? {
        let owner = auth.currentUserId
        let updated = await playBattleAction { try await service.answer(battle, choice: choice) }
        if let owner, owner == auth.currentUserId, let turn = updated?.lastTurn, turn.selected == choice {
            let question = QuizQuestion(question: turn.prompt, choices: turn.choices, correctAnswerIndex: turn.correctAnswerIndex,
                                        explanation: turn.explanation)
            OtomoWeekExperiment.shared.recordAnswer(userID: owner, question: question, correct: turn.correct)
        }
        return updated
    }

    private func useSkill(_ battle: LeagueBattle) async -> LeagueBattle? {
        await playBattleAction { try await service.useSkill(battle) }
    }

    private func playBattleAction(_ action: () async throws -> LeagueBattleUpdate) async -> LeagueBattle? {
        guard scenePhase == .active, !needsForfeit, let userId = auth.currentUserId else { return nil }
        var updatedBattle: LeagueBattle?
        await perform {
            let update = try await action()
            guard auth.currentUserId == userId else { return }
            updateBattle(update)
            recordMissionResult(update.battle, userId: userId, finishedAt: Date())
            updatedBattle = update.battle
        }
        if needsForfeit {
            await settleForfeit()
            return nil
        }
        return updatedBattle
    }

    private func recordMissionResult(_ battle: LeagueBattle, userId: String, finishedAt: Date) {
        guard !battle.forfeited, let result = battle.result else { return }
        let types: [MissionType] = result.outcome == .won ? [.leagueBattle, .leagueWin] : [.leagueBattle]
        MissionManager.shared.recordEvent("league-\(battle.id)", types: types, userId: userId, occurredAt: finishedAt)
    }

    @MainActor
    private func showBattleResult() {
        guard let battle, battle.result != nil, !showingResult, !isFinishingBattle else { return }
        guard showingBattle, scenePhase == .active, !needsForfeit, !battle.forfeited,
              battle.lastTurn != nil || battle.lastSkillTurn != nil else {
            revealBattleResult()
            return
        }
        isFinishingBattle = true
        interstitial.presentAfterBattle(surface: "ranked_league", from: adPresenter.viewController) {
            self.revealBattleResult()
        }
    }

    private func revealBattleResult() {
        celebratesResult = true
        showingBattle = false
        showingResult = true
        isFinishingBattle = false
    }

    private func closeBattle() {
        if battle?.status == .active {
            showCancel = true
            return
        }
        showingResult = false
        showingBattle = false
        lobbyRefreshID += 1
    }

    private func forfeitBattle() {
        guard !needsForfeit, searchPhase != nil || battle?.status == .active else { return }
        needsForfeit = true
        showCancel = false
        showingBattle = false
        Task { await settleForfeit() }
    }

    private func settleForfeit() async {
        guard needsForfeit else { return }
        await perform {
            if let battle, battle.status == .active {
                do {
                    updateBattle(try await service.forfeit(battle))
                } catch let failure as RankedLeagueService.Failure where failure.message == "MATCH_CHANGED" {
                    try await loadLobby()
                }
            } else if battle?.result == nil {
                try await loadLobby()
            }
            showBattleResult()
            needsForfeit = false
        }
    }

    private func perform(_ operation: () async throws -> Void) async {
        guard !isWorking else { return }
        isWorking = true
        error = nil
        defer { isWorking = false }
        do {
            try await operation()
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
    }
}

private struct LeagueBattleExercise: View {
    let battle: LeagueBattle
    let isWorking: Bool
    let error: String?
    let answer: (LeagueBattle, Int) async -> LeagueBattle?
    let useSkill: (LeagueBattle) async -> LeagueBattle?
    let goBack: () -> Void
    let forfeit: () -> Void
    let finish: () -> Void

    @ObservedObject private var auth = AuthManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingSettings = false
    @State private var showingHelp = false
    @State private var isExplanationOn = true
    @State private var showingExplanationAlert = false
    @State private var actionStart: LeagueBattle?
    @State private var feedback: LeagueBattle.Turn?
    @State private var lungeID: UUID?
    @State private var impact: QuizAttackImpact?
    @State private var skillActivation: OtomoSkillActivation?
    @State private var showingExplanation = false
    @State private var answerAttempt = 0

    private var busy: Bool { isWorking || actionStart != nil || feedback != nil }
    private var questionIndex: Int { actionStart?.turn ?? battle.turn }
    private var isShowingOverlay: Bool { showingSettings || showingHelp || showingExplanation }
    private var canPlay: Bool {
        !busy && !isShowingOverlay && scenePhase == .active && battle.status == .active
    }
    private var canActivateSkill: Bool {
        canPlay && battle.skill?.canUseChargedAttack == true
    }
    private var showsExercise: Bool { busy || battle.status == .active }
    private var displayedBattle: LeagueBattle {
        if impact == nil, skillActivation == nil, let actionStart { return actionStart }
        return battle
    }
    private var displayedSkillActivation: OtomoSkillActivation? {
        skillActivation ?? (battle.turn == 1 && battle.lastSkillTurn == nil ? battle.skill?.activation : nil)
    }

    var body: some View {
        ZStack {
            QuizBackgroundView(
                imageName: LeagueRankArtwork.forRank(battle.startingRank).background.rawValue,
                isMotionEnabled: !isShowingOverlay
            )
            Group {
                if showsExercise {
                    exercise
                } else {
                    finishedContent
                }
            }
            .accessibilityHidden(isShowingOverlay)
            .allowsHitTesting(!isShowingOverlay)

            if showingSettings {
                settings
            } else if showingExplanation, let feedback {
                explanation(feedback)
            }
        }
        .onAppear {
            if battle.result != nil { finish() }
        }
        .onChange(of: showsExercise) { playing in
            if !playing && battle.result != nil { finish() }
        }
        .alert("リーグ戦の遊び方", isPresented: $showingHelp) {
            Button("クイズに戻る", role: .cancel) {}
        } message: {
            Text(helpMessage)
        }
    }

    private var helpMessage: String {
        let rules = "正解すると相手を攻撃し、誤答すると反撃を受けます。先にHPが0になった側が負けです。対戦中にアプリを離れたり、対戦をやめたりすると途中離脱になります。"
        guard let skill = battle.skill?.name else { return rules }
        let details = skill.details
        return """
        \(rules)

        \(battle.player.avatarName)のスキル「\(details.title)」
        \(details.description)
        追撃スキルが溜まったら、回答前にHPバー右端の「発動」をタップします。回復やダメージ軽減などは条件を満たすと自動で発動します。
        """
    }

    private var finishedContent: some View {
        VStack(spacing: 8) {
            header
            Spacer()
            if battle.result != nil {
                ProgressView().tint(.white).accessibilityLabel("対戦結果を表示中")
            } else {
                Text("対戦の回答期限が過ぎました")
                    .leagueFont(18, weight: .bold)
                    .padding(14)
                    .background(LeagueLobbyPalette.surface, in: RoundedRectangle(cornerRadius: 14))
            }
            Spacer()
            Button("リーグ戦ホームに戻る", action: goBack)
                .buttonStyle(LeagueGoldButtonStyle())
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
        }
        .frame(maxWidth: 700)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var settings: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            ModalView(
                isSoundOn: $isExplanationOn, isPresented: $showingSettings,
                isPresenting: .constant(true), audioManager: AudioManager.shared,
                showHomeModal: $showingSettings, tutorialNum: .constant(0),
                pauseTimer: {}, resumeTimer: {}, userFlag: $auth.userFlag,
                exitTitle: "対戦をやめる", exitIcon: "flag.fill",
                onExit: {
                    showingSettings = false
                    forfeit()
                },
                onHelp: { showingHelp = true }, isPauseMenu: false
            )
        }
        .fontWeight(.bold)
        .accessibilityAddTraits(.isModal)
    }

    private var header: some View {
        PracticeBattleHeader(menuLabel: "対戦メニュー", isMenuDisabled: busy || battle.status != .active) {
            generateHapticFeedback()
            AudioManager.shared.playSound()
            showingSettings = true
        } status: {
            if showsExercise {
                let hp = displayedBattle.opponentHP
                PracticeEnemyHealthPanel(hp: hp, maximum: battle.opponent.maxHP,
                                         title: battle.opponent.name, accessibilityLabel: "\(battle.opponent.name)のHP")
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: hp)
            } else {
                Spacer()
            }
            if isWorking {
                ProgressView().tint(.white).accessibilityLabel("通信中")
            }
        }
    }

    private var exercise: some View {
        GeometryReader { geometry in
            let metrics = QuizBattleLayoutMetrics(availableHeight: geometry.size.height, isPad: isIPad())
            let stageHeight = metrics.passportStageHeight(topInset: geometry.safeAreaInsets.top,
                                                          bottomInset: geometry.safeAreaInsets.bottom)
            QuizBattleScrollView(questionIndex: questionIndex) {
                PracticeBattleLayout(metrics: metrics, groundedStageHeight: stageHeight, keepsGroundedStage: true) {
                    header
                    PracticeBattleStage(isGrounded: true) { size in
                        opponent(size: size)
                    }
                    QuestionCardView(
                        question: feedback?.prompt ?? (actionStart ?? battle).question?.prompt ?? "",
                        selectedAnswerIndex: feedback?.selected, correctAnswerIndex: feedback?.correctAnswerIndex,
                        maximumHeight: .infinity
                    )
                    .overlay(alignment: .top) {
                        if let deadline = (actionStart ?? battle).expiresAtMillis {
                            VStack(spacing: 0) {
                                TimelineView(.periodic(from: .now, by: 1)) { context in
                                    let remaining = max(0, Int(ceil(deadline / 1_000 - context.date.timeIntervalSince1970)))
                                    PracticeQuestionTimer(remainingSeconds: remaining, totalSeconds: 15 * 60)
                                }
                                .frame(height: 5)
                                Spacer(minLength: 0)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                            .allowsHitTesting(false)
                        }
                    }
                    .padding(.horizontal, 16)
                    playerStatus
                        .zIndex(1)
                    answers
                }
            }
        }
    }

    private var playerStatus: some View {
        let hp = displayedBattle.playerHP
        let skill = displayedBattle.skill
        return VStack(spacing: 8) {
            PracticeAllyHealthPanel(hp: hp, maximum: battle.player.maxHP, shield: skill?.shield ?? 0) {
                OtomoBattlePortrait(
                    name: battle.player.avatarName, skill: skill?.name, progress: skill?.attackGaugeProgress,
                    isReady: skill?.canUseChargedAttack == true, allowsActivation: canActivateSkill,
                    onActivate: activateSkill, joinsHealthTrack: true, isMotionEnabled: !isShowingOverlay
                )
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: hp)
            .overlay {
                OtomoSkillOverlay(activation: displayedSkillActivation, placement: .player,
                                  isEnabled: !isShowingOverlay)
            }
            .overlay {
                if let impact, feedback?.correct == false {
                    QuizPlayerDamageEffectView(sequence: questionIndex, damage: impact.damage,
                                               isMotionEnabled: !isShowingOverlay)
                        .offset(y: 15)
                }
            }
            if let error {
                Label(error, systemImage: "exclamationmark.circle")
                    .leagueFont(13)
                    .padding(10)
                    .background(LeagueLobbyPalette.surface, in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(.horizontal, 16)
    }

    private var answers: some View {
        let choices = feedback?.choices ?? (actionStart ?? battle).question?.choices ?? []
        return AnswerSelectionView(choices: choices, correctAnswerIndex: feedback?.correctAnswerIndex,
                                   canSelect: { _ in canPlay }) { choice in
            guard canPlay else { return }
            let current = battle
            actionStart = current
            Task { await resolveAnswer(current, choice: choice) }
        }
        .id(questionIndex)
        .id(answerAttempt)
        .disabled(!canPlay)
        .accessibilityIdentifier("league.battle.answers")
    }

    @ViewBuilder
    private func opponent(size: CGFloat) -> some View {
        let name = battle.opponent.avatarName
        let image = OtomoArtwork.imageName(for: name)
        PracticeGroundedMonsterStage(imageName: image, size: size, showsShadow: displayedBattle.opponentHP > 0,
                                     measuresFooting: true) {
            if UIImage(named: image) != nil {
                QuizMonsterImpactView(
                    imageName: image, width: size, impact: feedback?.correct == true ? impact : nil,
                    isIdleEnabled: !busy && battle.status == .active,
                    motionStyle: .learningStyle(for: image), allowsHopping: true,
                    lungeID: lungeID, isMotionEnabled: !isShowingOverlay, usesPoseArtwork: true
                )
            } else {
                LeagueOtomoImage(name: name).frame(width: size, height: size)
            }
        }
        .accessibilityLabel("\(battle.opponent.name)のおとも、\(name)")
        .overlay {
            OtomoSkillOverlay(activation: displayedSkillActivation, placement: .enemy,
                              isEnabled: !isShowingOverlay)
        }
    }

    private func explanation(_ feedback: LeagueBattle.Turn) -> some View {
        func choice(at index: Int) -> String {
            feedback.choices.indices.contains(index) ? feedback.choices[index] : ""
        }

        return ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            ModalExplanationView(
                isPresented: $showingExplanation, selectedAnswerIndex: .constant(feedback.selected),
                showAlert: .constant(false), audioManager: AudioManager.shared,
                question: feedback.prompt,
                userAnswer: choice(at: feedback.selected), correctAnswer: choice(at: feedback.correctAnswerIndex),
                explanation: feedback.explanation,
                currentQuizIndex: .constant(questionIndex), userFlag: $auth.userFlag,
                pauseTimer: {}, startTimer: {},
                continueTitle: battle.status == .active ? "次の問題へ" : "対戦結果を見る",
                onContinue: clearFeedback,
                onHideExplanation: { showingExplanationAlert = true },
                isCorrect: feedback.correct
            )
        }
        .fontWeight(.bold)
        .accessibilityAddTraits(.isModal)
        .alert("解説を非表示にしました", isPresented: $showingExplanationAlert) {
            Button("OK", action: clearFeedback)
        } message: {
            Text("設定画面で切り替えることができます。")
        }
    }

    @MainActor
    private func resolveAnswer(_ current: LeagueBattle, choice: Int) async {
        guard let updated = await answer(current, choice), scenePhase == .active, updated.turn == current.turn + 1,
              let turn = updated.lastTurn else {
            answerAttempt += 1
            clearFeedback()
            return
        }
        feedback = turn
        if !turn.correct { lungeID = UUID() }
        if turn.correct { AudioManager.shared.playCorrectSound() }
        else { AudioManager.shared.playUnCorrectSound() }

        if !reduceMotion { try? await Task.sleep(for: .seconds(QuizMonsterLungeTiming.impactDelay)) }
        guard scenePhase == .active else {
            clearFeedback()
            return
        }
        impact = QuizAttackImpact(damage: turn.correct ? turn.dealt : turn.received,
                                  isBoosted: false, sequence: current.turn)
        skillActivation = updated.skill?.activation
        if turn.correct {
            impact?.playHaptic()
            AudioManager.shared.playAttackSound()
        } else {
            AudioManager.shared.playMonsterAttackSound()
        }

        if !reduceMotion || skillActivation != nil {
            let defeatedOpponent = updated.status == .won && skillActivation == nil
            let impactDuration: Duration = defeatedOpponent ? .milliseconds(300)
                : (skillActivation == nil ? .milliseconds(700) : .milliseconds(1000))
            try? await Task.sleep(for: impactDuration)
        }
        if auth.userFlag == 0 { showingExplanation = true }
        else { clearFeedback() }
    }

    private func activateSkill() {
        guard canActivateSkill else { return }
        let current = battle
        actionStart = current
        generateHapticFeedback()
        Task {
            defer { clearFeedback() }
            guard let updated = await useSkill(current), scenePhase == .active,
                  updated.lastSkillTurn == current.turn,
                  let activation = updated.skill?.activation else { return }
            skillActivation = activation
            AudioManager.shared.playAttackSound()
            try? await Task.sleep(for: .milliseconds(1000))
        }
    }

    private func clearFeedback() {
        showingExplanation = false
        feedback = nil
        lungeID = nil
        impact = nil
        skillActivation = nil
        actionStart = nil
    }
}

private struct LeagueQuizReview: View {
    let questions: [LeagueQuizRun.Review]

    var body: some View {
        DisclosureGroup("回答と解説を見る") {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(questions.indices, id: \.self) { index in
                    let question = questions[index]
                    if question.choices.indices.contains(question.correctAnswerIndex),
                       question.choices.indices.contains(question.selected) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("\(index + 1). \(question.prompt)")
                                .leagueFont(15, weight: .bold)
                            Text("あなたの回答：\(question.choices[question.selected])")
                            Text("正解：\(question.choices[question.correctAnswerIndex])")
                                .foregroundStyle(LeagueLobbyPalette.playerHP)
                            Text(question.explanation)
                                .foregroundStyle(LeagueLobbyPalette.secondary)
                        }
                        .leagueFont(14)
                    }
                }
            }
            .padding(.top, 10)
        }
        .tint(LeagueLobbyPalette.goldText)
        .padding(14)
        .background(LeagueLobbyPalette.surface, in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct LeagueOpponentLabel: View {
    let profile: LeagueProfile

    var body: some View {
        HStack(spacing: 9) {
            LeagueOtomoImage(name: profile.avatarName)
                .frame(width: 38, height: 38)
            Text(profile.name)
                .leagueFont(15, weight: .bold)
        }
    }
}

private struct LeagueResultCard: View {
    let result: LeagueQuizResult
    let opponent: LeagueProfile
    let defense: Bool
    let usesLearningScore: Bool

    var body: some View {
        VStack(spacing: 7) {
            Text(defense ? "防衛結果 · \(result.outcome.title)" : result.outcome.title)
                .leagueFont(23, weight: .heavy)
            LeagueOpponentLabel(profile: opponent)
            if let correct = result.correct, let opponentCorrect = result.opponentCorrect {
                Text("あなた \(correct) 対 \(opponentCorrect) \(opponent.name)")
                    .leagueFont(14)
                    .foregroundStyle(LeagueLobbyPalette.secondary)
            } else if let hp = result.remainingHP, let opponentHP = result.opponentRemainingHP {
                Text("残りHP　あなた \(hp) ／ \(opponent.name) \(opponentHP)")
                    .leagueFont(14)
                    .foregroundStyle(LeagueLobbyPalette.secondary)
            }
            if usesLearningScore {
                Text(defense ? "あなたのスコアは学習時の正答率から換算" : "\(opponent.name)のスコアは学習時の正答率から換算")
                    .leagueFont(12)
                    .foregroundStyle(LeagueLobbyPalette.secondary)
            }
            Text(leagueLPLabel(result.lpChange))
                .leagueFont(18, weight: .heavy)
                .foregroundStyle(leagueLPColor(result.lpChange))
            Text("\(result.lpBefore) → \(result.lpAfter) LP")
                .leagueFont(14, weight: .bold)
            if LeagueStandings.rank(for: result.lpBefore) != LeagueStandings.rank(for: result.lpAfter) {
                let rank = LeagueStandings.title(for: LeagueStandings.rank(for: result.lpAfter))
                Text(result.lpChange > 0 ? "\(rank)に昇格" : "\(rank)に降格")
                    .leagueFont(14, weight: .bold)
                    .foregroundStyle(leagueLPColor(result.lpChange))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(LeagueLobbyPalette.surface, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

private struct LeagueHomeRankingCard: View {
    let load: () async throws -> LeagueLeaderboard
    var previousPosition: Int? = nil
    var resultLP: Int? = nil

    @State private var leaderboard: LeagueLeaderboard?
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            NavigationLink {
                LeagueLeaderboardScreen(load: load)
            } label: {
                HStack {
                    Text("リーグランキング").leagueFont(15, weight: .heavy)
                    Spacer()
                    rankingScope.leagueFont(12, weight: .bold)
                    Image(systemName: "chevron.right").font(.caption)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(rankingLinkLabel)

            if let leaderboard, !leaderboard.rows.isEmpty {
                HStack(spacing: 8) {
                    Text("順位").frame(width: 50)
                    Text("プレイヤー")
                    Spacer()
                    Text("LP")
                }
                .leagueFont(11, weight: .bold)
                .foregroundStyle(LeagueLobbyPalette.secondary)
                .accessibilityHidden(true)
                Rectangle().fill(LeagueLobbyPalette.track).frame(height: 1).accessibilityHidden(true)
                let nearby = leaderboard.rows.firstIndex(where: \.isCurrentUser).map { max(0, $0 - 2) } ?? 0
                ForEach(leaderboard.rows.dropFirst(nearby).prefix(5)) { entry in
                    HStack(spacing: 8) {
                        Text("\(entry.position.formatted())位").frame(width: 50)
                        if let avatarName = entry.avatarName {
                            LeagueOtomoImage(name: avatarName).frame(width: 27, height: 27)
                        }
                        Text(entry.isCurrentUser ? "あなた" : entry.name).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(entry.lp.formatted())
                    }
                    .leagueFont(14, weight: .heavy)
                    .padding(.vertical, 4)
                    .foregroundStyle(entry.isCurrentUser ? LeagueLobbyPalette.goldText : .white)
                    .background(
                        entry.isCurrentUser ? LeagueLobbyPalette.gold.opacity(0.14) : .clear,
                        in: RoundedRectangle(cornerRadius: 8)
                    )
                    .accessibilityElement(children: .combine)
                }
                if let personal = leaderboard.personal, !leaderboard.rows.contains(where: \.isCurrentUser) {
                    Text("あなた：\(personal.position.formatted())位 · \(personal.lp.formatted()) LP")
                        .leagueFont(13, weight: .bold)
                        .foregroundStyle(LeagueLobbyPalette.goldText)
                }
            } else if leaderboard != nil {
                Text("LPを獲得すると順位が表示されます")
                    .leagueFont(13)
                    .foregroundStyle(LeagueLobbyPalette.secondary)
            } else if failed {
                Button("順位を再読み込み") { Task { await refresh() } }
                    .buttonStyle(.plain)
                    .leagueFont(13, weight: .bold)
                    .foregroundStyle(LeagueLobbyPalette.goldText)
                    .frame(minHeight: 44)
            } else {
                ProgressView("ランキングを読み込み中…").tint(LeagueLobbyPalette.gold)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LeagueLobbyPalette.surface, in: RoundedRectangle(cornerRadius: 20))
        .task { await refresh() }
    }

    private var positionChange: (before: Int, after: Int)? {
        if let previousPosition, let personal = leaderboard?.personal,
           personal.lp == resultLP, personal.position != previousPosition {
            return (previousPosition, personal.position)
        }
        return nil
    }

    private var rankingLinkLabel: String {
        if let change = positionChange {
            return "リーグランキング。順位が\(change.before.formatted())位から\(change.after.formatted())位になりました"
        }
        return "リーグランキングをすべて見る"
    }

    @ViewBuilder
    private var rankingScope: some View {
        if let change = positionChange {
            Text("\(change.before.formatted())位 → \(change.after.formatted())位")
                .foregroundStyle(change.after < change.before ? LeagueLobbyPalette.playerHP : LeagueLobbyPalette.opponentHP)
        } else {
            Text("全体").foregroundStyle(LeagueLobbyPalette.secondary)
        }
    }

    private func refresh() async {
        failed = false
        do {
            leaderboard = try await load()
        } catch {
            guard !Task.isCancelled else { return }
            failed = true
        }
    }
}

private struct LeagueHomeHistoryLabel: View {
    let latest: LeagueHistoryRecord?

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("対戦履歴").leagueFont(14, weight: .heavy)
                if let latest {
                    Text("\(latest.defense ? "防衛" : "対戦") · \(latest.result.outcome.title)")
                        .leagueFont(12, weight: .bold)
                        .foregroundStyle(LeagueLobbyPalette.secondary)
                }
            }
            Spacer(minLength: 4)
            if let latest {
                Text(leagueLPLabel(latest.result.lpChange))
                    .leagueFont(13, weight: .bold)
                    .foregroundStyle(leagueLPColor(latest.result.lpChange))
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(LeagueLobbyPalette.secondary)
                .accessibilityHidden(true)
        }
        .padding(12)
        .frame(minHeight: 48)
        .background(LeagueLobbyPalette.surface, in: RoundedRectangle(cornerRadius: 16))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct LeagueDetailHeader: View {
    @Environment(\.dismiss) private var dismiss
    let title: String

    var body: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 44, height: 44)
                    .background(LeagueLobbyPalette.surface, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("戻る")
            Text(title)
                .leagueFont(20, weight: .heavy)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 16)
    }
}

private struct LeagueLeaderboardScreen: View {
    let load: () async throws -> LeagueLeaderboard

    var body: some View {
        VStack(spacing: 0) {
            LeagueDetailHeader(title: "LP順位表")
            LeagueLeaderboardList(load: load)
        }
        .foregroundStyle(.white)
        .background(LeagueLobbyPalette.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
    }
}

struct LeagueLeaderboardList: View {
    enum Style {
        case league, ranking
    }

    private enum LoadState {
        case loading, loaded(LeagueLeaderboard), failed
    }

    @State private var state = LoadState.loading
    private let isActive: Bool
    private let style: Style
    private let load: () async throws -> LeagueLeaderboard

    init(isActive: Bool = true, style: Style = .league,
         load: @escaping () async throws -> LeagueLeaderboard = fetchLeagueLeaderboard) {
        self.isActive = isActive
        self.style = style
        self.load = load
    }

    var body: some View {
        ScrollView {
            VStack(spacing: style == .ranking ? 10 : 14) {
                switch state {
                case .loading:
                    if style == .ranking {
                        SlimeSkeletonList(rows: 6, accessibilityMessage: "ランキングを読み込み中")
                    } else {
                        ProgressView("順位を読み込み中…").tint(LeagueLobbyPalette.gold)
                    }
                case .loaded(let leaderboard):
                    if style == .ranking {
                        LeagueRankingContent(leaderboard: leaderboard)
                    } else {
                        LeagueLeaderboardContent(leaderboard: leaderboard)
                    }
                case .failed:
                    Text("順位を読み込めませんでした")
                        .font(.system(size: 14, weight: .medium))
                    if style == .ranking {
                        Button("再読み込み") { Task { await fetch() } }
                            .buttonStyle(.borderedProminent)
                            .tint(.blue)
                    } else {
                        Button("再読み込み") { Task { await fetch() } }
                            .buttonStyle(LeagueGoldButtonStyle())
                    }
                }
            }
            .frame(maxWidth: style == .ranking ? .infinity : 610)
            .padding(.horizontal, 16)
            .padding(.vertical, style == .ranking ? 12 : 16)
            .frame(maxWidth: .infinity)
        }
        .refreshable {
            if case .loading = state { return }
            await fetch()
        }
        .foregroundStyle(style == .ranking ? Color("fontGray") : .white)
        .background(style == .ranking ? Color(red: 0.96, green: 0.96, blue: 0.98) : LeagueLobbyPalette.background)
        .task(id: isActive) {
            if isActive, case .loading = state { await fetch() }
        }
    }

    private func fetch() async {
        state = .loading
        do {
            let result = try await load()
            try Task.checkCancellation()
            state = .loaded(result)
        } catch {
            guard !Task.isCancelled else { return }
            state = .failed
        }
    }
}

private func fetchLeagueLeaderboard() async throws -> LeagueLeaderboard {
#if DEBUG
    if ProcessInfo.processInfo.arguments.contains("-LeagueLeaderboardDevicePreview") {
        return leagueLeaderboardPreview
    }
#endif
    return try await RankedLeagueService().leaderboard()
}

private struct LeagueLeaderboardContent: View {
    let leaderboard: LeagueLeaderboard

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
#if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-LeagueLeaderboardDevicePreview") {
                Text("実機確認用のサンプル順位")
                    .leagueFont(13)
                    .foregroundStyle(LeagueLobbyPalette.secondary)
            }
#endif
            if let personal = leaderboard.personal {
                HStack {
                    Text("あなたの順位")
                    Spacer()
                    Text("\(personal.position.formatted())位 · \(personal.lp.formatted()) LP")
                        .foregroundStyle(LeagueLobbyPalette.goldText)
                }
                .leagueFont(16, weight: .heavy)
                .padding(14)
                .background(LeagueLobbyPalette.surface, in: RoundedRectangle(cornerRadius: 14))
                .accessibilityElement(children: .combine)
            } else {
                Text("LPを獲得すると自分の順位が表示されます")
                    .leagueFont(14)
                    .foregroundStyle(LeagueLobbyPalette.secondary)
            }

            if !leaderboard.rows.isEmpty {
                Text("上位20人")
                    .leagueFont(15, weight: .heavy)
                    .accessibilityAddTraits(.isHeader)
                LazyVStack(spacing: 8) {
                    ForEach(leaderboard.rows) { entry in
                        HStack(spacing: 10) {
                            Text("\(entry.position.formatted())位")
                                .foregroundStyle(LeagueLobbyPalette.goldText)
                            if let avatarName = entry.avatarName {
                                LeagueOtomoImage(name: avatarName).frame(width: 30, height: 30)
                            }
                            Text(entry.isCurrentUser ? "あなた" : entry.name)
                            Spacer(minLength: 4)
                            Text("\(entry.lp.formatted()) LP")
                        }
                        .leagueFont(14, weight: .bold)
                        .padding(12)
                        .background(
                            entry.isCurrentUser ? LeagueLobbyPalette.gold.opacity(0.17) : LeagueLobbyPalette.surface,
                            in: RoundedRectangle(cornerRadius: 12)
                        )
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct LeagueHistoryScreen: View {
    @State private var rows: [LeagueHistoryRecord] = []
    @State private var cursor: String?
    @State private var isWorking = false
    @State private var error: String?
    @State private var initialLoadComplete = false
    let load: (String?) async throws -> LeagueHistoryPage

    var body: some View {
        VStack(spacing: 0) {
            LeagueDetailHeader(title: "対戦履歴")
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(rows) { row in
                        VStack(spacing: 6) {
                            LeagueResultCard(result: row.result, opponent: row.opponent, defense: row.defense,
                                             usesLearningScore: row.usesLearningScore == true)
                            Text(row.finishedAt.formatted(date: .abbreviated, time: .shortened))
                                .leagueFont(12)
                                .foregroundStyle(LeagueLobbyPalette.secondary)
                        }
                    }
                    if isWorking {
                        ProgressView().tint(LeagueLobbyPalette.gold)
                    } else if let error {
                        Text(error).leagueFont(14)
                        Button("再読み込み") { Task { await fetch(reset: rows.isEmpty) } }
                    } else if cursor != nil {
                        Button("さらに表示") { Task { await fetch(reset: false) } }
                    } else if initialLoadComplete && rows.isEmpty {
                        Text("まだ対戦結果がありません").leagueFont(14)
                    }
                }
                .frame(maxWidth: 610)
                .padding(16)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await fetch(reset: true) }
        }
        .foregroundStyle(.white)
        .background(LeagueLobbyPalette.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .task { if !initialLoadComplete { await fetch(reset: true) } }
    }

    private func fetch(reset: Bool) async {
        guard !isWorking else { return }
        isWorking = true
        error = nil
        defer { isWorking = false }
        do {
            let page = try await load(reset ? nil : cursor)
            try Task.checkCancellation()
            if reset { rows = page.rows } else { rows += page.rows }
            cursor = page.nextCursor
            initialLoadComplete = true
        } catch {
            guard !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
    }
}

private struct LeagueHelpButton: View {
    @State private var showsHelp = false

    var body: some View {
        Button { showsHelp = true } label: {
            Image(systemName: "questionmark.circle")
                .font(.title3)
                .foregroundStyle(LeagueLobbyPalette.secondary)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("遊び方")
        .sheet(isPresented: $showsHelp) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("実際のプレイヤーのおともがランダムに選ばれます。正解すると相手を攻撃し、誤答すると反撃を受けます。先にHPが0になった側が負けです。")
                        Text("代表のおとものスキルを使えます。追撃が溜まったら、問題に答える前にHPバー右端の「発動」をタップしてください。")
                        Text("挑戦に勝つと相手の強さに応じて10〜30 LP増えます。敗北すると最大10 LP減ります。防衛に成功すると3 LP増えます。")
                        Text("対戦中にアプリを閉じたり、別のアプリに切り替えたりすると途中離脱となり、敗北になります。対戦の続きからは再開できません。")
                        Text("リーグ戦に参加すると、アプリを閉じている間の対戦もLPに反映されます。防衛結果は対戦履歴で確認できます。")
                        Text("LP順位表では、上位20人と自分の順位を確認できます。同じLPのプレイヤーは同順位です。")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                }
                .navigationTitle("遊び方")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("閉じる") { showsHelp = false }
                    }
                }
            }
        }
    }
}

private func leagueLPLabel(_ change: Int) -> String {
    if change == 0 { return "±0 LP" }
    return "\(change > 0 ? "+" : "−")\(abs(change)) LP"
}

private func leagueLPColor(_ change: Int) -> Color {
    if change == 0 { return LeagueLobbyPalette.secondary }
    return change > 0 ? LeagueLobbyPalette.playerHP : LeagueLobbyPalette.opponentHP
}

#if DEBUG
private let leagueLeaderboardPreview = LeagueLeaderboard(rows: [
    .init(id: "preview-1", position: 1, lp: 320, name: "対戦者 1A2B3C4D",
          avatarName: "ネッキー", isCurrentUser: false),
    .init(id: "preview-2", position: 1, lp: 320, name: "対戦者 4D3C2B1A",
          avatarName: "ブルードラゴン", isCurrentUser: false),
    .init(id: "preview-3", position: 3, lp: 280, name: "対戦者 5E6F7A8B",
          avatarName: "レッドドラゴン", isCurrentUser: false)
], personal: .init(position: 23, lp: 80))

#Preview("LP順位表・20位圏外") {
    LeagueLeaderboardScreen { leagueLeaderboardPreview }
}

#Preview("LP順位表・結果なし") {
    LeagueLeaderboardScreen { LeagueLeaderboard(rows: [], personal: nil) }
}
#endif

private enum LeagueLobbyPalette {
    static let background = Color(hex: "1B1F4A")
    static let surface = Color(hex: "262B5E")
    static let track = Color(hex: "3D437C")
    static let secondary = Color(hex: "C5C9EE")
    static let gold = Color(hex: "FFC93C")
    static let goldText = Color(hex: "FFD86B")
    static let goldShadow = Color(hex: "C9920A")
    static let playerHP = Color(hex: "74E1A7")
    static let opponentHP = Color(hex: "FF95BC")
}

private struct LeagueGoldButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed && isEnabled
        return configuration.label
            .leagueFont(18, weight: .heavy)
            .foregroundStyle(LeagueLobbyPalette.background)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background {
                RoundedRectangle(cornerRadius: 20)
                    .fill(LeagueLobbyPalette.gold)
                    .shadow(color: isPressed ? .clear : LeagueLobbyPalette.goldShadow, radius: 0, y: 5)
            }
            .offset(y: isPressed ? 5 : 0)
            .opacity(isEnabled ? 1 : 0.55)
            .padding(.bottom, 5)
    }
}

private struct LeagueRankCard: View {
    @ScaledMetric(relativeTo: .title2) private var diameter = 168.0
    let rank: Int
    let lp: Double
    let progress: Double
    let caption: String
    var lpChange: Int?
    var lpChangeProgress = 1.0
    var promotionBurst: CGFloat?

    var body: some View {
        VStack(spacing: 6) {
            gauge
            HStack(spacing: 8) {
                Text(LeagueStandings.title(for: rank))
                    .leagueFont(16, weight: .heavy)
                    .foregroundStyle(LeagueLobbyPalette.goldText)
                if let lpChange {
                    let color = lpChange > 0 ? LeagueLobbyPalette.playerHP :
                        lpChange < 0 ? LeagueLobbyPalette.opponentHP : LeagueLobbyPalette.secondary
                    let prefix = lpChange > 0 ? "+" : lpChange < 0 ? "−" : ""
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        LeagueCountingNumber(value: Double(abs(lpChange)) * lpChangeProgress, prefix: prefix)
                        Text("LP")
                    }
                    .leagueFont(12, weight: .heavy)
                    .foregroundStyle(color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(color.opacity(0.14), in: Capsule())
                    .accessibilityElement(children: .combine)
                }
            }
            Text(caption)
                .leagueFont(12, weight: .bold)
                .foregroundStyle(LeagueLobbyPalette.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 20)
                .fill(RadialGradient(colors: [Color(hex: "333970"), LeagueLobbyPalette.surface],
                                     center: .top, startRadius: 0, endRadius: 200))
        }
    }

    private var gauge: some View {
        let size = min(diameter, 220)
        let lineWidth: CGFloat = 7
        return ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(hex: "47416F"), LeagueLobbyPalette.surface],
                                     center: .center, startRadius: 0, endRadius: size / 2))
            Circle().strokeBorder(LeagueLobbyPalette.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, max(0, progress)))
                .stroke(LeagueLobbyPalette.gold, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .padding(lineWidth / 2)
                .rotationEffect(.degrees(-90))
            VStack(spacing: -4) {
                ZStack {
                    if let promotionBurst {
                        LeagueBurstRays(progress: promotionBurst, count: 14)
                            .frame(width: size * 0.64, height: size * 0.64)
                    }
                    LeagueRankEmblem(rank: rank, size: size * 0.64)
                        .id(rank)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    LeagueCountingNumber(value: lp)
                        .leagueFont(27, weight: .heavy)
                    Text("LP")
                        .leagueFont(12, weight: .bold)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.45)
                .frame(width: size * 0.62)
            }
            .padding(.bottom, 4)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int(lp.rounded()).formatted()) LP")
    }
}

private struct LeagueSwordIcon: View {
    var body: some View {
        Path { path in
            // Blade, crossguard and grip on a 20-point grid.
            path.addLines([CGPoint(x: 1, y: 1), CGPoint(x: 5, y: 2), CGPoint(x: 14, y: 11),
                           CGPoint(x: 11, y: 14), CGPoint(x: 2, y: 5)])
            path.closeSubpath()
            path.move(to: CGPoint(x: 9, y: 16))
            path.addLine(to: CGPoint(x: 16, y: 9))
            path.move(to: CGPoint(x: 12.5, y: 12.5))
            path.addLine(to: CGPoint(x: 18, y: 18))
            path.move(to: CGPoint(x: 16.5, y: 19))
            path.addLine(to: CGPoint(x: 19, y: 16.5))
        }
        .stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
        .frame(width: 20, height: 20)
    }
}

private struct LeagueBar: View {
    let fraction: Double
    let fill: Color
    let track: Color

    var body: some View {
        GeometryReader { geometry in
            Capsule()
                .fill(track)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(fill)
                        .frame(width: geometry.size.width * min(1, max(0, fraction)))
                }
        }
    }
}

private struct LeagueLobbyRank: View {
    let standings: LeagueStandings

    var body: some View {
        HStack(spacing: 10) {
            LeagueRankEmblem(rank: standings.rank, size: 44)
            VStack(alignment: .leading, spacing: 5) {
                Text("\(standings.title)  \(standings.lp.formatted()) LP")
                    .leagueFont(17, weight: .heavy)
                    .foregroundStyle(LeagueLobbyPalette.goldText)
                if standings.nextRankMinimum != nil {
                    LeagueBar(fraction: standings.progress, fill: LeagueLobbyPalette.gold, track: LeagueLobbyPalette.track)
                        .frame(height: 5)
                        .accessibilityLabel(standings.promotionCaption)
                } else {
                    Text(standings.promotionCaption)
                        .leagueFont(12, weight: .bold)
                        .foregroundStyle(LeagueLobbyPalette.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(LeagueLobbyPalette.surface, in: RoundedRectangle(cornerRadius: 18))
    }
}

private enum LeagueSearchPhase: Equatable {
    case searching, matched
}

private extension VerticalAlignment {
    private enum LeagueSlotCenter: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context[VerticalAlignment.center] }
    }

    /// 左右のおとも枠の中心に VS バッジをそろえる。
    static let leagueSlotCenter = VerticalAlignment(LeagueSlotCenter.self)
}

private struct LeagueSearchHeadline: View {
    let phase: LeagueSearchPhase

    var body: some View {
        ZStack {
            VStack(spacing: 6) {
                Text(title)
                    .leagueFont(phase == .matched ? 28 : 21, weight: .heavy)
                    .foregroundStyle(phase == .matched ? LeagueLobbyPalette.goldText : .white)
                    .shadow(color: phase == .matched ? LeagueLobbyPalette.gold.opacity(0.6) : .clear, radius: 10)
                Text(subtitle)
                    .leagueFont(13, weight: .bold)
                    .foregroundStyle(LeagueLobbyPalette.secondary)
            }
            .id(phase)
            .transition(.asymmetric(
                insertion: .offset(y: 14).combined(with: .opacity),
                removal: .offset(y: -10).combined(with: .opacity)
            ))
        }
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: phase)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var title: String {
        switch phase {
        case .searching: return "対戦相手を探しています"
        case .matched: return "対戦相手が決まりました！"
        }
    }

    private var subtitle: String {
        switch phase {
        case .searching: return "実際のプレイヤーのおともから検索中"
        case .matched: return "相手のおともに挑戦します"
        }
    }
}

private struct LeagueMatchStage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let playerAvatar: String?
    let opponent: LeagueProfile?
    let phase: LeagueSearchPhase

    @State private var entered = false
    @State private var revealed = false
    @State private var flash: Double = 0
    @State private var vsScale: CGFloat = 1
    @State private var vsRotation: Double = 0
    @State private var burst: CGFloat = 0

    private let slot: CGFloat = 104
    private let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)

    var body: some View {
        HStack(alignment: .leagueSlotCenter, spacing: 0) {
            playerSide
                .frame(maxWidth: .infinity)
                .offset(x: entered || reduceMotion ? 0 : -36)
                .opacity(entered || reduceMotion ? 1 : 0)
            vsBadge
                .frame(width: 60)
            opponentSide
                .frame(maxWidth: .infinity)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 8)
        .padding(.vertical, 20)
        .background {
            LeagueStageBackdrop(active: phase == .searching, revealed: revealed)
        }
        .overlay { shape.fill(.white).opacity(flash).allowsHitTesting(false) }
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(LeagueLobbyPalette.gold.opacity(revealed ? 0.95 : 0.25), lineWidth: revealed ? 2 : 1)
        }
        .shadow(color: LeagueLobbyPalette.gold.opacity(revealed ? 0.35 : 0), radius: 18)
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { entered = true }
            if opponent != nil { reveal() }
        }
        .onChange(of: opponent?.name) { id in
            if id != nil { reveal() }
        }
    }

    @ViewBuilder
    private var playerSide: some View {
        VStack(spacing: 6) {
            sideChip("あなた", color: LeagueLobbyPalette.playerHP, dimmed: false)
            Group {
                if let playerAvatar {
                    LeagueBobbingOtomo(name: playerAvatar, size: slot, paused: reduceMotion)
                } else {
                    Image(systemName: "pawprint.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(LeagueLobbyPalette.secondary)
                        .frame(width: slot, height: slot)
                }
            }
            .background(slotBackground(tint: LeagueLobbyPalette.playerHP))
            .alignmentGuide(.leagueSlotCenter) { $0[VerticalAlignment.center] }
            Text(playerAvatar ?? "代表のおとも")
                .leagueFont(15, weight: .heavy)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var opponentSide: some View {
        VStack(spacing: 6) {
            sideChip(revealed ? opponent?.name ?? "？？？" : "？？？",
                     color: LeagueLobbyPalette.opponentHP, dimmed: !revealed)
            ZStack {
                if let opponent {
                    LeagueOtomoImage(name: opponent.avatarName)
                        .padding(slot * 0.08)
                        .frame(width: slot, height: slot)
                        .background(slotBackground(tint: LeagueLobbyPalette.opponentHP))
                        .scaleEffect(revealed ? 1 : 0.35)
                        .blur(radius: revealed ? 0 : 10)
                        .opacity(revealed ? 1 : 0)
                } else {
                    LeagueRadarSlot(size: slot)
                }
            }
            .frame(width: slot, height: slot)
            .alignmentGuide(.leagueSlotCenter) { $0[VerticalAlignment.center] }

            ZStack {
                if let opponent, revealed {
                    Text(opponent.avatarName)
                        .leagueFont(15, weight: .heavy)
                        .transition(.offset(y: 10).combined(with: .opacity))
                } else {
                    VStack(spacing: 6) {
                        Text("さがし中…")
                            .leagueFont(15, weight: .heavy)
                    }
                    .transition(.opacity)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(opponent.map { "対戦相手、\($0.name)。\($0.avatarName)" }
                            ?? "対戦相手はマッチ後に表示されます")
    }

    private var vsBadge: some View {
        ZStack {
            if revealed && !reduceMotion {
                LeagueBurstRays(progress: burst)
                    .frame(width: 130, height: 130)
                    .allowsHitTesting(false)
            }
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || revealed)) { context in
                let time = context.date.timeIntervalSinceReferenceDate
                let pulse = reduceMotion || revealed ? 1 : 1 + 0.06 * sin(time * 4)
                Text("VS")
                    .leagueFont(21, weight: .black)
                    .foregroundStyle(LinearGradient(
                        colors: [Color(hex: "FFF1B8"), LeagueLobbyPalette.gold], startPoint: .top, endPoint: .bottom
                    ))
                    .frame(width: 50, height: 50)
                    .background(Circle().fill(LeagueLobbyPalette.background))
                    .overlay(Circle().strokeBorder(LeagueLobbyPalette.gold, lineWidth: 2))
                    .shadow(color: LeagueLobbyPalette.gold.opacity(revealed ? 0.85 : 0.35), radius: revealed ? 14 : 6)
                    .scaleEffect(pulse)
            }
            .scaleEffect(vsScale)
            .rotationEffect(.degrees(vsRotation))
        }
        .frame(width: 60, height: 60)
        .accessibilityHidden(true)
    }

    private func sideChip(_ title: String, color: Color, dimmed: Bool) -> some View {
        Text(title)
            .leagueFont(11, weight: .heavy)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(dimmed ? LeagueLobbyPalette.secondary : LeagueLobbyPalette.background)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(dimmed ? LeagueLobbyPalette.track : color, in: Capsule())
    }

    private func slotBackground(tint: Color) -> some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(LinearGradient(
                colors: [LeagueLobbyPalette.track.opacity(0.9), tint.opacity(0.22)],
                startPoint: .top, endPoint: .bottom
            ))
    }

    private func reveal() {
        guard !revealed else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        AudioManager.shared.playKetteiSound()
        guard !reduceMotion else {
            revealed = true
            return
        }
        flash = 0.9
        vsScale = 2.4
        vsRotation = -24
        Task { @MainActor in
            // フラッシュの初期値を一度描画してから、各要素を同時に弾ませる。
            try? await Task.sleep(nanoseconds: 40_000_000)
            withAnimation(.easeOut(duration: 0.5)) { flash = 0 }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { revealed = true }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.5)) {
                vsScale = 1
                vsRotation = 0
            }
            withAnimation(.easeOut(duration: 0.7)) { burst = 1 }
        }
    }
}

private struct LeagueStageBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let active: Bool
    let revealed: Bool

    var body: some View {
        ZStack {
            LeagueLobbyPalette.surface
            HStack(spacing: 0) {
                LinearGradient(colors: [LeagueLobbyPalette.playerHP.opacity(0.22), .clear],
                               startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [.clear, LeagueLobbyPalette.opponentHP.opacity(revealed ? 0.28 : 0.1)],
                               startPoint: .leading, endPoint: .trailing)
            }
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !active || reduceMotion)) { context in
                let time = context.date.timeIntervalSinceReferenceDate
                Canvas { canvas, size in
                    // 探索中は斜めのスピード線を流して「動いている」ことを伝える。
                    let spacing: CGFloat = 26
                    let shift = CGFloat((time * 30).truncatingRemainder(dividingBy: Double(spacing)))
                    var x = -size.height + shift
                    while x < size.width {
                        var path = Path()
                        path.move(to: CGPoint(x: x, y: size.height))
                        path.addLine(to: CGPoint(x: x + size.height * 0.6, y: 0))
                        canvas.stroke(path, with: .color(.white.opacity(0.035)), lineWidth: 8)
                        x += spacing
                    }
                }
            }
            Rectangle()
                .fill(LinearGradient(
                    colors: [.clear, LeagueLobbyPalette.gold.opacity(revealed ? 0.6 : 0.18), .clear],
                    startPoint: .top, endPoint: .bottom
                ))
                .frame(width: 2)
                .scaleEffect(y: 1.4)
                .rotationEffect(.degrees(14))
        }
        .animation(.easeOut(duration: 0.4), value: revealed)
        .accessibilityHidden(true)
    }
}

private struct LeagueRadarSlot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            let time = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            ZStack {
                shape.fill(LeagueLobbyPalette.track.opacity(0.55))
                ForEach(0..<3, id: \.self) { index in
                    let progress = (time / 2.1 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                    Circle()
                        .strokeBorder(LeagueLobbyPalette.gold.opacity(0.55 * (1 - progress)), lineWidth: 1.5)
                        .frame(width: size * (0.3 + 0.8 * progress), height: size * (0.3 + 0.8 * progress))
                }
                Circle()
                    .fill(AngularGradient(
                        colors: [LeagueLobbyPalette.gold.opacity(0), LeagueLobbyPalette.gold.opacity(0.32)],
                        center: .center
                    ))
                    .frame(width: size * 0.92, height: size * 0.92)
                    .rotationEffect(.degrees((time * 160).truncatingRemainder(dividingBy: 360)))
                Text("？")
                    .leagueFont(32, weight: .heavy)
                    .foregroundStyle(LeagueLobbyPalette.secondary)
            }
            .frame(width: size, height: size)
            .clipShape(shape)
            .overlay(shape.strokeBorder(LeagueLobbyPalette.gold.opacity(0.6), lineWidth: 1.5))
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Shared effects

private struct LeagueBobbingOtomo: View {
    let name: String
    let size: CGFloat
    var paused = false
    var amplitude: CGFloat = 3

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { context in
            let time = paused ? 0 : context.date.timeIntervalSinceReferenceDate
            LeagueOtomoImage(name: name)
                .padding(size * 0.08)
                .offset(y: amplitude * sin(time * 2.6))
        }
        .frame(width: size, height: size)
    }
}

/// 0→1 で外側へ広がりながら消える放射線。
private struct LeagueBurstRays: View, Animatable {
    var progress: CGFloat
    var color = LeagueLobbyPalette.goldText
    var count = 12

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) / 2
            let inner = radius * (0.3 + 0.55 * progress)
            let outer = radius * (0.45 + 0.55 * progress)
            for index in 0..<count {
                let angle = Double(index) / Double(count) * 2 * .pi
                var path = Path()
                path.move(to: CGPoint(x: center.x + inner * cos(angle), y: center.y + inner * sin(angle)))
                path.addLine(to: CGPoint(x: center.x + outer * cos(angle), y: center.y + outer * sin(angle)))
                context.stroke(path, with: .color(color.opacity(Double(1 - progress))),
                               style: StrokeStyle(lineWidth: 1 + 3 * (1 - progress), lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

private struct LeagueRankArtwork {
    let emblem: String
    let background: LeagueArenaAtmosphere

    static let all: [Self] = [
        .init(emblem: "LeagueRankBronze", background: .bronze),
        .init(emblem: "LeagueRankSilver", background: .silver),
        .init(emblem: "LeagueRankGold", background: .gold),
        .init(emblem: "LeagueRankPlatinum", background: .platinum),
        .init(emblem: "LeagueRankMaster", background: .master)
    ]

    static func forRank(_ rank: Int) -> Self {
        all[all.indices.contains(rank) ? rank : 0]
    }
}

private struct LeagueRankEmblem: View {
    let rank: Int
    let size: CGFloat

    var body: some View {
        Image(LeagueRankArtwork.forRank(rank).emblem)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

private struct LeagueOtomoImage: View {
    let name: String

    var body: some View {
        Group {
            if let image = UIImage(named: OtomoArtwork.imageName(for: name)) {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Image(systemName: "pawprint.fill")
                    .resizable()
                    .scaledToFit()
                    .padding(12)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct LeagueFont: ViewModifier {
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design

    func body(content: Content) -> some View {
        content.font(.system(size: size * scale, weight: weight, design: design).monospacedDigit())
    }
}

private extension View {
    func leagueFont(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .rounded) -> some View {
        modifier(LeagueFont(size: size, weight: weight, design: design))
    }
}


private struct LeagueConfetti: View {
    private struct Piece {
        let x, delay, speed, drift, spin: Double
        let width, height: CGFloat
        let color: Color
    }

    private static let colors = [LeagueLobbyPalette.gold, LeagueLobbyPalette.playerHP, LeagueLobbyPalette.opponentHP,
                                 Color(hex: "8FB8FF"), .white]
    private static let pieces: [Piece] = (0..<48).map { index in
        func random(_ salt: Int) -> Double {
            let value = sin(Double(index * 127 + salt * 311)) * 43_758.5453
            return value - floor(value)
        }
        return Piece(
            x: random(1), delay: random(2) * 0.9, speed: 0.75 + random(3) * 0.6, drift: random(4) * 6,
            spin: (random(5) - 0.5) * 12, width: 6 + random(6) * 5, height: 9 + random(7) * 6,
            color: colors[index % colors.count]
        )
    }

    let start: Date

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 45)) { context in
            let elapsed = context.date.timeIntervalSince(start)
            Canvas { canvas, size in
                let fade = elapsed > 3.4 ? max(0, 1 - (elapsed - 3.4) / 1) : 1
                for piece in Self.pieces {
                    let time = elapsed - piece.delay
                    guard time > 0 else { continue }
                    let y = -20 + time * piece.speed * size.height / 2.6
                    guard y < size.height + 20 else { continue }
                    let x = piece.x * size.width + sin(time * 2.2 + piece.drift) * 18
                    var layer = canvas
                    layer.opacity = fade
                    layer.translateBy(x: x, y: y)
                    layer.rotate(by: .radians(time * piece.spin))
                    layer.fill(Path(CGRect(x: -piece.width / 2, y: -piece.height / 2,
                                           width: piece.width, height: piece.height * abs(cos(time * 3 + piece.drift)) + 2)),
                               with: .color(piece.color))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct LeagueCountingNumber: View, Animatable {
    var value: Double
    var prefix = ""

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(verbatim: prefix + Int(value.rounded()).formatted())
    }
}

private struct LeagueSunburst: View {
    let paused: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { context in
            let angle = paused ? 0 : (context.date.timeIntervalSinceReferenceDate * 12).truncatingRemainder(dividingBy: 360)
            Canvas { canvas, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = max(size.width, size.height) / 2
                let count = 14
                for index in 0..<count {
                    let start = Double(index) / Double(count) * 2 * .pi
                    let end = start + .pi / Double(count)
                    var path = Path()
                    path.move(to: center)
                    path.addLine(to: CGPoint(x: center.x + radius * cos(start), y: center.y + radius * sin(start)))
                    path.addLine(to: CGPoint(x: center.x + radius * cos(end), y: center.y + radius * sin(end)))
                    path.closeSubpath()
                    canvas.fill(path, with: .radialGradient(
                        Gradient(colors: [LeagueLobbyPalette.gold.opacity(0.32), LeagueLobbyPalette.gold.opacity(0)]),
                        center: center, startRadius: 0, endRadius: radius
                    ))
                }
            }
            .rotationEffect(.degrees(angle))
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Result

private struct LeagueResultScreen: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let battle: LeagueBattle
    let result: LeagueQuizResult
    let rankingBeforeBattle: LeagueLeaderboard.PersonalStanding?
    let loadRanking: () async throws -> LeagueLeaderboard
    let celebrates: Bool
    let isWorking: Bool
    let searchAgain: () -> Void
    let backToLobby: () -> Void

    @State private var heroIn = false
    @State private var bannerIn = false
    @State private var detailsIn = false
    @State private var lpProgress: Double = 0
    @State private var barValue: Double = 0
    @State private var showsPromotion = false
    @State private var promotionBurst: CGFloat = 0
    @State private var confettiStart: Date?

    private var standings: LeagueStandings { LeagueStandings(lp: result.lpAfter) }
    private var previousStandings: LeagueStandings { LeagueStandings(lp: result.lpBefore) }
    private var won: Bool { battle.status == .won }
    private var promoted: Bool { standings.rank > previousStandings.rank }
    private var lpChange: Int { result.lpChange }
    private var previousLP: Int { result.lpBefore }
    private var accent: Color { won ? LeagueLobbyPalette.gold : LeagueLobbyPalette.secondary }
    private var newFraction: Double {
        standings.nextRankMinimum == nil ? 1 : min(1, max(0, standings.progress))
    }
    private var previousFraction: Double {
        guard let next = standings.nextRankMinimum, next > standings.rankMinimum else { return 1 }
        return min(1, max(0, Double(previousLP - standings.rankMinimum) / Double(next - standings.rankMinimum)))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 16) {
                    hero
                    lpCard
                        .opacity(detailsIn ? 1 : 0)
                        .offset(y: detailsIn ? 0 : 24)
                    LeagueHomeRankingCard(load: loadRanking, previousPosition: previousPosition, resultLP: result.lpAfter)
                        .opacity(detailsIn ? 1 : 0)
                        .offset(y: detailsIn ? 0 : 18)
                    LeagueResultMatchup(battle: battle)
                        .opacity(detailsIn ? 1 : 0)
                        .offset(y: detailsIn ? 0 : 18)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            actions
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { background.ignoresSafeArea() }
        .overlay {
            if let confettiStart {
                LeagueConfetti(start: confettiStart)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .task {
                        if await pause(4.6) { self.confettiStart = nil }
                    }
            }
        }
        .task { await playIntro() }
    }

    private var previousPosition: Int? {
        guard rankingBeforeBattle?.lp == result.lpBefore else { return nil }
        return rankingBeforeBattle?.position
    }

    private var background: some View {
        ZStack {
            LeagueLobbyPalette.background
            RadialGradient(
                colors: [accent.opacity(won ? 0.32 : 0.14), .clear],
                center: UnitPoint(x: 0.5, y: 0.2), startRadius: 10, endRadius: 380
            )
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button(action: backToLobby) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .frame(width: 44, height: 44)
                    .background(LeagueLobbyPalette.surface, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("リーグ戦ホームに戻る")
            Text("対戦結果")
                .leagueFont(20, weight: .heavy)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .frame(maxWidth: 640)
    }

    private var hero: some View {
        VStack(spacing: 4) {
            ZStack {
                if won {
                    LeagueSunburst(paused: reduceMotion)
                        .frame(width: 320, height: 320)
                        .scaleEffect(heroIn ? 1 : 0.5)
                        .opacity(heroIn ? 1 : 0)
                }
                Circle()
                    .fill(accent.opacity(won ? 0.24 : 0.12))
                    .frame(width: 170, height: 170)
                    .blur(radius: 24)
                LeagueBobbingOtomo(
                    name: battle.player.avatarName, size: won ? 156 : 136,
                    paused: reduceMotion || !won, amplitude: 6
                )
                .saturation(won ? 1 : 0.5)
                .rotationEffect(.degrees(won ? 0 : 8))
                .offset(y: won ? 0 : 12)
                .scaleEffect(heroIn ? 1 : 0.4)
                .opacity(heroIn ? 1 : 0)
            }
            .frame(height: 200)
            .accessibilityHidden(true)

            Text(won ? "VICTORY" : "DEFEAT")
                .leagueFont(13, weight: .heavy)
                .tracking(6)
                .foregroundStyle(accent.opacity(0.9))
                .opacity(bannerIn ? 1 : 0)
            Text(won ? "勝利！" : "敗北")
                .leagueFont(29, weight: .black)
                .foregroundStyle(won
                    ? LinearGradient(colors: [Color(hex: "FFF1B8"), LeagueLobbyPalette.gold], startPoint: .top, endPoint: .bottom)
                    : LinearGradient(colors: [.white, LeagueLobbyPalette.secondary], startPoint: .top, endPoint: .bottom))
                .shadow(color: won ? LeagueLobbyPalette.goldShadow : .black.opacity(0.4), radius: 0, y: 3)
                .scaleEffect(bannerIn ? 1 : won ? 1.9 : 1)
                .offset(y: bannerIn ? 0 : won ? 0 : -24)
                .opacity(bannerIn ? 1 : 0)
            Text(message)
                .leagueFont(14, weight: .bold)
                .foregroundStyle(LeagueLobbyPalette.secondary)
                .opacity(bannerIn ? 1 : 0)
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var message: String {
        if won { return "\(battle.opponent.name)のおともを倒した！" }
        if battle.forfeited { return "途中離脱により敗北しました" }
        if battle.opponentHP * 10 <= battle.opponent.maxHP * 3 {
            return "おしい！ \(battle.opponent.name)のHPは残り\(battle.opponentHP)でした"
        }
        return "次の相手に挑もう"
    }

    private var lpCard: some View {
        let shownRank = promoted && !showsPromotion ? previousStandings.rank : standings.rank
        return LeagueRankCard(
            rank: shownRank, lp: Double(previousLP) + Double(standings.lp - previousLP) * lpProgress,
            progress: barValue, caption: footnote(shownRank: shownRank),
            lpChange: lpChange, lpChangeProgress: lpProgress,
            promotionBurst: showsPromotion && !reduceMotion ? promotionBurst : nil
        )
        .padding(.top, showsPromotion ? 8 : 0)
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(LeagueLobbyPalette.gold.opacity(showsPromotion ? 1 : 0), lineWidth: 2)
        }
        .overlay(alignment: .top) {
            if showsPromotion {
                Label("\(standings.title)に昇格！", systemImage: "arrow.up.circle.fill")
                    .leagueFont(14, weight: .heavy)
                    .foregroundStyle(LeagueLobbyPalette.background)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(LeagueLobbyPalette.gold, in: Capsule())
                    .shadow(color: LeagueLobbyPalette.gold.opacity(0.6), radius: 10)
                    .offset(y: -14)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
    }

    private func footnote(shownRank: Int) -> String {
        if shownRank < standings.rank {
            return "\(standings.title)まで あと\(max(0, standings.rankMinimum - previousLP)) LP"
        }
        return standings.promotionCaption
    }

    private var actions: some View {
        VStack(spacing: 4) {
            Button(action: searchAgain) {
                Label {
                    Text("次の相手を探す")
                } icon: {
                    LeagueSwordIcon()
                }
            }
            .buttonStyle(LeagueGoldButtonStyle())
            .disabled(isWorking)
            .opacity(detailsIn ? 1 : 0)
            .allowsHitTesting(detailsIn)
            .accessibilityHidden(!detailsIn)

            Button(action: backToLobby) {
                Text("ホームに戻る")
                    .leagueFont(14, weight: .bold)
                    .foregroundStyle(LeagueLobbyPalette.goldText)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: 640)
    }

    @MainActor
    private func playIntro() async {
        if reduceMotion {
            heroIn = true
            bannerIn = true
            detailsIn = true
            lpProgress = 1
            showsPromotion = promoted
            barValue = newFraction
            if celebrates { playResultFeedback() }
            return
        }

        barValue = promoted ? previousStandings.progress : previousFraction
        withAnimation(.spring(response: 0.55, dampingFraction: 0.7)) { heroIn = true }
        guard await pause(0.25) else { return }
        if celebrates { playResultFeedback() }
        withAnimation(won ? .spring(response: 0.38, dampingFraction: 0.55) : .spring(response: 0.6, dampingFraction: 0.78)) {
            bannerIn = true
        }
        if won && celebrates {
            confettiStart = .now
        }
        guard await pause(0.45) else { return }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { detailsIn = true }
        guard await pause(0.35) else { return }
        withAnimation(.easeOut(duration: 1.0)) {
            lpProgress = 1
            barValue = promoted ? 1 : newFraction
        }

        guard promoted, await pause(1.1) else { return }
        if celebrates {
            AudioManager.shared.playLevelUpSound()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) { barValue = 0 }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { showsPromotion = true }
        withAnimation(.easeOut(duration: 0.8)) { promotionBurst = 1 }
        guard await pause(0.15) else { return }
        withAnimation(.easeOut(duration: 0.8)) { barValue = newFraction }
    }

    private func playResultFeedback() {
        if won {
            AudioManager.shared.playGameClearSound()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            AudioManager.shared.playGameOverSound()
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
    }

    /// 画面が閉じられたら演出を打ち切る。
    private func pause(_ seconds: Double) async -> Bool {
        do {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            return true
        } catch {
            return false
        }
    }
}

private struct LeagueResultMatchup: View {
    let battle: LeagueBattle

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            side(battle.player, title: "あなた", hp: battle.playerHP, color: LeagueLobbyPalette.playerHP)
            VStack(spacing: 2) {
                if battle.forfeited {
                    Text("途中離脱")
                        .leagueFont(13, weight: .heavy)
                } else {
                    Text("\(max(1, battle.turn - 1))問")
                        .leagueFont(16, weight: .heavy)
                    Text("で決着")
                        .leagueFont(11, weight: .bold)
                        .foregroundStyle(LeagueLobbyPalette.secondary)
                }
            }
            .fixedSize()
            side(battle.opponent, title: battle.opponent.name, hp: battle.opponentHP, color: LeagueLobbyPalette.opponentHP)
        }
        .padding(14)
        .background(LeagueLobbyPalette.surface, in: RoundedRectangle(cornerRadius: 20))
    }

    private func side(_ profile: LeagueBattle.Combatant, title: String, hp: Int, color: Color) -> some View {
        let knockedOut = hp == 0
        return VStack(spacing: 5) {
            LeagueOtomoImage(name: profile.avatarName)
                .padding(5)
                .frame(width: 56, height: 56)
                .background(LeagueLobbyPalette.track.opacity(0.7), in: RoundedRectangle(cornerRadius: 14))
                .saturation(knockedOut ? 0 : 1)
                .opacity(knockedOut ? 0.6 : 1)
                .overlay(alignment: .topTrailing) {
                    if knockedOut {
                        Text("終了")
                            .leagueFont(12, weight: .black)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(hex: "FF5A7A"), in: Capsule())
                            .rotationEffect(.degrees(-12))
                            .offset(x: 10, y: -8)
                    }
                }
            Text(title)
                .leagueFont(13, weight: .heavy)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            LeagueBar(fraction: Double(hp) / Double(max(1, profile.maxHP)), fill: color, track: LeagueLobbyPalette.track)
                .frame(height: 6)
            Text("残りHP \(hp) / \(profile.maxHP)")
                .leagueFont(11, weight: .bold)
                .foregroundStyle(LeagueLobbyPalette.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)、残りHP \(hp) / \(profile.maxHP)\(knockedOut ? "、終了" : "")")
    }
}

