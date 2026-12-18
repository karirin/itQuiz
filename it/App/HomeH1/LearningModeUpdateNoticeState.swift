import Foundation

/// 動画の案内を見た後、初回起動セッションを除いて端末ごとに一度だけ表示する。
enum LearningModeUpdateNoticeState {
    static let storageKey = "home.hasPresentedQualificationsAndMonsterLevelNotice.v1"

    static func needsPresentation(isFirstLaunchSession: Bool, hasPresentedVideoNotice: Bool,
                                  hasPresented: Bool, homeIsAvailable: Bool) -> Bool {
        homeIsAvailable && !isFirstLaunchSession && hasPresentedVideoNotice && !hasPresented
    }
}
