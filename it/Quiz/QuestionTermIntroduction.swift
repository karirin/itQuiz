import Foundation

/// 起動時点で再訪と判定された利用者に、タップで調べる機能を端末ごとに一度だけ案内する。
enum QuestionTermIntroduction {
    static let presentedKey = "quiz.questionTermLookup.introductionPresented.v2"

    static func shouldPresent(isReturningLaunch: Bool, hasSeenTutorial: Bool,
                              hasPendingNameRegistration: Bool, hasPresented: Bool) -> Bool {
        isReturningLaunch && hasSeenTutorial && !hasPendingNameRegistration && !hasPresented
    }
}
