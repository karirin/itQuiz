import SwiftUI

private enum FirstLearningStyle {
    static let ink = Color(hex: "23364D")
    static let blue = Color(hex: "477BE8")
    static let green = Color(hex: "287C64")
    static let background = LinearGradient(
        colors: [Color(hex: "EEF4FF"), Color(hex: "FAF8F2")],
        startPoint: .top, endPoint: .bottom
    )
}

struct InitialPracticeQuestionView: View {
    let question: QuizQuestion
    let questionIndex: Int
    let questionCount: Int
    let selectedAnswerIndex: Int?
    var hasAnswered = false
    let answersDisabled: Bool
    var preservesDisabledAnswerAppearance = false
    let onAnswer: (Int) -> Void
    let onUnknown: () -> Void
    let onExit: () -> Void
    @State private var remainingSeconds = 0

    var body: some View {
        ReviewExerciseContent(
            question: question,
            questionIndex: questionIndex,
            questionCount: questionCount,
            selectedAnswerIndex: selectedAnswerIndex,
            hasAnswered: hasAnswered,
            answersDisabled: answersDisabled,
            preservesDisabledAnswerAppearance: preservesDisabledAnswerAppearance,
            showsTimer: false,
            remainingSeconds: $remainingSeconds,
            leadingButtonSymbol: "house.fill",
            leadingButtonLabel: "いったんホームへ",
            leadingButtonIdentifier: "onboarding.pausePractice",
            onSettings: onExit,
            onAnswer: onAnswer,
            onUnknown: onUnknown
        )
    }
}

struct InitialPracticeExplanationCard: View {
    let question: QuizQuestion
    let selectedAnswerIndex: Int?
    let isLastQuestion: Bool
    var isLearningTour = false
    let onContinue: () -> Void

    private var isCorrect: Bool { selectedAnswerIndex == question.correctAnswerIndex }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.opacity(0.45).ignoresSafeArea()
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            if isLearningTour {
                                RecoveryCompanion(message: "解説で、答えの理由を確かめるとよい。読み終えたら『案内を終える』を選ぶのじゃ。")
                            }
                            Label(isCorrect ? "正解" : "解説で確認", systemImage: isCorrect ? "checkmark.circle.fill" : "lightbulb.fill")
                                .font(.title2.bold()).foregroundStyle(FirstLearningStyle.green)
                            Text(question.choices[question.correctAnswerIndex])
                                .font(.headline).foregroundStyle(FirstLearningStyle.ink)
                                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                                .background(FirstLearningStyle.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                            Text(question.explanation)
                                .font(.system(size: 16)).foregroundStyle(FirstLearningStyle.ink)
                                .lineSpacing(5).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(24)
                    }
                    Button(isLearningTour ? "案内を終える" : (isLastQuestion ? "今日の学びを確認する" : "次の問題へ"), action: onContinue)
                        .buttonStyle(FirstLearningButtonStyle())
                        .padding(.horizontal, 24).padding(.bottom, 24)
                        .accessibilityIdentifier("onboarding.continueExplanation")
                }
                .frame(maxWidth: 500, maxHeight: min(650, geometry.size.height - 32))
                .background(.white, in: RoundedRectangle(cornerRadius: 28))
                .padding(.horizontal, 18)
                .accessibilityAddTraits(.isModal)
            }
        }
    }
}

