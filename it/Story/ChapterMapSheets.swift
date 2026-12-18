import SwiftUI

/// Map events for a later chapter. Content changes in place, so treasure
/// rewards and menu destinations never re-present the sheet.
struct ChapterMapEventSheet: View {
    @ObservedObject var store: ChapterMapStore
    let initialPresentation: ChapterMapPresentation
    let style: ChapterMapStyle
    let avatarName: String
    let coinLabel: String
    let defaults: UserDefaults
    let onBattleStart: () -> Void
    let onOpenChapter: (Int) -> Void
    let onReturnToForest: () -> Void
    let onMapAction: (AdventureMapCommand.Action) -> Void
    @Environment(\.dismiss) private var dismiss

    private var world: ChapterMapWorld { store.world }
    private var presentation: ChapterMapPresentation { store.presentation ?? initialPresentation }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                content
            }
            .padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 26)
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        .foregroundColor(AdventurePalette.ink)
        .background(AdventurePalette.paper.ignoresSafeArea())
    }

    @ViewBuilder private var content: some View {
        switch presentation {
        case .encounter(let id): if let node = world.node(id) { encounter(node) }
        case .treasure(let id): if let node = world.node(id) { treasure(node) }
        case .reward(let id): if let node = world.node(id) { reward(node) }
        case .victory(let id): if let node = world.node(id) { victory(node) }
        case .defeat: defeat
        case .inventory: inventory
        case .journal: journal
        case .world: worldMap
        case .chapterClear: chapterClear
        }
    }

    // MARK: Encounters

    @ViewBuilder private func encounter(_ node: ChapterMapNode) -> some View {
        switch node.kind {
        case .monster, .boss: battleIntro(node)
        case .shrine: shrine(node)
        case .bridge: gate(node)
        case .village, .camp: restStop(node)
        default:
            hero(node, kicker: node.kind.title)
            message(node.detail)
            AdventurePrimaryButton("地図に戻る") { close() }
        }
    }

    private func battleIntro(_ node: ChapterMapNode) -> some View {
        VStack(spacing: 16) {
            hero(node, kicker: node.kind == .boss ? "BOSS BATTLE" : "STORY BATTLE")
            message(node.detail)
            HStack(spacing: 10) {
                statPill("Lv.\(store.progress.enemyStats(for: node)?.level ?? 1)　敵HP \(store.progress.enemyStats(for: node)?.hp ?? node.enemyHP)", symbol: "bolt.heart.fill")
                statPill("攻撃 \(store.progress.enemyStats(for: node)?.attack ?? node.enemyAttack)", symbol: "flame.fill")
            }
            HStack(spacing: 10) {
                statPill("あなた \(store.progress.hp)/\(store.progress.maximumHP)", symbol: "heart.fill")
                statPill("攻撃 \(store.progress.playerAttack)", symbol: "sparkles")
            }
            Text("問題に正解すると攻撃、不正解だと反撃を受けます。HPが0になると1コマ戻ります。")
                .font(.system(size: 11)).foregroundColor(AdventurePalette.muted).multilineTextAlignment(.center)
            if let error = store.battleError {
                Text(error).font(.system(size: 12, weight: .semibold)).foregroundColor(.red).multilineTextAlignment(.center)
            }
            AdventurePrimaryButton("クイズで戦う", symbol: "bolt.shield.fill") {
                if store.startBattle() {
                    onBattleStart()
                    store.presentation = nil
                    dismiss()
                }
            }
            .disabled(store.progress.hp == 0)
            .accessibilityIdentifier("chapterMap.battle.start")
            if store.progress.potions > 0 && store.progress.hp < store.progress.maximumHP {
                secondaryButton("回復薬を使う（残り\(store.progress.potions)） · HP＋\(store.progress.potionHealing)", symbol: "cross.case.fill") {
                    store.usePotion()
                }
            }
            secondaryButton("いったん引き返す", symbol: "arrow.uturn.backward") { store.retreat(); dismiss() }
        }
    }

    private func shrine(_ node: ChapterMapNode) -> some View {
        VStack(spacing: 16) {
            hero(node, kicker: "ANCIENT KEY")
            if store.progress.hasKey {
                rewardBox("\(world.keyName)を手に入れた！\n\(world.node(ChapterMapWorld.gateNodeID)?.name ?? "封印")へ向かおう")
                AdventurePrimaryButton("地図に戻る") { close() }
            } else {
                message(node.detail)
                AdventurePrimaryButton("\(world.keyName)を手に入れる", symbol: "key.fill") { store.takeKey() }
                    .accessibilityIdentifier("chapterMap.takeKey")
            }
        }
    }

    private func gate(_ node: ChapterMapNode) -> some View {
        let open = store.progress.clearedNodeIDs.contains(node.id)
        return VStack(spacing: 16) {
            hero(node, kicker: "SEALED GATE")
            if open {
                rewardBox("\(world.keyName)で封印が解けた！\nこの先に\(world.node(ChapterMapWorld.bossNodeID)?.name ?? "守り手")が待っている")
            } else {
                message(node.detail)
            }
            AdventurePrimaryButton("地図に戻る") { close() }
        }
    }

    private func restStop(_ node: ChapterMapNode) -> some View {
        VStack(spacing: 16) {
            hero(node, kicker: node.kind == .village ? "TOWN" : "REST POINT")
            message(node.detail)
            VStack(spacing: 6) {
                HStack {
                    Text("HP").font(.system(size: 12, weight: .bold))
                    Spacer()
                    Text("\(store.progress.hp) / \(store.progress.maximumHP)").font(.system(size: 12)).monospacedDigit()
                }
                AdventureHPBar(value: store.progress.hp, maximum: store.progress.maximumHP)
            }
            .padding(14).background(AdventurePalette.line.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
            AdventurePrimaryButton(store.progress.hp == store.progress.maximumHP ? "HPは満タンです" : "休んでHPを全回復", symbol: "bed.double.fill") {
                store.rest()
                AudioManager.shared.playTittleSound()
            }
            .disabled(store.progress.hp == store.progress.maximumHP)
            .accessibilityIdentifier("chapterMap.rest")
            Text(store.progress.checkpointID == node.id ? "ここが復帰地点です" : "休むと、ここが復帰地点になります")
                .font(.system(size: 11)).foregroundColor(AdventurePalette.muted)
            secondaryButton("旅の物語を読む", symbol: "book.closed") { store.presentation = .journal }
            secondaryButton("地図に戻る", symbol: "map") { close() }
        }
    }

    // MARK: Treasure & results

    private func treasure(_ node: ChapterMapNode) -> some View {
        VStack(spacing: 16) {
            hero(node, kicker: "TREASURE")
            message(node.detail)
            AdventurePrimaryButton("宝箱を開ける", symbol: "shippingbox.fill") { store.openTreasure() }
                .accessibilityIdentifier("chapterMap.openTreasure")
        }
    }

    private func reward(_ node: ChapterMapNode) -> some View {
        VStack(spacing: 16) {
            eyebrow("YOU FOUND")
            AdventureIllustration(kind: .treasure, completed: true).frame(width: 140, height: 120)
                .background(style.patch.opacity(0.45), in: Circle())
            Text(node.name).font(.system(size: 24, weight: .bold, design: .serif))
            rewardBox(rewardText(node))
            rewardStatus
            AdventurePrimaryButton("地図に戻る") { close() }
        }
    }

    private func rewardText(_ node: ChapterMapNode) -> String {
        let stats = store.progress.enemyStats(for: node)
        var lines = ["\(stats?.coins ?? node.coins) コイン"]
        if let experience = stats?.experience, experience > 0 { lines.append("\(experience) EXP") }
        if node.grantsPotion { lines.append("冒険用の回復薬 ×1") }
        return lines.joined(separator: "\n")
    }

    private func victory(_ node: ChapterMapNode) -> some View {
        VStack(spacing: 16) {
            eyebrow(node.kind == .boss ? "BOSS DEFEATED" : "VICTORY")
            hero(node, kicker: nil)
            Text("勝利！").font(.system(size: 30, weight: .bold, design: .serif))
            rewardBox("\(store.progress.rewardCoins(for: node.id)) コイン · \(store.progress.rewardExperience(for: node.id)) EXP")
            if let award = store.otomoAward { rewardBox("\(award.name)  +\(award.experience) EXP") }
            if node.kind == .boss {
                message("\(world.node(ChapterMapWorld.exitNodeID)?.name ?? "次の土地")への道がひらけた。")
            }
            rewardStatus
            AdventurePrimaryButton("地図に戻る") { close() }
        }
    }

    private var defeat: some View {
        VStack(spacing: 16) {
            eyebrow("DEFEATED")
            Image(systemName: "heart.slash.fill").font(.system(size: 54)).foregroundColor(Color(hex: "B5523B"))
            Text("力尽きてしまった").font(.system(size: 25, weight: .bold, design: .serif))
            message("1コマ前に戻りました。回復薬を使うか、町や休憩所で休んでから、もう一度挑もう。")
            if let award = store.otomoAward { rewardBox("\(award.name)  +\(award.experience) EXP") }
            if store.progress.potions > 0 {
                AdventurePrimaryButton("回復薬を使う · HP＋\(store.progress.potionHealing)", symbol: "cross.case.fill") { store.usePotion() }
                    .disabled(store.progress.hp == store.progress.maximumHP)
            }
            secondaryButton("地図に戻る", symbol: "map") { close() }
        }
    }

    @ViewBuilder private var rewardStatus: some View {
        if store.isPreview {
            Text("プレビューではコインを受け取りません").font(.system(size: 11)).foregroundColor(AdventurePalette.muted)
        } else if let message = store.rewardMessage {
            Text(message).font(.system(size: 11)).foregroundColor(AdventurePalette.muted).multilineTextAlignment(.center)
        } else if store.isDeliveringRewards {
            Label("コインを受け取っています…", systemImage: "arrow.triangle.2.circlepath").font(.system(size: 11)).foregroundColor(AdventurePalette.muted)
        }
    }

    // MARK: Menus

    private var inventory: some View {
        VStack(spacing: 16) {
            eyebrow("YOUR INVENTORY")
            Text("旅のもちもの").font(.system(size: 27, weight: .bold, design: .serif))
            row("冒険用の回復薬", symbol: "cross.case.fill", status: "\(store.progress.potions) 個")
            AdventurePrimaryButton("回復薬を使う · HP＋\(store.progress.potionHealing)", symbol: "heart.fill") { store.usePotion() }
                .disabled(store.progress.potions == 0 || store.progress.hp == store.progress.maximumHP || store.progress.battle != nil)
            row(world.keyName, symbol: "key.fill", status: store.progress.hasKey ? "入手済み" : "未入手")
            row("この章で獲得したコイン", symbol: "circle.circle.fill", status: "\(store.progress.earnedCoins)")
            row("所持コイン", symbol: "creditcard.fill", status: coinLabel)
            Divider()
            HStack(spacing: 8) {
                mapButton("全体", symbol: "arrow.up.left.and.arrow.down.right", action: .overview)
                mapButton("現在地", symbol: "location.fill", action: .locate)
            }
            Label("出題：ITパスポート", systemImage: "book.closed.fill")
                .font(.system(size: 13, weight: .semibold)).frame(maxWidth: .infinity, alignment: .leading)
                .padding(14).background(AdventurePalette.line.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
            Text("冒険の記録は、この端末に自動保存されます。").font(.system(size: 11)).foregroundColor(AdventurePalette.muted)
        }
    }

    private var journal: some View {
        VStack(alignment: .leading, spacing: 12) {
            eyebrow("STORY JOURNAL")
            Text("\(world.title)の物語").font(.system(size: 25, weight: .bold, design: .serif))
            Text("読んだ場面は、何度でも読み返せます。進行には影響しません。")
                .font(.system(size: 12)).foregroundColor(AdventurePalette.muted)
            ForEach(Array(world.storyOrder.enumerated()), id: \.element) { index, id in
                if let scene = world.scene(id) {
                    let unlocked = store.progress.isSceneUnlocked(id)
                    Button { store.replayStory(id) } label: {
                        HStack(spacing: 12) {
                            Text("\(index + 1)").font(.system(size: 12, weight: .bold)).monospacedDigit()
                                .frame(width: 28, height: 28).background(unlocked ? style.badge : AdventurePalette.line, in: Circle())
                                .foregroundColor(.white)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(unlocked ? scene.title : "？？？").font(.system(size: 14, weight: .semibold))
                                Text(unlocked ? scene.location : "まだ読んでいない場面").font(.system(size: 11)).foregroundColor(AdventurePalette.muted)
                            }
                            Spacer()
                            Image(systemName: unlocked ? "book.closed" : "lock.fill").foregroundColor(AdventurePalette.muted)
                        }
                        .padding(12).background(AdventurePalette.line.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain).disabled(!unlocked || store.progress.battle != nil)
                    .accessibilityIdentifier("chapterMap.journal.\(id)")
                }
            }
            AdventurePrimaryButton("地図に戻る") { close() }.padding(.top, 6)
        }
    }

    private var worldMap: some View {
        VStack(spacing: 14) {
            eyebrow("WORLD MAP")
            Text("忘却の大陸").font(.system(size: 29, weight: .bold, design: .serif))
            message("六つの土地をめぐる、長い旅。")
            Button(action: onReturnToForest) {
                row("第1章 · はじまりの森", symbol: "leaf.fill", status: "森の地図へ")
            }
            .buttonStyle(.plain).accessibilityIdentifier("chapterMap.world.forest")
            ForEach(ChapterMapWorld.all) { other in
                let unlocked = ChapterJourneyAccess.isUnlocked(other.id, forestComplete: true, defaults: defaults, accountID: store.accountID)
                let status = other.id == world.id ? "現在地"
                    : ChapterJourneyAccess.status(other.id, forestComplete: true, defaults: defaults, accountID: store.accountID)
                Button { onOpenChapter(other.id) } label: {
                    VStack(spacing: 8) {
                        Image(other.background).resizable().scaledToFill()
                            .frame(height: 92).clipped().overlay(alignment: .bottomLeading) {
                                Text("第\(other.id)章 · \(other.title)")
                                    .font(.headline).foregroundColor(.white).padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading).background(.black.opacity(0.5))
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        HStack {
                            Text(other.subtitle).font(.caption).foregroundColor(AdventurePalette.muted)
                            Spacer()
                            Label(status, systemImage: other.id == world.id ? "mappin.circle.fill" : unlocked ? "chevron.right" : "lock.fill")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .padding(12)
                    .background(AdventurePalette.ink.opacity(other.id == world.id ? 0.08 : 0.04), in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(other.id == world.id ? style.badge : .clear, lineWidth: 2))
                    .opacity(unlocked ? 1 : 0.6)
                }
                .buttonStyle(.plain).disabled(!unlocked || other.id == world.id)
                .accessibilityIdentifier("chapterMap.world.\(other.id)")
            }
            row("封印の雪原", symbol: "snowflake", status: "未開放")
            AdventurePrimaryButton("地図に戻る") { close() }
        }
    }

    private var chapterClear: some View {
        VStack(spacing: 16) {
            eyebrow("CHAPTER CLEAR")
            Image(systemName: world.symbol).font(.system(size: 62)).foregroundColor(.white)
                .frame(width: 120, height: 120).background(style.badge, in: Circle())
                .overlay(Circle().stroke(AdventurePalette.gold, lineWidth: 4))
            Text("第\(world.id)章 踏破").font(.system(size: 30, weight: .bold, design: .serif))
            message(world.ending)
            row("探索した場所", symbol: "map.fill", status: "\(store.progress.clearedNodeIDs.count) / \(world.nodes.count)")
            row("獲得したコイン", symbol: "circle.circle.fill", status: "\(store.progress.earnedCoins)")
            if let next = world.next {
                AdventurePrimaryButton("第\(next.id)章 · \(next.title)へ", symbol: next.symbol) { onOpenChapter(next.id) }
                    .accessibilityIdentifier("chapterMap.nextChapter")
            } else {
                Text("第1章〜第5章の旅を踏破しました").font(.system(size: 14, weight: .semibold))
            }
            secondaryButton("残りの宝箱を探す", symbol: "magnifyingglass") { close() }
            secondaryButton("旅の物語を読む", symbol: "book.closed") { store.presentation = .journal }
        }
    }

    // MARK: Pieces

    private func hero(_ node: ChapterMapNode, kicker: String?) -> some View {
        VStack(spacing: 12) {
            if let kicker { eyebrow(kicker) }
            Group {
                if node.isBattle, let art = world.artwork(for: node) {
                    Image(art).resizable().scaledToFit().padding(10)
                } else {
                    ChapterMapMarker(node: node, world: world, style: style,
                                     cleared: store.progress.clearedNodeIDs.contains(node.id))
                        .scaleEffect(node.kind == .treasure ? 2.1 : 1.9)
                }
            }
            .frame(width: 150, height: 140)
            .background(style.patch.opacity(0.45), in: Circle())
            Text(node.name).font(.system(size: 25, weight: .bold, design: .serif))
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func statPill(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol).font(.system(size: 12, weight: .semibold)).monospacedDigit()
            .frame(maxWidth: .infinity).padding(.vertical, 9)
            .background(AdventurePalette.line.opacity(0.5), in: Capsule())
    }

    private func row(_ title: String, symbol: String, status: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).frame(width: 23)
            Text(title).fontWeight(.semibold)
            Spacer()
            Text(status).font(.system(size: 11)).foregroundColor(AdventurePalette.muted)
        }
        .font(.system(size: 13)).padding(15)
        .background(AdventurePalette.line.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
    }

    private func secondaryButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.system(size: 13, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(AdventurePalette.line, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    private func mapButton(_ title: String, symbol: String, action: AdventureMapCommand.Action) -> some View {
        secondaryButton(title, symbol: symbol) { onMapAction(action); close() }
    }

    private func eyebrow(_ text: String) -> some View {
        Text(text).font(.system(size: 10, weight: .bold)).tracking(1.8).foregroundColor(AdventurePalette.muted)
    }
    private func message(_ text: String) -> some View {
        Text(text).font(.system(size: 13)).lineSpacing(6).multilineTextAlignment(.center)
            .foregroundColor(AdventurePalette.muted).fixedSize(horizontal: false, vertical: true)
    }
    private func rewardBox(_ text: String) -> some View {
        Text(text).font(.system(size: 15, weight: .semibold)).multilineTextAlignment(.center).lineSpacing(7)
            .frame(maxWidth: .infinity).padding(17)
            .background(AdventurePalette.line.opacity(0.5), in: RoundedRectangle(cornerRadius: 13))
    }
    private func close() { store.presentation = nil; dismiss() }
}

// MARK: - Battle

/// Full-screen quiz battle with the same effects and explanation flow as the forest.
struct ChapterMapBattleView: View {
    @ObservedObject var store: ChapterMapStore
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var connectivity = ConnectivityMonitor.shared
    @StateObject private var interstitial = Interstitial()
    private let adPresenter = AdViewControllerRepresentable()
    let avatarName: String
    @Environment(\.dismiss) private var dismiss
    @State private var isExplanationPresented = false
    @State private var explanationSelection: Int?
    @State private var isResolvingAnswer = false
    @State private var isAttackEffectVisible = false
    @State private var attackEffectIsCorrect = false
    @State private var effectSequence = 0
    @State private var visualComboCount = 0
    @State private var attackImpact: QuizAttackImpact?
    @State private var otomoSkillActivation: OtomoSkillActivation?
    @State private var monsterLungeID: UUID?
    @State private var showsIncorrectTint = false
    @State private var showsDefeatMark = false
    @State private var isFinishingBattle = false

    var body: some View {
        Group {
            if let battle = store.progress.battle, let question = battle.currentQuestion,
               let node = store.world.node(battle.nodeID) {
                battleScreen(battle: battle, question: question, node: node)
            } else {
                Color.black.opacity(0.75).ignoresSafeArea().onAppear { dismiss() }
            }
        }
        .preferredColorScheme(.light)
        .disabled(isFinishingBattle)
        .background { adPresenter.frame(width: .zero, height: .zero) }
        .onAppear { preloadAd() }
        .onChange(of: appState.shouldShowAds) { _ in preloadAd() }
        .onChange(of: connectivity.isConnected) { _ in preloadAd() }
    }

    private func battleScreen(battle: AdventureBattle, question: AdventureQuestion, node: ChapterMapNode) -> some View {
        ZStack {
            Color.clear.onAppear { syncExplanationState(battle: battle) }
            GeometryReader { geometry in
                Image(store.world.background).resizable().scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height).clipped()
            }
            .ignoresSafeArea()
            Color.black.opacity(0.35).ignoresSafeArea()
            Color.red.opacity(showsIncorrectTint ? 0.1 : 0).ignoresSafeArea()

            GeometryReader { geometry in
                let width = min(max(geometry.size.width - 32, 0), 620)
                ScrollView {
                    VStack(spacing: 16) {
                        header(node: node, battle: battle).frame(width: width)
                        QuestionCardView(question: question.question, selectedAnswerIndex: battle.selectedAnswer,
                                         correctAnswerIndex: question.correctAnswerIndex)
                            .frame(width: width)
                        enemy(node: node, battle: battle).frame(width: width)
                        playerHealth.frame(width: width)
                        AnswerSelectionView(
                            choices: question.choices,
                            correctAnswerIndex: battle.selectedAnswer == nil && !isResolvingAnswer ? nil : question.correctAnswerIndex
                        ) { index in select(index) }
                        .frame(width: width)
                        .accessibilityIdentifier("chapterMap.battle.answers")
                    }
                    .frame(width: width).frame(maxWidth: .infinity).clipped()
                    .padding(.top, 8).padding(.bottom, 32)
                }
                .scrollIndicators(.hidden)
            }

            if isExplanationPresented, let selected = explanationSelection, question.choices.indices.contains(selected) {
                Color.black.opacity(0.7).ignoresSafeArea()
                AdventureBattleExplanationModal(
                    isCorrect: battle.wasCorrect == true, question: question.question,
                    userAnswer: question.choices[selected], correctAnswer: question.choices[question.correctAnswerIndex],
                    explanation: question.explanation, guardianInterjection: nil,
                    nextTitle: nextTitle(battle), nextSymbol: nextSymbol(battle), onNext: advance)
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .quizFinisherPresentation(impact: attackImpact, avatarName: avatarName,
                                  isEnabled: !isExplanationPresented && !isFinishingBattle)
        .animation(.easeInOut(duration: 0.2), value: isExplanationPresented)
        .onAppear {
            if battle.otomo?.activation?.step == 0 && battle.selectedAnswer == nil {
                otomoSkillActivation = battle.otomo?.activation
            }
        }
    }

    /// A battle resumed after its answer was saved goes straight to the explanation.
    private func syncExplanationState(battle: AdventureBattle) {
        guard !isFinishingBattle, battle.selectedAnswer != nil, !isExplanationPresented, !isResolvingAnswer else { return }
        explanationSelection = battle.selectedAnswer
        isExplanationPresented = true
    }

    private func select(_ index: Int) {
        guard !isResolvingAnswer, let battle = store.progress.battle, battle.selectedAnswer == nil,
              let question = battle.currentQuestion, question.choices.indices.contains(index) else { return }
        isResolvingAnswer = true
        otomoSkillActivation = nil
        let isCorrect = index == question.correctAnswerIndex
        attackEffectIsCorrect = isCorrect
        monsterLungeID = isCorrect ? nil : UUID()
        if isCorrect { AudioManager.shared.playCorrectSound() } else { AudioManager.shared.playUnCorrectSound() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            guard isResolvingAnswer else { return }
            if isCorrect { AudioManager.shared.playAttackSound() } else { AudioManager.shared.playMonsterAttackSound() }
            store.answer(index)
            guard store.progress.battle?.selectedAnswer == index else { isResolvingAnswer = false; return }
            otomoSkillActivation = store.progress.battle?.otomo?.activation
            effectSequence += 1
            visualComboCount = isCorrect ? visualComboCount + 1 : 0
            attackImpact = isCorrect ? QuizAttackImpact(damage: nil, isBoosted: false, sequence: effectSequence,
                                                        comboCount: visualComboCount) : nil
            let delay = attackImpact?.hitDelay ?? 0
            withAnimation(.easeOut(duration: 0.16)) {
                isAttackEffectVisible = true
                if !isCorrect { showsIncorrectTint = true }
            }
            if isCorrect, store.progress.battle?.enemyHP == 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 + delay) {
                    AudioManager.shared.playDownSound()
                    withAnimation(.easeOut(duration: 0.16)) { showsDefeatMark = true }
                }
            }
            let effectDuration = max(isCorrect ? 1.0 + delay : 0.5,
                                     otomoSkillActivation == nil ? 0 : OtomoSkillPresentation.duration + 0.1)
            DispatchQueue.main.asyncAfter(deadline: .now() + effectDuration) {
                explanationSelection = index
                isExplanationPresented = true
                isResolvingAnswer = false
            }
        }
    }

    private func advance() {
        guard !isFinishingBattle, let battle = store.progress.battle, battle.selectedAnswer != nil else { return }
        let ended = store.progress.hp == 0 || battle.enemyHP == 0
        if ended { isFinishingBattle = true }
        isExplanationPresented = false
        explanationSelection = nil
        isAttackEffectVisible = false
        showsIncorrectTint = false
        showsDefeatMark = false
        isResolvingAnswer = false
        DispatchQueue.main.async {
            guard ended else { store.nextQuestion(); return }
            interstitial.presentAfterBattle(
                isPreview: store.isPreview,
                surface: "story_adventure_chapter\(String(format: "%02d", store.world.id))",
                from: adPresenter.viewController
            ) {
                DispatchQueue.main.async { store.nextQuestion() }
            }
        }
    }

    private func preloadAd() {
        guard !isFinishingBattle, store.progress.battle != nil else { return }
        interstitial.preloadBattleAd(isPreview: store.isPreview)
    }

    private func header(node: ChapterMapNode, battle: AdventureBattle) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(node.kind == .boss ? "BOSS BATTLE" : "STORY BATTLE")
                    .font(.system(size: 10, weight: .bold, design: .rounded)).tracking(1.4).foregroundColor(.white.opacity(0.84))
                Text("\(node.name) · 攻撃\(battle.attack)")
                    .font(.system(size: 22, weight: .bold, design: .serif)).foregroundColor(.white)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text("QUESTION \(battle.questionIndex + 1) / \(battle.questions.count)")
                    .font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.82))
            }
            .frame(maxWidth: .infinity, alignment: .leading).layoutPriority(1)
            Button { dismiss() } label: {
                Label("中断", systemImage: "pause.fill").font(.system(size: 13, weight: .bold))
                    .foregroundColor(Color("fontGray")).padding(.horizontal, 13).padding(.vertical, 10)
                    .background(.white.opacity(0.96), in: Capsule())
            }
            .fixedSize(horizontal: true, vertical: false)
            .buttonStyle(ScaleButtonStyle())
            .accessibilityIdentifier("chapterMap.battle.suspend")
        }
        .padding(.top, 4)
    }

    private func enemy(node: ChapterMapNode, battle: AdventureBattle) -> some View {
        let small = isSmallDevice()
        return VStack(spacing: 8) {
            ZStack {
                Circle().fill(.white.opacity(0.28)).frame(width: small ? 118 : 150, height: small ? 118 : 150).blur(radius: 1)
                QuizMonsterImpactView(imageName: store.world.artwork(for: node) ?? "", width: small ? 116 : 150,
                                      impact: attackImpact, isIdleEnabled: battle.enemyHP > 0 && !isExplanationPresented,
                                      lungeID: monsterLungeID, isMotionEnabled: !isExplanationPresented,
                                      showsImpactArtwork: (otomoSkillActivation?.followup ?? 0) == 0,
                                      isDefeated: showsDefeatMark)
                    .frame(width: small ? 124 : 165, height: small ? 116 : 150)
            }
            .overlay {
                ZStack {
                    if isAttackEffectVisible && attackEffectIsCorrect, let attackImpact,
                       (otomoSkillActivation?.followup ?? 0) == 0 {
                        QuizAnimatedBattleEffect(eventID: attackImpact.id.uuidString, style: attackImpact.style.effectStyle,
                                                 strength: attackImpact.comboStrength, width: small ? 100 : 160,
                                                 startDelay: attackImpact.hitDelay, isMotionEnabled: !isExplanationPresented)
                    }
                }
                .allowsHitTesting(false).accessibilityHidden(true)
            }
            .overlay {
                OtomoSkillOverlay(activation: otomoSkillActivation, placement: .enemy,
                                  delay: attackImpact?.hitDelay ?? 0, isEnabled: !isExplanationPresented)
            }
            VStack(spacing: 5) {
                HStack(spacing: 8) {
                    pill("\(node.name) Lv.\(battle.levelStats?.level ?? 1)")
                    Spacer(minLength: 8)
                    pill("\(battle.enemyHP)/\(battle.maximumEnemyHP)", reserving: "\(battle.maximumEnemyHP)/\(battle.maximumEnemyHP)")
                }
                ProgressBar3(value: Double(battle.enemyHP), maxValue: Double(max(1, battle.maximumEnemyHP)), color: Color("hpMonsterColor"))
                    .frame(maxWidth: .infinity).frame(height: 20)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(node.name)のHP \(battle.enemyHP) / \(battle.maximumEnemyHP)")
    }

    private var playerHealth: some View {
        VStack(spacing: 5) {
            HStack(spacing: 8) {
                Image(otomo: avatarName).resizable().scaledToFit().frame(width: 30, height: 30).accessibilityHidden(true)
                Text("Lv.\(store.progress.playerStats?.level ?? 1) · 攻撃\(store.progress.playerAttack)")
                    .font(.system(size: 13, weight: .bold)).foregroundColor(.white)
                Spacer(minLength: 8)
                if let otomo = store.progress.battle?.otomo { OtomoSkillStatus(battle: otomo) }
                pill("\(store.progress.hp)/\(store.progress.maximumHP)", reserving: "\(store.progress.maximumHP)/\(store.progress.maximumHP)")
            }
            ProgressBar3(value: Double(store.progress.hp), maxValue: Double(store.progress.maximumHP), color: Color("hpUserColor"))
                .frame(maxWidth: .infinity).frame(height: 20)
        }
        .overlay {
            let damage = store.progress.battle?.otomo?.lastIncoming ?? store.progress.battle?.attack
            if isAttackEffectVisible && !attackEffectIsCorrect, let damage, damage > 0 {
                QuizPlayerDamageEffectView(sequence: effectSequence, damage: damage,
                                           isMotionEnabled: !isExplanationPresented)
                    .offset(y: 15)
            }
        }
        .overlay {
            OtomoSkillOverlay(activation: otomoSkillActivation, placement: .player,
                              delay: attackImpact?.hitDelay ?? 0, isEnabled: !isExplanationPresented)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("あなたのHP \(store.progress.hp) / \(store.progress.maximumHP)")
    }

    private func pill(_ text: String, reserving template: String? = nil) -> some View {
        ZStack(alignment: .trailing) {
            if let template { Text(template).hidden() }
            Text(text)
        }
        .font(.system(size: 13, weight: .bold)).monospacedDigit().lineLimit(1).foregroundColor(.white)
        .padding(.horizontal, 10).padding(.vertical, 3)
        .background(.black.opacity(0.5), in: Capsule())
    }

    private func nextTitle(_ battle: AdventureBattle) -> String {
        if store.progress.hp == 0 { return "1コマ戻る" }
        if battle.enemyHP == 0 { return "勝利！ 報酬を見る" }
        return "次の問題へ"
    }

    private func nextSymbol(_ battle: AdventureBattle) -> String {
        if store.progress.hp == 0 { return "arrow.uturn.backward" }
        return battle.enemyHP == 0 ? "sparkles" : "arrow.right"
    }
}
