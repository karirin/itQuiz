import Foundation

@main
struct QuestionTermIntroductionTests {
    static func main() {
        typealias Intro = QuestionTermIntroduction
        let suite = "QuestionTermIntroductionTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        func shouldPresent(returning: Bool = true, tutorial: Bool = true, pendingName: Bool = false,
                           storage: UserDefaults? = nil) -> Bool {
            Intro.shouldPresent(isReturningLaunch: returning, hasSeenTutorial: tutorial,
                                hasPendingNameRegistration: pendingName,
                                hasPresented: (storage ?? defaults).bool(forKey: Intro.presentedKey))
        }
        // 初回起動は、同じ起動中にチュートリアルを完了しても案内しない。
        precondition(!shouldPresent(returning: false, tutorial: false))
        precondition(!shouldPresent(returning: false, tutorial: true))
        precondition(!defaults.bool(forKey: Intro.presentedKey))
        // 名前登録や初回案内の途中にも割り込まない。
        precondition(!shouldPresent(tutorial: false))
        precondition(!shouldPresent(pendingName: true))
        // 再訪した既存ユーザーには一度だけ。表示した時点で記録する。
        precondition(shouldPresent())
        defaults.set(true, forKey: Intro.presentedKey)
        precondition(!shouldPresent())
        let relaunched = UserDefaults(suiteName: suite)!
        precondition(!shouldPresent(storage: relaunched))
        // 表示済みでも、通常のチュートリアルの状態は変更しない。
        precondition(relaunched.object(forKey: "hasSeenTutorial") == nil)
        print("QuestionTermIntroductionTests passed: first-launch suppression, onboarding exclusion, one-time persistence and relaunch")
    }
}
