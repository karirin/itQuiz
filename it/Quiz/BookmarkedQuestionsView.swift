import SwiftUI

/// ブックマークした問題の一覧。答えと解説を確かめたり、まとめて解き直したりできる。
struct BookmarkedQuestionsView: View {
    @ObservedObject var store: QuestionBookmarkStore = .shared
    @ObservedObject private var appState = AppState.shared
    @State private var expandedIDs: Set<String> = []
    @State private var practiceQuestions: [QuizQuestion]?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !appState.isSubscribed {
                    Text("無料の保存枠：\(store.bookmarks.count) / \(LearningLibraryAccessPolicy.freeBookmarkLimit)問。プレミアムで無制限に保存できます。")
                        .font(.subheadline).foregroundStyle(RecoveryStyle.secondaryText)
                }
                if store.bookmarks.isEmpty {
                    RecoveryCard {
                        Text("ブックマークした問題はまだありません").font(.headline).foregroundStyle(RecoveryStyle.text)
                        Text("問題を解いたあとの解説画面で、右上のしおりボタンを押すとここに保存されます。")
                            .font(.subheadline).foregroundStyle(RecoveryStyle.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Button {
                        practiceQuestions = store.bookmarks.map(\.question).shuffled()
                    } label: {
                        Label("\(store.bookmarks.count)問を解き直す", systemImage: "play.fill")
                    }
                    .buttonStyle(RecoveryPrimaryButtonStyle(tint: .review))
                    ForEach(store.bookmarks) { bookmark in
                        bookmarkCard(bookmark)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(RecoveryStyle.background)
        .questScreen(.bookmarks)
        .navigationTitle("ブックマークした問題")
        .navigationBarTitleDisplayMode(.inline)
        .interactiveSwipeBackEnabled()
        .onAppear { store.refreshFromCloud() }
        .fullScreenCover(isPresented: Binding(
            get: { practiceQuestions != nil },
            set: { if !$0 { practiceQuestions = nil } }
        )) {
            if let practiceQuestions {
                BookmarkPracticeView(questions: practiceQuestions, store: store) { self.practiceQuestions = nil }
            }
        }
    }

    private func bookmarkCard(_ bookmark: BookmarkedQuestion) -> some View {
        let question = bookmark.question
        let isExpanded = expandedIDs.contains(bookmark.id)
        return RecoveryCard {
            if let level = question.sourceQuizLevel, !level.isEmpty {
                RecoveryTag(text: level, tint: .neutral)
            }
            HStack(alignment: .top, spacing: 8) {
                Text(question.question)
                    .font(.body).foregroundStyle(RecoveryStyle.text)
                    .lineLimit(isExpanded ? nil : 3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button {
                    generateHapticFeedback()
                    withAnimation { store.remove(bookmark) }
                } label: {
                    Image(systemName: "bookmark.fill")
                        .foregroundStyle(.orange)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("ブックマークを外す")
            }
            if isExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(question.choices.indices, id: \.self) { index in
                        choiceRow(question.choices[index], isCorrect: index == question.correctAnswerIndex)
                    }
                }
                if !question.explanation.isEmpty {
                    Text(question.explanation)
                        .font(.subheadline).foregroundStyle(RecoveryStyle.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button(isExpanded ? "閉じる" : "答えと解説を見る") {
                withAnimation {
                    if isExpanded { expandedIDs.remove(bookmark.id) } else { expandedIDs.insert(bookmark.id) }
                }
            }
            .buttonStyle(RecoveryOutlineButtonStyle(tint: .review))
        }
    }

    private func choiceRow(_ text: String, isCorrect: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: isCorrect ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isCorrect ? RecoveryStyle.done : RecoveryStyle.secondaryText)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline.weight(isCorrect ? .bold : .regular))
                .foregroundStyle(isCorrect ? RecoveryStyle.done : RecoveryStyle.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(isCorrect ? "正解" : "")
    }
}

/// 問題のブックマークと用語の関連問題を、復習と共通の演習画面で解く。
/// 時間制限は設けず、報酬や学習記録には反映しない。
struct BookmarkPracticeView: View {
    let questions: [QuizQuestion]
    @ObservedObject var store: QuestionBookmarkStore
    let resultNote: String
    let onClose: () -> Void
    @ObservedObject private var audioManager = AudioManager.shared
    @State private var index = 0

    init(questions: [QuizQuestion], store: QuestionBookmarkStore,
         resultNote: String = "覚えた問題はブックマーク一覧から外せます。", onClose: @escaping () -> Void) {
        self.questions = questions.filter(\.hasValidAnswer)
        self.store = store
        self.resultNote = resultNote
        self.onClose = onClose
    }
    @State private var selectedIndex: Int?
    @State private var correctCount = 0
    @State private var remainingSeconds = 0

    private var isFinished: Bool { index >= questions.count }

    var body: some View {
        NavigationStack {
            Group {
                if isFinished {
                    ScrollView {
                        resultCard
                            .padding(20)
                            .frame(maxWidth: 640)
                            .frame(maxWidth: .infinity)
                    }
                    .background(RecoveryStyle.background)
                } else {
                    exercise(questions[index])
                }
            }
            .questScreen(isFinished ? .results : .practice)
            .navigationTitle(isFinished ? "結果" : "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(isFinished ? .visible : .hidden, for: .navigationBar)
            .interactiveSwipeBackEnabled(onBack: onClose)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる", action: onClose)
                }
            }
        }
    }

    private func exercise(_ question: QuizQuestion) -> some View {
        ZStack {
            ReviewGardenBackground(isMotionEnabled: selectedIndex == nil)
            ReviewExerciseContent(
                question: question, questionIndex: index, questionCount: questions.count,
                selectedAnswerIndex: selectedIndex, hasAnswered: selectedIndex != nil,
                answersDisabled: selectedIndex != nil,
                showsTimer: false, remainingSeconds: $remainingSeconds,
                leadingButtonSymbol: "xmark", leadingButtonLabel: "閉じる",
                leadingButtonIdentifier: "bookmark.practice.close",
                onSettings: onClose,
                onAnswer: { answer($0, question: question) },
                onUnknown: { answer(-1, question: question) }
            )
            if let selectedIndex {
                Color.black.opacity(0.7).ignoresSafeArea()
                ModalExplanationView(
                    isPresented: .constant(true), selectedAnswerIndex: .constant(selectedIndex),
                    showAlert: .constant(false), audioManager: audioManager,
                    question: question.question,
                    userAnswer: question.choices.indices.contains(selectedIndex)
                        ? question.choices[selectedIndex] : "わからない",
                    correctAnswer: question.choices[question.correctAnswerIndex],
                    explanation: question.explanation,
                    currentQuizIndex: .constant(index), userFlag: .constant(0),
                    pauseTimer: {}, startTimer: {}, reviewQuestionCount: questions.count,
                    allowsHidingExplanation: false,
                    continueTitle: index + 1 == questions.count ? "結果を見る" : "次の問題へ",
                    onContinue: advance,
                    bookmarkQuestion: question, bookmarkStore: store
                )
            }
        }
        .fontWeight(.bold)
    }

    private func answer(_ choice: Int, question: QuizQuestion) {
        guard !isFinished, selectedIndex == nil,
              choice == -1 || question.choices.indices.contains(choice) else { return }
        generateHapticFeedback()
        selectedIndex = choice
        OtomoWeekExperiment.shared.recordAnswer(userID: AuthManager.shared.currentUserId ?? InitialLearningPlanStore.localGuestID,
                                                question: question, correct: choice == question.correctAnswerIndex)
        if choice == question.correctAnswerIndex {
            correctCount += 1
            audioManager.playCorrectSound()
        } else if choice != -1 {
            audioManager.playUnCorrectSound()
        }
    }

    private func advance() {
        guard !isFinished, selectedIndex != nil else { return }
        selectedIndex = nil
        index += 1
    }

    private var resultCard: some View {
        RecoveryCard {
            Text("\(questions.count)問中\(correctCount)問正解").font(.title3.bold()).foregroundStyle(RecoveryStyle.text)
            Text(resultNote)
                .font(.subheadline).foregroundStyle(RecoveryStyle.secondaryText)
            Button("一覧にもどる", action: onClose)
                .buttonStyle(RecoveryPrimaryButtonStyle(tint: .review))
        }
    }
}
