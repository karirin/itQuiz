import SwiftUI

struct TutorialModalView: View {
    let onStartPractice: () -> Void
    let onSkip: () -> Void
    var recordsAnalytics = true
    @State private var speechIndex = 0
    @State private var hasChosenAction = false
    private let scenes: [LimeOnboardingScene] = [.welcome, .introduction]

    var body: some View {
        LimeOnboardingView(scene: scenes[speechIndex], onAdvance: advance) {
            EmptyView()
        } actions: {
            Button("次へ", action: advance)
                .buttonStyle(LimeOnboardingButtonStyle())
                .disabled(hasChosenAction)
                .accessibilityIdentifier("onboarding.next")
            Button("あとで試す・ホームを見る") {
                guard !hasChosenAction else { return }
                generateHapticFeedback()
                hasChosenAction = true
                onSkip()
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 44).disabled(hasChosenAction)
            .accessibilityIdentifier("onboarding.skip")
        }
        .onAppear { if recordsAnalytics { GrowthAnalytics.logOnboardingStart() } }
    }

    private func advance() {
        guard !hasChosenAction else { return }
        generateHapticFeedback()
        if speechIndex < scenes.count - 1 { speechIndex += 1 }
        else {
            hasChosenAction = true
            onStartPractice()
        }
    }
}

struct InitialPracticeHomeCard: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "book.closed.fill")
                    .font(.title2)
                    .foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 4) {
                    Text("はじめての3問").font(.headline)
                    Text("ITパスポートの問題で、学習を体験")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.right.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.blue)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.systemBackground).opacity(0.96), in: RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.initialPractice")
    }
}

func isSmallDevice() -> Bool {
    UIScreen.main.bounds.width < 390
}

#Preview {
    TutorialModalView(onStartPractice: {}, onSkip: {}, recordsAnalytics: false)
}
