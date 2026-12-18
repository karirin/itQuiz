import SwiftUI

struct PracticeExplanationCard<Bookmark: View>: View {
    let question: QuizQuestion
    let selectedIndex: Int
    var combo = 0
    let onContinue: () -> Void
    let onHide: () -> Void
    @ViewBuilder let bookmark: () -> Bookmark
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var presented = false
    @State private var confirmsHiding = false

    private var isCorrect: Bool { selectedIndex == question.correctAnswerIndex }
    private var tint: Color { isCorrect ? PracticePalette.correct : PracticePalette.incorrect }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: isCorrect ? "star.fill" : "xmark")
                    .font(.system(size: 21, weight: .black))
                    .foregroundStyle(isCorrect ? PracticePalette.gold : .white)
                    .frame(width: 40, height: 40)
                    .background(isCorrect ? PracticePalette.accent : tint, in: Circle())
                    .overlay { Circle().strokeBorder(.white.opacity(0.8), lineWidth: 2) }
                    .rotationEffect(.degrees(presented || reduceMotion || !isCorrect ? 0 : -32))
                    .scaleEffect(presented || reduceMotion ? 1 : 0.72)
                    .animation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.52), value: presented)
                    .accessibilityHidden(true)
                Text(isCorrect ? (combo >= 2 ? "\(combo)問連続正解" : "正解") : "不正解")
                    .font(.title2.bold())
                    .foregroundStyle(isCorrect ? PracticePalette.accent : tint)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                bookmark()
            }
            .padding(.leading, 18)
            .padding(.trailing, 10)
            .padding(.vertical, 10)
            .background(isCorrect ? PracticePalette.cloud : PracticePalette.rose)

            ViewThatFits(in: .vertical) {
                details.fixedSize(horizontal: false, vertical: true)
                ScrollView { details }
            }

            Button(action: onContinue) {
                HStack(spacing: 8) {
                    Text("次の問題へ")
                    Image(systemName: "chevron.right.2").accessibilityHidden(true)
                }
                .font(.headline.bold())
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(PracticePalette.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(PracticePressStyle())
            .accessibilityIdentifier("quiz.explanation.continue")
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 20)
        }
        .foregroundStyle(PracticePalette.ink)
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .frame(maxWidth: 520)
        .onAppear { presented = true }
        .padding(16)
        .accessibilityAddTraits(.isModal)
        .confirmationDialog("次の問題から解説を非表示にしますか", isPresented: $confirmsHiding, titleVisibility: .visible) {
            Button("非表示にして次へ", action: onHide)
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("演習中のメニューから、いつでも表示できます。")
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 16) {
            answer(index: question.correctAnswerIndex, title: isCorrect ? "あなたの回答" : "正しい答え",
                   color: PracticePalette.correct)
            if !isCorrect {
                answer(index: selectedIndex, title: "あなたの回答", color: PracticePalette.incorrect)
            }
            section("解説", text: question.explanation)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PracticePalette.cloud, in: RoundedRectangle(cornerRadius: 16))
            section("問題文", text: question.question)
            Button { confirmsHiding = true } label: {
                Label("次から解説を表示しない", systemImage: "eye.slash")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(PracticePalette.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
    }

    @ViewBuilder
    private func answer(index: Int, title: String, color: Color) -> some View {
        if question.choices.indices.contains(index) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.subheadline.bold()).foregroundStyle(color)
                Text(question.choices[index])
                    .font(.body.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func section(_ title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.bold())
                .foregroundStyle(PracticePalette.secondary)
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .font(.body.weight(.regular))
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
