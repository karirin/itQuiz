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
    var canSelectAnswer: (Int) -> Bool = { _ in true }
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
            onSettings: { generateHapticFeedback(); onExit() },
            canSelectAnswer: canSelectAnswer,
            onAnswer: onAnswer,
            onUnknown: { generateHapticFeedback(); onUnknown() }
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
                    Button(isLearningTour ? "案内を終える" : (isLastQuestion ? "今日の学びを確認する" : "次の問題へ")) {
                        generateHapticFeedback()
                        onContinue()
                    }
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
    var variant: InitialResultVariant = .plan
    let onEnable: () -> Void
    let onSkip: () -> Void
    var otomoAward: OtomoExperienceAward? = nil
    @EnvironmentObject private var appState: AppState
    @State private var previewTopic: WeaknessCourseTopic?
    @State private var conversation = InitialPracticeConversation()

    private var suggestedTopic: WeaknessCourseTopic? {
        guard InitialPracticeConversation.offersDNS(isSubscribed: appState.isSubscribed, incorrectTopics: plan.incorrectTopics) else { return nil }
        return WeaknessCourseCatalog.topic("dns")
    }

    private var scene: LimeOnboardingScene {
        if plan.isOpeningLesson == true { return .notification }
        switch conversation.step {
        case .result: return correctCount == questionCount ? .perfect : .mistakes
        case .tomorrow: return plan.incorrectCount > 0 ? .tomorrowReview : .tomorrowNew
        case .dns: return .dns
        case .notification: return .notification
        }
    }

    var body: some View {
        LimeOnboardingView(scene: scene, onAdvance: scene == .notification ? nil : advance) {
            if plan.isOpeningLesson != true && conversation.step == .result {
                Text("\(correctCount) / \(questionCount) 問正解")
                    .font(.subheadline.bold()).foregroundStyle(FirstLearningStyle.green)
                if let otomoAward { OtomoExperienceResultCard(award: otomoAward) }
            } else if conversation.step == .tomorrow {
                VStack(spacing: 8) {
                    Text(variant == .plan ? plan.nextLearningTask : plan.nextLearningTitle).font(.headline)
                    if let topics = plan.incorrectTopics, !topics.isEmpty {
                        Text(topics.joined(separator: "・")).font(.subheadline)
                    }
                    Text(plan.nextLearningMessage).font(.footnote).foregroundStyle(.secondary)
                }
                .padding(16).frame(maxWidth: .infinity)
                .background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 18))
            }
        } actions: {
            if scene == .notification {
                reminderControls
            } else {
                if conversation.step == .dns, let topic = suggestedTopic {
                    Button("もう1問、挑戦する") {
                        generateHapticFeedback()
                        previewTopic = topic
                    }
                        .buttonStyle(LimeOnboardingButtonStyle())
                        .accessibilityIdentifier("onboarding.tryDNS")
                }
                Button(conversation.step == .dns ? "あとで・次へ" : "次へ", action: advance)
                    .buttonStyle(LimeOnboardingButtonStyle())
                    .accessibilityIdentifier("onboarding.next")
                Button("案内をスキップ") { generateHapticFeedback(); onSkip() }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("onboarding.skipResultGuide")
            }
        }
        .fullScreenCover(item: $previewTopic, onDismiss: {
            if conversation.step == .dns { conversation.advance(canOfferDNS: suggestedTopic != nil) }
        }) { topic in
            InitialPremiumPracticeFlow(topic: topic)
        }
    }

    private func advance() {
        guard previewTopic == nil, !isRequesting else { return }
        generateHapticFeedback()
        conversation.advance(canOfferDNS: suggestedTopic != nil)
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
                Button(action: { generateHapticFeedback(); onEnable() }) {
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
            Button(plan.isOpeningLesson == true ? "あとで決める" : (canEnableNotifications ? "通知なしで終える" : "ホームへ")) { generateHapticFeedback(); onSkip() }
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
        LimeOnboardingView(scene: .reminderSaved, hour: hour, onAdvance: finish) {
            VStack(spacing: 8) {
                Text(plan.nextLearningTask).font(.headline)
                if let topics = plan.incorrectTopics, !topics.isEmpty {
                    Text(topics.joined(separator: "・")).font(.subheadline)
                }
            }
        } actions: {
            Button("次へ", action: finish)
                .buttonStyle(LimeOnboardingButtonStyle())
                .accessibilityIdentifier("onboarding.finishReminder")
        }
    }

    private func finish() {
        generateHapticFeedback()
        onHome()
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
