import Foundation

@main
struct VideoFeatureNoticeTests {
    static func main() {
        let suite = "video-feature-notice-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        func needsNotice(firstLaunch: Bool, store: UserDefaults = defaults) -> Bool {
            VideoFeatureNoticeState.needsPresentation(
                isFirstLaunchSession: firstLaunch,
                hasPresented: store.bool(forKey: VideoFeatureNoticeState.storageKey)
            )
        }

        // 起動記録が先に保存されても、その初回セッション中は案内を表示しない。
        let firstLaunch = InitialTutorialLaunchGate.beginLaunch(defaults: defaults)
        precondition(firstLaunch && defaults.bool(forKey: InitialTutorialLaunchGate.launchKey))
        precondition(!needsNotice(firstLaunch: firstLaunch))
        defaults.set(true, forKey: "hasSeenTutorial")
        precondition(!needsNotice(firstLaunch: firstLaunch))
        precondition(!defaults.bool(forKey: VideoFeatureNoticeState.storageKey))

        // 次回起動なら対象になる。表示前に別画面へ行っても既読にしない。
        let secondLaunch = InitialTutorialLaunchGate.beginLaunch(defaults: defaults)
        precondition(!secondLaunch && needsNotice(firstLaunch: secondLaunch))
        precondition(needsNotice(firstLaunch: secondLaunch))

        // 表示時点で記録するため、閉じる・動画へ進む・強制終了後も繰り返さない。
        defaults.set(true, forKey: VideoFeatureNoticeState.storageKey)
        let reopened = UserDefaults(suiteName: suite)!
        precondition(!needsNotice(firstLaunch: false, store: reopened))
        precondition(!needsNotice(firstLaunch: true, store: reopened))

        // 旧版の起動履歴を持つ既存ユーザーも対象にする。
        defaults.removePersistentDomain(forName: suite)
        defaults.set(true, forKey: "hasLaunchedBefore")
        precondition(needsNotice(firstLaunch: InitialTutorialLaunchGate.beginLaunch(defaults: defaults)))

        // 動画→資格・モンスターレベルの順で案内する。動画を開いている間は消費しない。
        defaults.removePersistentDomain(forName: suite)
        func needsLearningUpdate(firstLaunch: Bool = false, homeIsAvailable: Bool = true,
                                 store: UserDefaults = defaults) -> Bool {
            LearningModeUpdateNoticeState.needsPresentation(
                isFirstLaunchSession: firstLaunch,
                hasPresentedVideoNotice: store.bool(forKey: VideoFeatureNoticeState.storageKey),
                hasPresented: store.bool(forKey: LearningModeUpdateNoticeState.storageKey),
                homeIsAvailable: homeIsAvailable
            )
        }
        precondition(needsNotice(firstLaunch: false) && !needsLearningUpdate())
        defaults.set(true, forKey: VideoFeatureNoticeState.storageKey)
        precondition(!needsLearningUpdate(homeIsAvailable: false))
        precondition(!defaults.bool(forKey: LearningModeUpdateNoticeState.storageKey))
        precondition(needsLearningUpdate())
        precondition(!needsLearningUpdate(firstLaunch: true))
        // 動画を既に見た既存ユーザーにも、新しい案内だけを一度表示する。
        let returningStore = UserDefaults(suiteName: suite)!
        precondition(!needsNotice(firstLaunch: false, store: returningStore))
        precondition(needsLearningUpdate(store: returningStore))
        defaults.set(true, forKey: LearningModeUpdateNoticeState.storageKey)
        let relaunchedStore = UserDefaults(suiteName: suite)!
        precondition(!needsLearningUpdate(store: relaunchedStore))
        precondition(!needsLearningUpdate(firstLaunch: true, store: relaunchedStore))
        print("PASS: initial-session exclusion, next launch, unpresented retry, persistent once-only display, legacy returning users")
        print("PASS: video precedes learning update, deferred while away, returning users, persistent once-only learning update")
    }
}
