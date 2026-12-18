import SwiftUI
import Combine

@MainActor
final class ChapterAdventureStore: ObservableObject {
    @Published private(set) var progress: ChapterProgress
    @Published private(set) var battleError: String?
    let chapter: StoryChapter
    @Published private(set) var loadError: String?
    private let repository: ChapterSaveRepository
    private let accountID: String
    let isPreview: Bool

    init(chapter: StoryChapter, accountID: String, defaults: UserDefaults = .standard, isPreview: Bool = false) {
        self.chapter = chapter
        self.progress = ChapterProgress(chapterID: chapter.id)
        repository = ChapterSaveRepository(defaults: defaults, accountID: accountID, chapterID: chapter.id)
        self.accountID = accountID
        self.isPreview = isPreview
        reload()
#if DEBUG
        if isPreview && ProcessInfo.processInfo.arguments.contains("-StoryChapterBattlePreview") {
            progress = ChapterProgress(chapterID: chapter.id)
            while progress.scene != nil { _ = progress.skipScene() }
            save()
        }
#endif
    }

    func reload() {
        do {
            progress = try repository.load()
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func save() {
        do { try repository.save(progress) }
        catch { loadError = "第\(chapter.id)章の記録を保存できませんでした。画面を閉じずに、もう一度お試しください。" }
    }

    func advanceScene() { if progress.advanceScene() { save() } }
    func previousPage() { if progress.previousPage() { save() } }
    func skipScene() { if progress.skipScene() { save() } }
    func rest() { if progress.rest() { save() } }
#if DEBUG
    func moveToStageForDebug(_ index: Int) { if progress.moveToStageForDebug(index) { battleError = nil; save() } }
#endif

    func startBattle() {
        let questions = isPreview ? AdventureQuizBank.preview : AdventureQuizBank.questions(for: .itPassport).shuffled()
        if progress.startBattle(questions: Array(questions.prefix(20))) {
            battleError = nil
            save()
        } else {
            battleError = "問題を準備できませんでした。もう一度お試しください。"
        }
    }

    func answer(_ index: Int) {
        let question = progress.battle?.currentQuestion
#if DEBUG
        let result = progress.answerForDebug(index)
#else
        let result = progress.answer(index)
#endif
        guard let correct = result else { return }
        save()
        if correct { AudioManager.shared.playCorrectSound() }
        else { AudioManager.shared.playUnCorrectSound() }
        guard !isPreview, AuthManager.shared.currentUserId == accountID else { return }
        question?.recordFirstWeekAnswer(userID: accountID, correct: correct, course: .itPassport)
        AuthManager.shared.recordAnswer(isCorrect: correct)
        if !correct, let question {
            let level = AdventureQuizBank.level(for: .itPassport)
            let answer = IncorrectAnswer(userId: accountID, quizQuestion: question.question, choices: question.choices,
                                         correctAnswerIndex: question.correctAnswerIndex, explanation: question.explanation,
                                         sourceQuizLevel: level.description)
            _ = LocalIncorrectAnswerStore.save(answer, quizLevel: level)
        }
    }

    func advanceBattle() {
        switch progress.advanceBattle() {
        case .victory: AudioManager.shared.playGameClearSound()
        case .question, .defeat, .unavailable: break
        }
        save()
    }
}

struct ChapterAdventureView: View {
    @StateObject private var store: ChapterAdventureStore
    @StateObject private var interstitial = Interstitial()
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var connectivity = ConnectivityMonitor.shared
    private let adPresenter = AdViewControllerRepresentable()
    let chapter: StoryChapter
    let avatarName: String
    var onNextChapter: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var isJournalPresented = false
    @State private var replayScene: ChapterScene?
    @State private var replayPage = 0
    @State private var isFinishingBattle = false

    private let deepSea = Color(red: 0.04, green: 0.17, blue: 0.28)
    private let cream = Color(red: 0.98, green: 0.96, blue: 0.88)

    init(chapter: StoryChapter, accountID: String, avatarName: String, isPreview: Bool = false, defaults: UserDefaults = .standard, onNextChapter: @escaping () -> Void = {}) {
        self.chapter = chapter
        self.onNextChapter = onNextChapter
        _store = StateObject(wrappedValue: ChapterAdventureStore(chapter: chapter, accountID: accountID, defaults: defaults, isPreview: isPreview))
        self.avatarName = avatarName
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let error = store.loadError {
                VStack(spacing: 20) {
                    Image(systemName: "book.closed").font(.system(size: 42))
                    Text(error).multilineTextAlignment(.center)
                    Button("読み込みをやり直す") { store.reload() }
                        .buttonStyle(ChapterActionStyle())
                }
                .foregroundColor(cream).padding(30).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let scene = replayScene ?? store.progress.scene {
                dialogue(scene: scene, page: replayScene == nil ? store.progress.page : replayPage)
            } else if let encounter = store.progress.encounter {
                battle(encounter: encounter)
            } else {
                ending
            }
        }
        .background {
            GeometryReader { geometry in
                R2Artwork(chapter.background).scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                    .overlay(LinearGradient(colors: [deepSea.opacity(0.65), deepSea.opacity(0.18), deepSea.opacity(0.75)],
                                            startPoint: .top, endPoint: .bottom))
            }.ignoresSafeArea().accessibilityHidden(true)
        }
        .preferredColorScheme(.dark)
        .interactiveSwipeBackEnabled(onBack: { dismiss() })
        .sheet(isPresented: $isJournalPresented) { journal }
        .disabled(isFinishingBattle)
        .background { adPresenter.frame(width: .zero, height: .zero) }
        .onAppear { preloadBattleAd() }
        .onChange(of: store.progress.battle != nil) { _ in preloadBattleAd() }
        .onChange(of: appState.shouldShowAds) { _ in preloadBattleAd() }
        .onChange(of: connectivity.isConnected) { _ in preloadBattleAd() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }
            .accessibilityLabel("森の地図に戻る")
            VStack(alignment: .leading, spacing: 2) {
                Text(String(format: "STORY QUEST · CHAPTER %02d", chapter.id))
                    .font(.system(size: 9, weight: .bold)).tracking(1.2).foregroundColor(cream.opacity(0.7))
                Text(chapter.title).font(.system(size: 21, weight: .bold, design: .serif))
            }
            Spacer()
            Button { isJournalPresented = true } label: {
                Image(systemName: "map.fill").frame(width: 44, height: 44)
            }
            .accessibilityLabel("章の道のりと旅の記録")
            .accessibilityIdentifier("chapter\(chapter.id).journal")
        }
        .buttonStyle(.plain).foregroundColor(cream)
        .padding(.horizontal, 10).padding(.vertical, 8)
    }

    private func dialogue(scene: ChapterScene, page: Int) -> some View {
        let line = scene.lines[page]
        let replaying = replayScene != nil
        return GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 16) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(scene.location).font(.caption).foregroundColor(cream.opacity(0.72))
                            Text(scene.title).font(.system(.title, design: .serif, weight: .bold))
                                .foregroundColor(cream)
                        }
                        Spacer()
                        Text("\((chapter.scenes.firstIndex { $0.id == scene.id } ?? 0) + 1) / \(chapter.scenes.count)")
                            .font(.caption.monospacedDigit()).foregroundColor(cream.opacity(0.75))
                    }
                    .padding(.horizontal, 20)

                    ZStack {
                        if let monster = scene.monster {
                            Image("StoryChapter\(chapter.id)Monster_\(monster)")
                                .resizable().scaledToFit()
                                .frame(width: 220, height: 220).offset(x: 54, y: -4)
                                .shadow(color: .black.opacity(0.28), radius: 10, y: 8)
                        } else {
                            Image(systemName: chapter.symbol)
                                .font(.system(size: 58)).foregroundColor(cream.opacity(0.9))
                                .shadow(radius: 10).offset(x: 86, y: -15)
                        }
                        Image(otomo: avatarName).resizable().scaledToFit()
                            .frame(width: 130, height: 145).offset(x: -90, y: 30)
                            .shadow(color: .black.opacity(0.4), radius: 12)
                    }
                    .frame(maxWidth: .infinity, minHeight: min(220, geometry.size.height * 0.31))
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Text(line.speaker.name(companion: avatarName))
                                .font(.headline).foregroundColor(deepSea)
                            Spacer()
                            Text("\(page + 1) / \(scene.lines.count)")
                                .font(.caption.monospacedDigit()).foregroundColor(.gray)
                        }
                        Rectangle().fill(deepSea.opacity(0.14)).frame(height: 1)
                        Text(line.text)
                            .font(.system(.body, design: .serif, weight: .medium))
                            .lineSpacing(7).foregroundColor(deepSea)
                            .frame(maxWidth: .infinity, minHeight: 90, alignment: .topLeading)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("chapter\(chapter.id).dialogue")
                        HStack(spacing: 10) {
                            Button {
                                if replaying { replayPage = max(0, replayPage - 1) }
                                else { store.previousPage() }
                            } label: {
                                Image(systemName: "arrow.left").frame(width: 48, height: 48)
                            }
                            .disabled(page == 0).opacity(page == 0 ? 0.35 : 1)
                            .accessibilityLabel("前のセリフ")
                            Spacer()
                            Button {
                                if replaying {
                                    if replayPage + 1 < scene.lines.count { replayPage += 1 }
                                    else { replayScene = nil }
                                } else {
                                    store.advanceScene()
                                }
                            } label: {
                                Label(page + 1 == scene.lines.count ? (replaying ? "旅の記録に戻る" : "次の場面へ") : "つづきを読む",
                                      systemImage: "arrow.right")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(minHeight: 48).padding(.horizontal, 17)
                                    .foregroundColor(cream).background(deepSea, in: Capsule())
                            }
                            .accessibilityIdentifier("chapter\(chapter.id).next")
                        }
                        .buttonStyle(.plain).foregroundColor(deepSea)
                    }
                    .padding(22)
                    .background(cream, in: RoundedRectangle(cornerRadius: 24))
                    .padding(.horizontal, 16)

                    Button(replaying ? "読み返しを閉じる" : "この場面をスキップ") {
                        if replaying { replayScene = nil }
                        else { store.skipScene() }
                    }
                    .font(.caption).foregroundColor(cream.opacity(0.82))
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("chapter\(chapter.id).skip")
                }
                .frame(maxWidth: 620).frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            }
        }
    }

    private func battle(encounter: ChapterEncounter) -> some View {
        ScrollView {
            VStack(spacing: 19) {
                Text(encounter.location)
                    .font(.caption).foregroundColor(cream.opacity(0.75))
                Image(encounter.artwork)
                    .resizable().scaledToFit()
                    .frame(height: store.progress.battle == nil ? 230 : 155)
                    .shadow(color: .black.opacity(0.3), radius: 12, y: 8)
                    .accessibilityLabel(encounter.title)
                Text(encounter.title).font(.system(.title, design: .serif, weight: .bold)).foregroundColor(cream)
                if let battle = store.progress.battle, let question = battle.currentQuestion {
                    HStack(spacing: 12) {
                        Label("HP \(store.progress.hp)/100", systemImage: "heart.fill")
                        Spacer()
                        Label("敵 \(battle.enemyHP)/\(encounter.hp)", systemImage: "bolt.fill")
                    }
                    .font(.subheadline.weight(.semibold)).foregroundColor(cream)
                    VStack(alignment: .leading, spacing: 16) {
                        Text(question.question).font(.headline).foregroundColor(deepSea)
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(question.choices.indices, id: \.self) { index in
                            Button { store.answer(index) } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Text(String(UnicodeScalar(65 + index) ?? "A"))
                                        .font(.caption.bold()).frame(width: 20)
                                    Text(question.choices[index])
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    if battle.selectedAnswer != nil && index == question.correctAnswerIndex {
                                        Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                                    }
                                }
                                .font(.subheadline).foregroundColor(deepSea)
                                .padding(13).frame(maxWidth: .infinity, alignment: .leading)
                                .background(deepSea.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain).disabled(battle.selectedAnswer != nil)
                            .accessibilityIdentifier("chapter\(chapter.id).answer.\(index)")
                        }
                        if let correct = battle.wasCorrect {
                            Text(StoryDeveloperMode.battleFeedback(correct: correct, normal: correct ? "正解！　30ダメージ" : "惜しい！　\(encounter.attack)ダメージを受けた"))
                                .font(.subheadline.bold()).foregroundColor(correct ? .green : .red)
                            Text(question.explanation).font(.subheadline).foregroundColor(deepSea)
                            Button(store.progress.hp == 0 ? "もう一度挑戦" : battle.enemyHP == 0 ? "先へ進む" : "次の問題へ") {
                                advanceBattleAfterExplanation()
                            }
                            .buttonStyle(ChapterActionStyle())
                            .accessibilityIdentifier("chapter\(chapter.id).battle.next")
                        }
                    }
                    .padding(20).background(cream, in: RoundedRectangle(cornerRadius: 20))
                } else {
                    Text(encounter.isBoss ? "これまで確かめた知識を力に、守り手へ答えを届けよう。" : "クイズで魔物に答えを届け、次の場所へ進もう。")
                        .multilineTextAlignment(.center).foregroundColor(cream)
                    Text("HP \(store.progress.hp) / 100")
                        .font(.subheadline.monospacedDigit()).foregroundColor(cream)
                    if store.progress.hp < 100 {
                        Button(chapter.restTitle) { store.rest() }
                            .buttonStyle(ChapterActionStyle())
                    }
                    if let error = store.battleError {
                        Text(error).font(.caption).foregroundColor(cream)
                    }
                    Button("クイズで戦う") { store.startBattle() }
                        .buttonStyle(ChapterActionStyle())
                        .accessibilityIdentifier("chapter\(chapter.id).battle.start")
                }
            }
            .frame(maxWidth: 520).frame(maxWidth: .infinity)
            .padding(24)
        }
    }

    private func preloadBattleAd() {
        guard !isFinishingBattle, store.progress.battle != nil else { return }
        interstitial.preloadBattleAd(isPreview: store.isPreview)
    }

    private func advanceBattleAfterExplanation() {
        guard !isFinishingBattle, let battle = store.progress.battle,
              battle.selectedAnswer != nil else { return }
        guard store.progress.hp == 0 || battle.enemyHP == 0 else {
            store.advanceBattle()
            return
        }
        isFinishingBattle = true
        interstitial.presentAfterBattle(
            isPreview: store.isPreview,
            surface: "story_adventure_chapter\(String(format: "%02d", chapter.id))",
            from: adPresenter.viewController
        ) {
            DispatchQueue.main.async {
                self.store.advanceBattle()
                self.isFinishingBattle = false
            }
        }
    }

    private var ending: some View {
        VStack(spacing: 22) {
            Image(systemName: chapter.symbol)
                .font(.system(size: 76)).foregroundColor(cream)
            Text("第\(chapter.id)章 完了")
                .font(.system(.largeTitle, design: .serif, weight: .bold)).foregroundColor(cream)
            Text(chapter.ending)
                .foregroundColor(cream).multilineTextAlignment(.center)
            if let next = StoryChapter.chapter(chapter.id + 1) {
                Button("第\(next.id)章 · \(next.title)へ", action: onNextChapter)
                    .buttonStyle(ChapterActionStyle())
                    .accessibilityIdentifier("chapter\(chapter.id).nextChapter")
            } else {
                Text("第1章〜第5章の旅を踏破しました")
                    .font(.subheadline).foregroundColor(cream)
            }
            Button("旅の記録を読む") { isJournalPresented = true }
                .buttonStyle(ChapterActionStyle())
            Button("森の地図に戻る") { dismiss() }
                .foregroundColor(cream).frame(minHeight: 48)
        }
        .padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var journal: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(chapter.title + "の道のり")
                        .font(.system(.title2, design: .serif, weight: .bold))
                        .padding(.bottom, 8)
#if DEBUG
                    debugStageJump
#endif
                    ForEach(chapter.stages.indices, id: \.self) { index in
                        let stage = chapter.stages[index]
                        if case .scene(let scene) = stage {
                            let unlocked = index < store.progress.stageIndex || store.progress.isComplete
                            Button {
                                guard unlocked else { return }
                                replayScene = scene
                                replayPage = 0
                                isJournalPresented = false
                            } label: {
                                HStack(spacing: 13) {
                                    Image(systemName: chapter.symbol).frame(width: 28)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(scene.title).fontWeight(.semibold)
                                        Text(scene.location).font(.caption).foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: unlocked ? "book.closed" : "lock.fill")
                                        .foregroundColor(.secondary)
                                }
                                .padding(14).background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 13))
                            }
                            .buttonStyle(.plain).disabled(!unlocked)
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("旅の記録")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) {
                Button("閉じる") { isJournalPresented = false }
            } }
        }
        .preferredColorScheme(.light)
    }

