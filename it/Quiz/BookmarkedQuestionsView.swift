import SwiftUI

/// ブックマークした問題の一覧。答えと解説を確かめたり、まとめて解き直したりできる。
struct BookmarkedQuestionsView: View {
    @ObservedObject var store: QuestionBookmarkStore = .shared
    @State private var expandedIDs: Set<String> = []
    @State private var practiceQuestions: [QuizQuestion]?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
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
        .navigationTitle("ブックマークした問題")
        .navigationBarTitleDisplayMode(.inline)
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

/// ブックマークした問題を1問ずつ解く。報酬や学習記録には反映しない。
struct BookmarkPracticeView: View {
    let questions: [QuizQuestion]
    @ObservedObject var store: QuestionBookmarkStore
    let resultNote: String
    let onClose: () -> Void
    @State private var index = 0

    init(questions: [QuizQuestion], store: QuestionBookmarkStore,
         resultNote: String = "覚えた問題はブックマーク一覧から外せます。", onClose: @escaping () -> Void) {
        self.questions = questions
        self.store = store
        self.resultNote = resultNote
        self.onClose = onClose
    }
    @State private var selectedIndex: Int?
    @State private var correctCount = 0

    private var isFinished: Bool { index >= questions.count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if isFinished {
                        resultCard
                    } else {
                        questionCard(questions[index])
                    }
                }
                .padding(20)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .background(RecoveryStyle.background)
            .navigationTitle(isFinished ? "結果" : "\(index + 1) / \(questions.count)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる", action: onClose)
                }
            }
        }
    }

    private func questionCard(_ question: QuizQuestion) -> some View {
        RecoveryCard {
            HStack(alignment: .top) {
                Text(question.question)
                    .font(.body).foregroundStyle(RecoveryStyle.text)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button {
                    generateHapticFeedback()
                    store.toggle(question)
                } label: {
                    let isBookmarked = store.isBookmarked(question)
                    Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                        .foregroundStyle(isBookmarked ? .orange : RecoveryStyle.secondaryText)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(store.isBookmarked(question) ? "ブックマークを外す" : "ブックマークする")
            }
            VStack(spacing: 10) {
                ForEach(question.choices.indices, id: \.self) { choice in
                    choiceButton(question, choice: choice)
                }
            }
            if let selectedIndex {
                let isCorrect = selectedIndex == question.correctAnswerIndex
                Label(isCorrect ? "正解" : "不正解", systemImage: isCorrect ? "circle" : "xmark")
                    .font(.headline)
                    .foregroundStyle(isCorrect ? RecoveryStyle.done : Color.red)
                if !question.explanation.isEmpty {
                    Text(question.explanation)
                        .font(.subheadline).foregroundStyle(RecoveryStyle.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(index + 1 == questions.count ? "結果を見る" : "次の問題へ") {
                    self.selectedIndex = nil
                    index += 1
                }
                .buttonStyle(RecoveryPrimaryButtonStyle(tint: .review))
                .accessibilityIdentifier("bookmark.practice.continue")
            }
        }
    }

    private func choiceButton(_ question: QuizQuestion, choice: Int) -> some View {
        let answered = selectedIndex != nil
        let isCorrect = choice == question.correctAnswerIndex
        let isSelected = choice == selectedIndex
        let tint: Color = answered && isCorrect ? RecoveryStyle.done : (isSelected ? .red : RecoveryStyle.cardBorder)
        return Button {
            guard selectedIndex == nil else { return }
            generateHapticFeedback()
            selectedIndex = choice
            if isCorrect { correctCount += 1 }
        } label: {
            Text(question.choices[choice])
                .font(.subheadline).foregroundStyle(RecoveryStyle.text)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(.white, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(tint, lineWidth: answered && (isCorrect || isSelected) ? 2 : 1))
        }
        .buttonStyle(.plain)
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
