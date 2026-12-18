import SwiftUI

enum BattleCategory: String, CaseIterable, Identifiable {
    case itPassport
    case security
    case fundamentalInfo
    case appliedInfo

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .itPassport: return "ITパスポート"
        case .security: return "情報セキュリティ"
        case .fundamentalInfo: return "基本情報技術者"
        case .appliedInfo: return "応用情報技術者"
        }
    }

    var questionPool: [QuizQuestion] {
        let pools: [QuizQuestion]
        switch self {
        case .itPassport:
            pools = ITPassportQuestionBank.basic +
                ITPassportQuestionBank.strategy +
                ITPassportQuestionBank.technology +
                ITPassportQuestionBank.management
        case .security:
            pools = QuizESsecurityListView(isPresenting: .constant(false)).quizBeginnerList
        case .fundamentalInfo:
            pools = FundamentalQuestionBank.basic +
                FundamentalQuestionBank.strategy +
                FundamentalQuestionBank.technology +
                FundamentalQuestionBank.management
        case .appliedInfo:
            pools = AppliedQuestionBank.basic +
                AppliedQuestionBank.strategy +
                AppliedQuestionBank.technology +
                AppliedQuestionBank.management
        }
        var seen = Set<String>()
        return pools.filter { seen.insert($0.question).inserted }
    }
}