#if DEBUG
    /// Developer builds can open any scene, battle, or the ending without clearing earlier stages.
    private var debugStageJump: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("開発者モード：好きな場面へ移動")
                .font(.caption.bold()).foregroundColor(.secondary)
            ForEach(0...chapter.stages.count, id: \.self) { index in
                Button {
                    store.moveToStageForDebug(index)
                    replayScene = nil
                    isJournalPresented = false
                } label: {
                    HStack {
                        Text(debugStageTitle(index)).font(.subheadline)
                        Spacer()
                        if index == store.progress.stageIndex {
                            Image(systemName: "mappin.circle.fill").foregroundColor(.orange)
                        }
                    }
                    .padding(.horizontal, 14).frame(minHeight: 44)
                    .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 11))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("chapter.debug.stage.\(index)")
            }
        }
        .padding(.bottom, 12)
    }

    private func debugStageTitle(_ index: Int) -> String {
        guard chapter.stages.indices.contains(index) else { return "章の終わり" }
        switch chapter.stages[index] {
        case .scene(let scene): return "\(index + 1). \(scene.title)"
        case .battle(let encounter): return "\(index + 1). 戦闘：\(encounter.title)"
        }
    }
#endif
}

#if DEBUG
/// Separate preview storage; this never writes real progress, rewards, or answer history.
struct StoryChaptersDebugPreview: View {
    @State private var number = min(5, max(2, UserDefaults.standard.integer(forKey: "StoryChapterNumber")))
    private let defaults = UserDefaults(suiteName: "story-chapters-artwork-debug")!
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                ForEach(2...5, id: \.self) { chapter in
                    Button("第\(chapter)章") { number = chapter }
                        .font(.caption.bold()).padding(10)
                        .background(number == chapter ? Color.teal : Color.gray.opacity(0.25), in: Capsule())
                }
            }.padding(8).foregroundColor(.white).frame(maxWidth: .infinity).background(Color.black)
            if let world = ChapterMapWorld.world(number) {
                ChapterMapScreen(world: world, accountID: "artwork-preview", avatarName: "ネッキー", isPreview: true,
                                 defaults: defaults, onOpenChapter: { number = $0 }).id(number)
            }
        }
    }
}
#endif