struct InitialPracticeCompletionView: View {
    let correctCount: Int
    let questionCount: Int
    let plan: InitialLearningPlan
    @Binding var hour: Int
    var isRequesting = false
    var canEnableNotifications = true
    var errorMessage: String? = nil
    let onEnable: () -> Void
    let onSkip: () -> Void
    var otomoAward: OtomoExperienceAward? = nil

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                celebration
                nextDayCard
                reminderControls
                if let otomoAward { OtomoExperienceResultCard(award: otomoAward) }
            }
            .padding(20)
            .frame(maxWidth: 500)
            .frame(maxWidth: .infinity)
        }
        .background(FirstLearningStyle.background.ignoresSafeArea())
        .preferredColorScheme(.light)
    }

    private var celebration: some View {
        VStack(spacing: 10) {
            Label("DAY 1 · 今日の学習は完了", systemImage: "checkmark.circle.fill")
                .font(.caption.bold())
                .foregroundStyle(FirstLearningStyle.green)
            Image("ネッキー")
                .resizable().scaledToFit().frame(width: 88, height: 88)
                .accessibilityHidden(true)
            Text("\(questionCount)問、やりきりました。")
                .font(.title2.bold()).foregroundStyle(FirstLearningStyle.ink)
            Text("はじめの一歩、おつかれさまでした。")
                .font(.subheadline).foregroundStyle(.secondary)
            HStack(spacing: 6) {
                ForEach(0..<questionCount, id: \.self) { index in
                    let isCorrect = index < correctCount
                    Image(systemName: isCorrect ? "checkmark" : "arrow.counterclockwise")
                        .font(.caption.bold())
                        .foregroundStyle(isCorrect ? FirstLearningStyle.green : Color(hex: "8E601D"))
                        .frame(width: 24, height: 24)
                        .background((isCorrect ? FirstLearningStyle.green : Color.orange).opacity(0.12), in: Circle())
                        .accessibilityHidden(true)
                }
                Text("\(correctCount) / \(questionCount) 問正解")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
    }

    private var nextDayCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("DAY 2 · 明日のあなたへ", systemImage: "sun.max")
                .font(.caption.bold()).foregroundStyle(FirstLearningStyle.green)
            Text(plan.nextLearningTitle).font(.headline).foregroundStyle(FirstLearningStyle.ink)
            if plan.incorrectCount > 0 {
                Text("復習 \(plan.incorrectCount)問")
                    .font(.caption.bold()).foregroundStyle(FirstLearningStyle.green)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(FirstLearningStyle.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                if let topics = plan.incorrectTopics, !topics.isEmpty {
                    Text(topics.joined(separator: "・"))
                        .font(.subheadline).foregroundStyle(FirstLearningStyle.ink)
                }
            }
            Text(plan.nextLearningMessage)
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(.white, in: RoundedRectangle(cornerRadius: 22))
    }

    private var reminderControls: some View {
        VStack(spacing: 8) {
            if canEnableNotifications {
                HStack {
                    Label("お知らせする時間", systemImage: "clock")
                        .font(.subheadline).foregroundStyle(FirstLearningStyle.ink)
                    Spacer()
                    Picker("お知らせする時間", selection: $hour) {
                        ForEach(6...23, id: \.self) { value in
                            Text(String(format: "%02d:00", value)).tag(value)
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("onboarding.reminderHour")
                }
                Button(action: onEnable) {
                    Label(isRequesting ? "設定しています…" : "明日の\(String(format: "%02d:00", hour))にお知らせ",
                          systemImage: "bell")
                }
                .buttonStyle(FirstLearningButtonStyle(fill: FirstLearningStyle.green))
                .accessibilityIdentifier("onboarding.allowReminder")
            }
            if let errorMessage {
                Text(errorMessage).font(.footnote).foregroundStyle(.red)
            } else if !canEnableNotifications {
                Text("通知はオフです。iPhoneの設定で許可できます。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Button(canEnableNotifications ? "通知なしで終える" : "ホームへ", action: onSkip)
                .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("onboarding.finishPractice")
            if canEnableNotifications {
                Text("明日1回のお知らせです。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .disabled(isRequesting)
    }
}

struct InitialReminderConfirmationView: View {
    let plan: InitialLearningPlan
    let hour: Int
    let onHome: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 54)).foregroundStyle(FirstLearningStyle.green)
                    .accessibilityHidden(true)
                Text("明日の準備ができました。")
                    .font(.title2.bold()).foregroundStyle(FirstLearningStyle.ink)
                Text("明日の\(String(format: "%02d:00", hour))に、学習の時間をお知らせします。")
                    .font(.subheadline).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 8) {
                    Label("明日の学習", systemImage: "sun.max")
                        .font(.caption.bold()).foregroundStyle(FirstLearningStyle.green)
                    Text(plan.incorrectCount > 0 ? "復習 \(plan.incorrectCount)問" : "FP3級の新しい3問")
                        .font(.headline).foregroundStyle(FirstLearningStyle.ink)
                    if let topics = plan.incorrectTopics, !topics.isEmpty {
                        Text(topics.joined(separator: "・"))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .background(.white, in: RoundedRectangle(cornerRadius: 22))
                Button("ホームへ", action: onHome)
                    .buttonStyle(FirstLearningButtonStyle(fill: FirstLearningStyle.green))
                    .accessibilityIdentifier("onboarding.finishReminder")
            }
            .multilineTextAlignment(.center)
            .padding(20)
            .padding(.top, 24)
            .frame(maxWidth: 500)
            .frame(maxWidth: .infinity)
        }
        .background(FirstLearningStyle.background.ignoresSafeArea())
        .preferredColorScheme(.light)
    }
}

struct FirstLearningButtonStyle: ButtonStyle {
    var fill: Color? = nil

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, 12)
            .background(LinearGradient(colors: fill.map { [$0, $0] } ?? [FirstLearningStyle.blue, Color(hex: "6B69CE")], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 17))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
