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
            pools = QuizITBasicList(isPresenting: .constant(false)).quizBeginnerList +
                QuizITStrategyListView(isPresenting: .constant(false)).quizBeginnerList +
                QuizITTechnologyListView(isPresenting: .constant(false)).quizBeginnerList +
                QuizITManagementListView(isPresenting: .constant(false)).quizBeginnerList
        case .security:
            pools = QuizESsecurityListView(isPresenting: .constant(false)).quizBeginnerList
        case .fundamentalInfo:
            pools = QuizInfoBasicListView(isPresenting: .constant(false)).quizBeginnerList +
                QuizInfoStrategyListView(isPresenting: .constant(false)).quizBeginnerList +
                QuizInfoTechnologyListView(isPresenting: .constant(false)).quizBeginnerList +
                QuizInfoManagementListView(isPresenting: .constant(false)).quizBeginnerList
        case .appliedInfo:
            pools = QuizAppliedBasicListView(isPresenting: .constant(false)).quizBeginnerList +
                QuizAppliedStrategyListView(isPresenting: .constant(false)).quizBeginnerList +
                QuizAppliedTechnologyListView(isPresenting: .constant(false)).quizBeginnerList +
                QuizAppliedManagementListView(isPresenting: .constant(false)).quizBeginnerList
        }
        var seen = Set<String>()
        return pools.filter { seen.insert($0.question).inserted }
    }
}
