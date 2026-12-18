import Foundation

/// この機能のお知らせは、初回起動セッションを除いて端末ごとに一度だけ表示する。
enum VideoFeatureNoticeState {
    static let storageKey = "home.hasPresentedVideoFeatureNotice.v1"

    static func needsPresentation(isFirstLaunchSession: Bool, hasPresented: Bool) -> Bool {
        !isFirstLaunchSession && !hasPresented
    }
}
