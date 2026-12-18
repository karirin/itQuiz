import SwiftUI

/// 初回の誤答に対応する類題を1問だけ試す。通常の復習枠・テーマの無料利用枠は消費しない。
struct InitialPremiumPracticeCard: View {
    let onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("今、もう少し練習するなら", systemImage: "sparkles")
                .font(.caption.bold()).foregroundStyle(Color(hex: "477BE8"))
            Text("DNSとDHCP、区別できる？")
                .font(.headline).foregroundStyle(Color(hex: "23364D"))
            Text("さっきのテーマを、別の聞かれ方でもう1問だけ試してみましょう。")
                .font(.subheadline).foregroundStyle(.secondary)
            Button("DNSの類題を1問試す") { generateHapticFeedback(); onStart() }
                .buttonStyle(FirstLearningButtonStyle())
                .accessibilityIdentifier("onboarding.tryPremiumPractice")
            Text("この1問は無料で試せます")
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
        .padding(18)
        .background(Color(hex: "EDF2FF"), in: RoundedRectangle(cornerRadius: 22))
    }
}

struct InitialPremiumPracticeFlow: View {
    let topic: WeaknessCourseTopic
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState
    @State private var selectedAnswer: Int?
    @State private var hasAnswered = false
    @State private var showsPaywall = false
    @State private var remainingSeconds = 0

    private var question: QuizQuestion? {
        guard let sample = topic.practice.first else { return nil }
        return QuizQuestion(id: sample.id, question: sample.prompt, choices: sample.choices,
                            correctAnswerIndex: sample.correctIndex, explanation: sample.explanation)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let question {
                    if hasAnswered {
                        explanation(question)
                    } else {
                        ZStack {
                            ReviewGardenBackground()
                            ReviewExerciseContent(
                                question: question, questionIndex: 0, questionCount: 1,
                                selectedAnswerIndex: selectedAnswer, hasAnswered: false,
                                answersDisabled: false, showsTimer: false,
                                remainingSeconds: $remainingSeconds,
                                leadingButtonSymbol: "arrow.backward",
                                leadingButtonLabel: "結果に戻る",
                                leadingButtonIdentifier: "onboarding.sample.exit",
                                onSettings: { generateHapticFeedback(); dismiss() },
                                onAnswer: {
                                    guard !hasAnswered else { return }
                                    selectedAnswer = $0
                                    hasAnswered = true
                                    OtomoWeekExperiment.shared.recordAnswer(userID: AuthManager.shared.currentUserId ?? InitialLearningPlanStore.localGuestID,
                                                                            question: question, correct: $0 == question.correctAnswerIndex)
                                },
                                onUnknown: {
                                    guard !hasAnswered else { return }
                                    generateHapticFeedback()
                                    hasAnswered = true
                                    OtomoWeekExperiment.shared.recordAnswer(userID: AuthManager.shared.currentUserId ?? InitialLearningPlanStore.localGuestID,
                                                                            question: question, correct: false)
                                }
                            )
                        }
                    }
                }
            }
            .navigationTitle("無料の類題体験")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("結果に戻る") { generateHapticFeedback(); dismiss() }
                        .accessibilityIdentifier("onboarding.sample.back")
                }
            }
            .navigationDestination(isPresented: $showsPaywall) {
                PreView(audioManager: AudioManager.shared,
                        source: .course(topicID: topic.id, title: topic.title, remainingCount: 0))
            }
        }
        .preferredColorScheme(.light)
    }

    private func explanation(_ question: QuizQuestion) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Label(selectedAnswer == question.correctAnswerIndex ? "正解です！" : "ここで覚えましょう",
                      systemImage: selectedAnswer == question.correctAnswerIndex ? "checkmark.circle.fill" : "book.fill")
                    .font(.title2.bold()).foregroundStyle(Color(hex: "287C64"))
                Text("正解は \(question.choices[question.correctAnswerIndex])")
                    .font(.title3.bold())
                Text(question.explanation)
                    .font(.body).lineSpacing(5)
                if !appState.isSubscribed {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("ほかのテーマも、別の問題で", systemImage: "sparkles")
                            .font(.caption.bold()).foregroundStyle(Color(hex: "477BE8"))
                        Text("苦手を、解けるテーマに。")
                            .font(.headline)
                        Text("プレミアムなら、暗号やデジタル署名など、全10テーマの説明・類題・後日のおさらいを使えます。")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Button("プレミアムプランを見る") { generateHapticFeedback(); showsPaywall = true }
                            .buttonStyle(FirstLearningButtonStyle())
                            .accessibilityIdentifier("onboarding.sample.premium")
                    }
                    .padding(18)
                    .background(Color(hex: "EDF2FF"), in: RoundedRectangle(cornerRadius: 22))
                }
                Button("今日の結果に戻る") { generateHapticFeedback(); dismiss() }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("onboarding.sample.finish")
            }
            .padding(24)
            .frame(maxWidth: 500)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemBackground))
    }
}
