import Foundation

/// オトモの吹き出しで提案する「今やるべき学習」。1件ずつ表示する。
enum HomeOtomoSuggestion: Equatable, Identifiable {
    case initialPractice
    case learning(HomeLearningActivity)
    /// 今日の学習がすべて終わった日。ダンジョンへ誘う。
    case allDone
    /// 学習データを読み込む前（未ログインなど）。完了と誤って伝えず、学習モードへ案内する。
    case openLearningMode
    /// 名前が未登録。ヘッダーの導線は押しにくい位置にあるため、吹き出しからも登録できるようにする。
    case registerName

    var id: String {
        switch self {
        case .initialPractice: return "initial_practice"
        case .learning(let activity): return activity.id
        case .allDone: return "all_done"
        case .openLearningMode: return "open_learning_mode"
        case .registerName: return "register_name"
        }
    }

    var learningActivity: HomeLearningActivity? {
        if case .learning(let activity) = self { return activity }
        return nil
    }

    var title: String {
        switch self {
        case .initialPractice: return "はじめての3問"
        case .learning(let activity): return activity.title
        case .allDone: return "今日の学習は完了！"
        case .openLearningMode: return "学習モード"
        case .registerName: return "名前を登録しよう"
        }
    }

    func message(isSubscribed: Bool) -> String {
        switch self {
        case .initialPractice:
            return "ITパスポートの問題で、学習を体験してみよう！"
        case .learning(let activity):
            return activity.message(isSubscribed: isSubscribed)
        case .allDone:
            return "よくがんばったね！ダンジョンに行こう"
        case .openLearningMode:
            return "好きな分野の問題で学習しよう！"
        case .registerName:
            return "ランキングなどに表示される名前を決めよう！"
        }
    }

    var actionTitle: String {
        switch self {
        case .initialPractice:
            return "はじめての3問"
        case .learning(let activity):
            switch activity {
            case .savedITReview:
                return "復習する（残り\(activity.remainingCount)問）"
            case .quickQuiz:
                return activity.answeredCount > 0 ? "続きから（残り\(activity.remainingCount)問）" : "3問に挑戦"
            case .scheduledReview(let count):
                return "苦手克服へ（\(count)問）"
            }
        case .allDone:
            return "ダンジョンへ"
        case .openLearningMode:
            return "学習モードへ"
        case .registerName:
            return "名前を登録する"
        }
    }

    /// 初回練習 → 既存の今日の学習 → 苦手克服の順に並べる。候補がない日は完了の提案にする。
    /// 名前登録は学習の邪魔をしないよう、いつも最後に置く。
    static func candidates(
        offersInitialPractice: Bool,
        learningActivities: [HomeLearningActivity],
        scheduledReviewCount: Int,
        isSubscribed: Bool,
        needsNameRegistration: Bool = false
    ) -> [HomeOtomoSuggestion] {
        var suggestions: [HomeOtomoSuggestion] = []
        if offersInitialPractice { suggestions.append(.initialPractice) }
        suggestions += learningActivities.filter { !$0.isCompleted }.map(HomeOtomoSuggestion.learning)
        // 苦手克服は学習モードの「苦手克服」と同じ画面へ進む。H-1では吹き出しの最後の候補にする。
        let includesScheduledReview = learningActivities.contains {
            if case .scheduledReview = $0 { return true }
            return false
        }
        if isSubscribed && scheduledReviewCount > 0 && !includesScheduledReview {
            suggestions.append(.learning(.scheduledReview(count: scheduledReviewCount)))
        }
        if suggestions.isEmpty { suggestions.append(.allDone) }
        if needsNameRegistration { suggestions.append(.registerName) }
        return suggestions
    }
}