private struct ChapterActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.bold())
            .foregroundColor(Color(red: 0.04, green: 0.17, blue: 0.28))
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, 16)
            .background(Color(red: 0.98, green: 0.96, blue: 0.88), in: RoundedRectangle(cornerRadius: 13))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Keep one full-screen presentation while advancing between chapters.
struct LaterChapterJourneyView: View {
    @State private var number: Int
    let accountID: String
    let avatarName: String
    let isPreview: Bool
    let defaults: UserDefaults

    init(number: Int, accountID: String, avatarName: String, isPreview: Bool, defaults: UserDefaults) {
        _number = State(initialValue: number)
        self.accountID = accountID
        self.avatarName = avatarName
        self.isPreview = isPreview
        self.defaults = defaults
    }

    var body: some View {
        Group {
            if let world = ChapterMapWorld.world(number) {
                ChapterMapScreen(world: world, accountID: accountID, avatarName: avatarName,
                                 isPreview: isPreview, defaults: defaults, onOpenChapter: open)
            }
        }.id(number)
    }

    /// Chapters 2–5 are explorable maps. The world map and chapter-clear
    /// screen switch chapters without leaving this full-screen presentation.
    private func open(_ chapter: Int) {
        guard chapter != number, ChapterMapWorld.world(chapter) != nil,
              ChapterJourneyAccess.isUnlocked(chapter, forestComplete: true, defaults: defaults, accountID: accountID) else { return }
        number = chapter
    }
}
