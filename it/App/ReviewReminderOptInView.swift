import SwiftUI
import UserNotifications

/// 次の学習を決めてから、システムの許諾へ進む。
struct ReviewReminderOptInView: View {
    let correctCount: Int
    let questionCount: Int
    let plan: InitialLearningPlan
    let onFinished: () -> Void
    var otomoAward: OtomoExperienceAward? = nil
    @ObservedObject private var service = PushNotificationService.shared
    @State private var hour = 20
    @State private var isRequesting = false
    @State private var errorMessage: String?
    @State private var scheduledHour: Int?
    @State private var hasLoggedImpression = false

    var body: some View {
        Group {
            if let scheduledHour {
                InitialReminderConfirmationView(plan: plan, hour: scheduledHour, onHome: onFinished)
            } else {
                InitialPracticeCompletionView(
                    correctCount: correctCount, questionCount: questionCount, plan: plan,
                    hour: $hour, isRequesting: isRequesting,
                    canEnableNotifications: service.authorizationStatus != .denied,
                    errorMessage: errorMessage,
                    variant: InitialResultExperiment().variant ?? .plan,
                    onEnable: enableReminder,
                    onSkip: {
                        GrowthAnalytics.logNotificationSoftPrompt(action: "later")
                        onFinished()
                    },
                    otomoAward: otomoAward
                )
            }
        }
        .onAppear {
            service.refreshAuthorizationStatus()
            guard plan.isOpeningLesson != true, !hasLoggedImpression else { return }
            hasLoggedImpression = true
            GrowthAnalytics.logInitialResultExposure()
            GrowthAnalytics.logNotificationSoftPrompt(action: "view")
        }
    }

    private func enableReminder() {
        guard !isRequesting else { return }
        isRequesting = true
        errorMessage = nil
        let selectedHour = hour
        GrowthAnalytics.logNotificationSoftPrompt(action: "allow", hour: selectedHour)
        service.requestInitialReminderAuthorization { granted in
            guard granted else { isRequesting = false; return }
            service.scheduleInitialLearningReminder(plan: plan, hour: selectedHour) { error in
                isRequesting = false
                if let error { errorMessage = error.localizedDescription }
                else {
                    GrowthAnalytics.logNotificationSoftPrompt(action: "scheduled", hour: selectedHour)
                    scheduledHour = selectedHour
                }
            }
        }
    }
}

#Preview {
    InitialPracticeCompletionView(correctCount: 2, questionCount: 3,
        plan: InitialLearningPlan(completedAt: Date(), incorrectCount: 1, incorrectTopics: ["情報セキュリティ"]),
        hour: .constant(20), onEnable: {}, onSkip: {})
        .environmentObject(AppState.shared)
}
