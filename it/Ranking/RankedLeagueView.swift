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
    @State private var lobby: LeagueLobby?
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
    /// 対戦直後の結果だけ効果音や紙吹雪で祝い、ロビーから見返したときは静かに表示する。
    @State private var celebratesResult = false

    private let service = RankedLeagueService()

    var body: some View {
        Group {
            if let battle, let result = battle.result, showingResult {
                LeagueResultScreen(
                    battle: battle, result: result, rankingBeforeBattle: rankingBeforeBattle, loadRanking: loadLatestLeaderboard,
                    celebrates: celebratesResult, isWorking: isWorking,
                    searchAgain: {
                        showingResult = false
                        Task { await begin() }
                    },
                    home: closeBattle
                )
                .id(battle.id)
            } else if let battle, showingBattle {
                LeagueBattleExercise(
                    battle: battle, isWorking: isWorking, error: error,
                    answer: answer, goBack: closeBattle, forfeit: { showCancel = true }, finish: showBattleResult
                )
                .id(battle.id)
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
        .background(LeagueLobbyPalette.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .task { await refresh() }
        .task(id: scenePhase) {
            guard scenePhase == .active, lobby != nil else { return }
            await refresh()
        }
        .alert("対戦を終了しますか？", isPresented: $showCancel) {
            Button("対戦をやめる", role: .destructive) { forfeitBattle() }
            Button("戻る", role: .cancel) {}
        } message: {
            Text("途中離脱すると敗北となり、最大10 LP減ります。")
        }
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
            .disabled(isWorking)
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

        } else if isWorking || error == nil {
            ProgressView("読み込み中…")
                .tint(LeagueLobbyPalette.gold)
                .padding(20)
        } else {
            Button("再読み込み") { Task { await refresh() } }
                .buttonStyle(LeagueGoldButtonStyle())
        }
    }

    private func displayedStandings(_ lobby: LeagueLobby) -> LeagueStandings {
        battleStandings ?? lobby.standings
    }

    private func loadLeaderboard() async throws -> LeagueLeaderboard {
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-LeagueLeaderboardDevicePreview") {
            return leagueLeaderboardPreview
        }
#endif
        return try await service.leaderboard()
    }

    private func loadLatestLeaderboard() async throws -> LeagueLeaderboard {
        let leaderboard = try await loadLeaderboard()
        try Task.checkCancellation()
        lobbyRanking = leaderboard.personal
        return leaderboard
    }

    @ViewBuilder
    private func primaryAction(hasCompanion: Bool) -> some View {
        if battle?.status == .active {
            Button("対戦を続ける") { showingBattle = true }
                .buttonStyle(LeagueGoldButtonStyle())
                .disabled(isWorking)
        } else if hasCompanion {
            Text("実際のプレイヤーのおともと対戦します")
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
        await perform {
            let updated = try await service.lobby()
            try Task.checkCancellation()
            lobby = updated
            run = updated.run
            battleStandings = nil
            battle = updated.battle
        }
    }

    private func begin() async {
        await perform {
            searchPhase = .searching
            defer { searchPhase = nil }
            let started = try await service.begin(requestID: UUID())
            if battle?.id != started.battle.id {
                rankingBeforeBattle = started.battle.turn == 1 && lobbyRanking?.lp == started.standings.lp ? lobbyRanking : nil
            }
            updateBattle(started)
            guard started.battle.status == .active else { return }
            searchPhase = .matched
            if !reduceMotion { try await Task.sleep(for: .milliseconds(950)) }
            showingBattle = true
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

    private func answer(_ battle: LeagueBattle, choice: Int) async -> LeagueBattle.Turn? {
        var feedback: LeagueBattle.Turn?
        await perform {
            let update = try await service.answer(battle, choice: choice)
            updateBattle(update)
            if update.battle.turn == battle.turn + 1 {
                feedback = update.battle.lastTurn
            }
        }
        return feedback
    }

    private func showBattleResult() {
        guard battle?.result != nil, !showingResult else { return }
        celebratesResult = true
        showingBattle = false
        showingResult = true
    }

    private func closeBattle() {
        showingResult = false
        showingBattle = false
        Task { await refresh() }
    }

    private func forfeitBattle() {
        guard let battle else { return }
        Task {
            await perform {
                updateBattle(try await service.forfeit(battle))
                showBattleResult()
            }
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
    let answer: (LeagueBattle, Int) async -> LeagueBattle.Turn?
    let goBack: () -> Void
    let forfeit: () -> Void
    let finish: () -> Void

    @ObservedObject private var auth = AuthManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingSettings = false
    @State private var sendingAnswer = false
    @State private var feedback: LeagueBattle.Turn?
    @State private var lungeID: UUID?
    @State private var impact: QuizAttackImpact?
    @State private var showingExplanation = false
    @State private var answerAttempt = 0

    private var busy: Bool { isWorking || sendingAnswer || feedback != nil }
    private var questionIndex: Int { feedback == nil ? battle.turn : battle.turn - 1 }

    var body: some View {
        ZStack {
            QuizBackgroundView(
                imageName: LeagueRankArtwork.forRank(battle.startingRank).background.rawValue,
                isMotionEnabled: !showingSettings && !showingExplanation, scalesToFill: true
            )
            GeometryReader { geometry in
                let layout = QuizBattleLayoutMetrics(availableHeight: geometry.size.height, isPad: isIPad())
                VStack(spacing: 8) {
                    header

                    if feedback != nil || sendingAnswer || battle.status == .active {
                        exercise(metrics: layout)
                    } else {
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
                }
                .frame(maxWidth: 700)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .accessibilityHidden(showingExplanation)
            .allowsHitTesting(!showingExplanation)

            if showingExplanation, let feedback {
                Color.black.opacity(0.72).ignoresSafeArea()
                explanation(feedback)
            }
        }
        .onAppear {
            if battle.result != nil { finish() }
        }
        .onChange(of: battle.status) { _ in
            if battle.result != nil && !sendingAnswer && feedback == nil { finish() }
        }
        .confirmationDialog("対戦メニュー", isPresented: $showingSettings, titleVisibility: .visible) {
            Button(auth.userFlag == 0 ? "解説を非表示にする" : "解説を表示する") {
                guard let userID = auth.currentUserId else { return }
                auth.userFlag = auth.userFlag == 0 ? 1 : 0
                auth.updateUserFlag(userId: userID, userFlag: auth.userFlag)
            }
            Button("リーグ戦ホームに戻る", action: goBack)
            Button("対戦をやめる", role: .destructive, action: forfeit)
        }
    }

    private var header: some View {
        HStack {
            Button {
                generateHapticFeedback()
                AudioManager.shared.playSound()
                showingSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color("fontGray"))
                    .frame(width: 52, height: 52)
                    .background(.white, in: Circle())
                    .shadow(color: .black.opacity(0.15), radius: 8, x: 0, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("対戦メニュー")
            .disabled(busy || battle.status != .active)
            Spacer()
            if isWorking {
                ProgressView().tint(.white).accessibilityLabel("通信中")
            }
        }
        .padding(.horizontal, 16)
    }

    private func exercise(metrics: QuizBattleLayoutMetrics) -> some View {
        let choices = feedback?.choices ?? battle.question?.choices ?? []
        return VStack(spacing: 8) {
            QuizBattleReadingScrollView(metrics: metrics, questionIndex: questionIndex) {
                QuestionCardView(
                    question: feedback?.prompt ?? battle.question?.prompt ?? "",
                    selectedAnswerIndex: feedback?.selected, correctAnswerIndex: feedback?.correctAnswerIndex,
                    maximumHeight: .infinity
                )
                .padding(.horizontal, 16)
                .layoutValue(key: QuizReadingRoleKey.self, value: .question)

                QuizReadingMonsterView(maximumSize: metrics.monsterSize) { size in
                    companion(battle.opponent, size: size, attacking: feedback?.correct == false, takingHit: feedback?.correct == true)
                        .accessibilityLabel("相手のおとも、\(battle.opponent.avatarName)")
                }
                health
                    .padding(.horizontal, 16)
            }

            if let error {
                Label(error, systemImage: "exclamationmark.circle")
                    .leagueFont(13)
                    .padding(10)
                    .background(LeagueLobbyPalette.surface, in: RoundedRectangle(cornerRadius: 10))
                    .padding(.horizontal, 16)
            }

            QuizAnswerScrollView(questionIndex: questionIndex) {
                AnswerSelectionView(choices: choices, correctAnswerIndex: feedback?.correctAnswerIndex, canSelect: { _ in !busy }) { choice in
                    let current = battle
                    sendingAnswer = true
                    Task { await resolveAnswer(current, choice: choice) }
                }
                .id(questionIndex)
                .id(answerAttempt)
                .disabled(busy)
            }
            .frame(height: metrics.answerHeight)
            .padding(.bottom, 8)
            .accessibilityIdentifier("league.battle.answers")
        }
    }

    private var health: some View {
        VStack(spacing: 6) {
            hpBar(
                battle.opponentHP + (impact == nil ? feedback?.dealt ?? 0 : 0),
                maximum: battle.opponent.maxHP, color: "hpMonsterColor", label: "相手のHP"
            )
            HStack(spacing: 8) {
                companion(battle.player, size: 30, attacking: feedback?.correct == true, takingHit: feedback?.correct == false)
                    .frame(width: 30, height: 30)
                    .accessibilityHidden(true)
                hpBar(
                    battle.playerHP + (impact == nil ? feedback?.received ?? 0 : 0),
                    maximum: battle.player.maxHP, color: "hpUserColor", label: "自分のHP"
                )
            }
        }
    }

    private func hpBar(_ hp: Int, maximum: Int, color: String, label: String) -> some View {
        HStack(spacing: 8) {
            ProgressBar3(value: Double(hp), maxValue: Double(maximum), color: Color(color))
                .frame(height: 20)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: hp)
            Text("\(hp)/\(maximum)")
                .font(.subheadline.monospacedDigit())
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(.black.opacity(0.55), in: Capsule())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(hp) / \(maximum)")
    }

    @ViewBuilder
    private func companion(_ player: LeagueBattle.Combatant, size: CGFloat, attacking: Bool, takingHit: Bool) -> some View {
        let image = OtomoArtwork.imageName(for: player.avatarName)
        if UIImage(named: image) != nil {
            QuizMonsterImpactView(
                imageName: image, width: size, impact: takingHit ? impact : nil,
                isIdleEnabled: feedback == nil && battle.status == .active,
                motionStyle: .learningStyle(for: image), allowsHopping: size > 30,
                lungeID: attacking ? lungeID : nil,
                isMotionEnabled: !showingSettings && !showingExplanation, usesPoseArtwork: true,
                showsImpactArtwork: size > 30
            )
        } else {
            LeagueOtomoImage(name: player.avatarName).frame(width: size, height: size)
        }
    }

    private func explanation(_ feedback: LeagueBattle.Turn) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(feedback.correct ? "正解" : "不正解").leagueFont(22, weight: .heavy)
                    Text(feedback.prompt).leagueFont(16, weight: .bold)
                    if feedback.choices.indices.contains(feedback.correctAnswerIndex) {
                        Text("正解　\(feedback.choices[feedback.correctAnswerIndex])")
                            .leagueFont(15, weight: .bold)
                            .foregroundStyle(LeagueLobbyPalette.goldText)
                    }
                    Text(feedback.explanation).leagueFont(15)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 300)

            Button(battle.status == .active ? "次の問題へ" : "対戦結果を見る", action: clearFeedback)
                .buttonStyle(LeagueGoldButtonStyle())
        }
        .padding(20)
        .background(LeagueLobbyPalette.surface, in: RoundedRectangle(cornerRadius: 22))
        .padding(20)
        .frame(maxWidth: 600)
        .accessibilityAddTraits(.isModal)
    }

    @MainActor
    private func resolveAnswer(_ current: LeagueBattle, choice: Int) async {
        defer {
            sendingAnswer = false
            if battle.result != nil && feedback == nil { finish() }
        }
        guard let turn = await answer(current, choice) else {
            answerAttempt += 1
            return
        }
        feedback = turn
        lungeID = UUID()
        if turn.correct { AudioManager.shared.playCorrectSound() }
        else { AudioManager.shared.playUnCorrectSound() }

        if !reduceMotion { try? await Task.sleep(for: .seconds(QuizMonsterLungeTiming.impactDelay)) }
        impact = QuizAttackImpact(damage: turn.correct ? turn.dealt : turn.received,
                                  isBoosted: false, sequence: current.turn)
        if turn.correct { AudioManager.shared.playAttackSound() }
        else { AudioManager.shared.playMonsterAttackSound() }

        if !reduceMotion { try? await Task.sleep(for: .milliseconds(700)) }
        if auth.userFlag == 0 { showingExplanation = true }
        else { clearFeedback() }
    }

    private func clearFeedback() {
        showingExplanation = false
        feedback = nil
        lungeID = nil
        impact = nil
        answerAttempt += 1
        if battle.result != nil { finish() }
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
                Text("あなた \(correct) 対 \(opponentCorrect) 相手")
                    .leagueFont(14)
                    .foregroundStyle(LeagueLobbyPalette.secondary)
            } else if let hp = result.remainingHP, let opponentHP = result.opponentRemainingHP {
                Text("残りHP　あなた \(hp) ／ 相手 \(opponentHP)")
                    .leagueFont(14)
                    .foregroundStyle(LeagueLobbyPalette.secondary)
            }
            if usesLearningScore {
                Text(defense ? "あなたのスコアは学習時の正答率から換算" : "相手のスコアは学習時の正答率から換算")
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
    private enum LoadState {
        case loading, loaded(LeagueLeaderboard), failed
    }

    @State private var state = LoadState.loading
    let load: () async throws -> LeagueLeaderboard

    var body: some View {
        VStack(spacing: 0) {
            LeagueDetailHeader(title: "LP順位表")
            ScrollView {
                VStack(spacing: 14) {
                    switch state {
                    case .loading:
                        ProgressView("順位を読み込み中…").tint(LeagueLobbyPalette.gold)
                    case .loaded(let leaderboard):
                        LeagueLeaderboardContent(leaderboard: leaderboard)
                    case .failed:
                        Text("順位を読み込めませんでした").leagueFont(14)
                        Button("再読み込み") { Task { await fetch() } }
                            .buttonStyle(LeagueGoldButtonStyle())
                    }
                }
                .frame(maxWidth: 610)
                .padding(16)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await fetch() }
        }
        .foregroundStyle(.white)
        .background(LeagueLobbyPalette.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .task { if case .loading = state { await fetch() } }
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
                        Text("挑戦に勝つと相手の強さに応じて10〜30 LP増えます。敗北すると最大10 LP減ります。防衛に成功すると3 LP増えます。")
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
            sideChip(revealed ? "あいて" : "？？？", color: LeagueLobbyPalette.opponentHP, dimmed: !revealed)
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
                    VStack(spacing: 6) {
                        Text(opponent.name)
                            .leagueFont(15, weight: .heavy)
                        Text("\(opponent.avatarName)")
                            .leagueFont(12, weight: .bold)
                            .foregroundStyle(LeagueLobbyPalette.secondary)
                    }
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
    let home: () -> Void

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
            Button(action: home) {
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
            return "おしい！ 相手のHPは残り\(battle.opponentHP)でした"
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

            Button(action: home) {
                Text("リーグ戦のホームへ")
                    .leagueFont(14, weight: .bold)
                    .foregroundStyle(LeagueLobbyPalette.goldText)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isWorking)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: 640)
        .opacity(detailsIn ? 1 : 0)
        .allowsHitTesting(detailsIn)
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

