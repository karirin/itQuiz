import Foundation

/// オトモの吹き出しに1件ずつ表示する、今日の学習と日替わりの提案。
enum HomeOtomoSuggestion: Equatable, Identifiable {
    case initialPractice
    case firstWeek(OtomoWeekOffer)
    case learning(HomeLearningActivity)
    /// 今日の学習がすべて終わった日。ダンジョンへ誘う。
    case allDone
    /// 学習データを読み込む前（未ログインなど）。完了と誤って伝えず、学習モードへ案内する。
    case openLearningMode
    /// 名前が未登録。ヘッダーの導線は押しにくい位置にあるため、吹き出しからも登録できるようにする。
    case registerName
    case studyTip(HomeOtomoStudyTopic)
    case termQuiz(HomeOtomoTermQuiz)
    case studyPlan, weeklyReport
    case loginMilestone(Int)

    var id: String {
        switch self {
        case .firstWeek(let offer): return "otomo_week_\(offer.day)"
        case .initialPractice: return "initial_practice"
        case .learning(let activity): return activity.id
        case .allDone: return "all_done"
        case .openLearningMode: return "open_learning_mode"
        case .registerName: return "register_name"
        case .studyTip(let topic): return "study_tip_" + topic.rawValue
        case .termQuiz(let quiz): return "term_quiz_" + quiz.rawValue
        case .studyPlan: return "study_plan"
        case .weeklyReport: return "weekly_report"
        case .loginMilestone(let streak): return "login_milestone_\(streak)"
        }
    }

    var learningActivity: HomeLearningActivity? {
        if case .learning(let activity) = self { return activity }
        return nil
    }

    var title: String {
        switch self {
        case .firstWeek(let offer):
            switch offer.kind {
            case .retry: return "昨日の1問に再挑戦"
            case .newThree: return "今日の新しい3問"
            case .warmupOne: return "今日の1問"
            }
        case .initialPractice: return "はじめての3問"
        case .learning(let activity): return activity.title
        case .allDone: return "今日の学習は完了！"
        case .openLearningMode: return "学習モード"
        case .registerName: return "名前を登録しよう"
        case .studyTip(let topic): return topic.title
        case .termQuiz: return "用語クイズ"
        case .studyPlan: return "今日の学習計画"
        case .weeklyReport: return "週間レポート"
        case .loginMilestone: return "連続ログイン"
        }
    }

    func message(isSubscribed: Bool) -> String {
        switch self {
        case .firstWeek(let offer):
            switch offer.kind {
            case .retry(let question):
                if let index = InitialPracticeContent.questions.firstIndex(where: { $0.question == question.question }) {
                    return "昨日の\(InitialPracticeContent.reviewTopics[index])の問題、もう一回やってみる？"
                }
                return "昨日まちがえた問題、一緒にもう一回やってみよう！"
            case .newThree: return "昨日は全問正解！ 今日は新しい3問、いってみよう！"
            case .warmupOne: return "おかえり！ 今日は1問から始めようか"
            }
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
        case .studyTip(let topic):
            return topic.message
        case .termQuiz(let quiz):
            return quiz.question
        case .studyPlan: return "試験日までに、今日は何問解くか確認しよう"
        case .weeklyReport: return "先週の学習記録をまとめたよ"
        case .loginMilestone(let streak):
            return "\(streak)日連続！今日も会えてうれしいよ"
        }
    }

    var actionTitle: String {
        switch self {
        case .firstWeek(let offer):
            switch offer.kind {
            case .retry: return "この1問に再挑戦"
            case .newThree: return "新しい3問に挑戦"
            case .warmupOne: return "1問やってみる"
            }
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
        case .studyTip(let topic):
            return topic.actionTitle
        case .termQuiz:
            return "答えを用語集で見る"
        case .studyPlan: return "学習計画を見る"
        case .weeklyReport: return "週間レポートを見る"
        case .loginMilestone:
            return "学習の記録を見る"
        }
    }

    /// 通常は今日の学習1件と、別の話題1件を表示する。
    static func candidates(
        offersInitialPractice: Bool,
        learningActivities: [HomeLearningActivity],
        scheduledReviewCount: Int,
        isSubscribed: Bool,
        needsNameRegistration: Bool = false,
        allowsPremiumTips: Bool = true,
        offersMoreReview: Bool = false,
        hasMissionReward: Bool = false,
        loginStreak: Int = 0,
        randomizesTopics: Bool = false,
        date: Date = Date(),
        calendar: Calendar = .current
    ) -> [HomeOtomoSuggestion] {
        if offersInitialPractice {
            return needsNameRegistration ? [.initialPractice, .registerName] : [.initialPractice]
        }

        let pending = learningActivities.filter { !$0.isCompleted }
        let savedReview = pending.first {
            if case .savedITReview = $0 { return true }
            return false
        }
        let primary: HomeOtomoSuggestion
        if let savedReview {
            primary = .learning(savedReview)
        } else if isSubscribed && scheduledReviewCount > 0 {
            primary = .learning(.scheduledReview(count: scheduledReviewCount))
        } else if offersMoreReview && !isSubscribed && allowsPremiumTips {
            primary = .studyTip(.moreReview)
        } else {
            primary = pending.first.map(HomeOtomoSuggestion.learning) ?? .allDone
        }

        if randomizesTopics {
            var choices: [Self] = [primary]
            let topics: [HomeOtomoStudyTopic] = [.theme, .bookmarks, .story, .chatter]
            choices += topics.map(Self.studyTip)
            choices += HomeOtomoTermQuiz.allCases.map(Self.termQuiz)
            if hasMissionReward { choices.append(.studyTip(.missionReward)) }
            if !isSubscribed && allowsPremiumTips {
                choices += [.studyTip(.unlimitedBookmarks), .studyTip(.fullGlossary)]
            }
            if HomeOtomoLines.isStreakMilestone(loginStreak) {
                choices.append(.loginMilestone(loginStreak))
            }
            return choices
        }

        // 「今日の3問」はセリフ自体で節目を祝うので、同じ内容の提案を重ねない。
        if HomeOtomoLines.isStreakMilestone(loginStreak) {
            switch primary {
            case .learning(.quickQuiz): break
            default: return [primary, .loginMilestone(loginStreak)]
            }
        }
        return [primary, dailyRecommendation(isSubscribed: isSubscribed || !allowsPremiumTips,
                                              hasMissionReward: hasMissionReward, date: date, calendar: calendar)]
    }

    private static func dailyRecommendation(isSubscribed: Bool, hasMissionReward: Bool,
                                            date: Date, calendar: Calendar) -> Self {
        let day = HomeOtomoLineContext(date: date, otomoName: "", loginStreak: 0, calendar: calendar).dayNumber
        let cycle = ((day % 14) + 14) % 14
        if !isSubscribed {
            if cycle == 0 { return .studyTip(.unlimitedBookmarks) }
            if cycle == 7 { return .studyTip(.fullGlossary) }
        }

        let topics: [HomeOtomoStudyTopic] = [.theme, .bookmarks, .story, .glossary, .chatter, .missionReward]
        let index = ((day % topics.count) + topics.count) % topics.count
        switch topics[index] {
        case .glossary:
            return .termQuiz(.rotating((day - index) / topics.count))
        case .missionReward where !hasMissionReward:
            return .studyTip(.story)
        default:
            return .studyTip(topics[index])
        }
    }
}

/// 学習の話題とボタンの行き先を一致させる。無料で使える範囲を有料限定とは案内しない。
enum HomeOtomoStudyTopic: String, CaseIterable, Identifiable {
    case theme, bookmarks, glossary, story, chatter, missionReward, unlimitedBookmarks, fullGlossary, moreReview

    var id: String { rawValue }

    var requiresPremium: Bool { self == .unlimitedBookmarks || self == .fullGlossary || self == .moreReview }

    var title: String {
        switch self {
        case .theme: return "テーマ学習"
        case .bookmarks: return "ブックマークを活用"
        case .glossary: return "用語をひとつ覚えよう"
        case .story: return "ストーリー"
        case .chatter: return "オトモのひとこと"
        case .missionReward: return "ミッション達成"
        case .unlimitedBookmarks: return "気になる問題を残そう"
        case .moreReview: return "無料の復習は達成！"
        case .fullGlossary: return "用語をもっと学ぼう"
        }
    }

    var message: String {
        switch self {
        case .theme: return "気になるテーマを選んで、説明から学ぼう"
        case .bookmarks: return "気になる問題はブックマークして、あとで解き直そう！"
        case .glossary: return "知らない言葉は用語集で調べてみよう！"
        case .story: return "一緒に物語の世界を探検しよう！"
        case .chatter: return "さっきの雲、宝箱の形に見えたんだ！"
        case .missionReward: return "受け取れるごほうび、見つけたよ！"
        case .unlimitedBookmarks: return "復習したい問題を、もっとまとめて残そう！"
        case .moreReview: return "いい調子！もっと復習問題を解こう！"
        case .fullGlossary: return "すべての用語の解説で、もっと理解を深めよう！"
        }
    }

    var actionTitle: String {
        switch self {
        case .theme: return "テーマを選ぶ"
        case .bookmarks: return "ブックマークを見る"
        case .glossary: return "用語集を開く"
        case .story: return "ストーリーへ"
        case .chatter: return "もうひとこと"
        case .missionReward: return "報酬を受け取りに行く"
        case .unlimitedBookmarks: return "保存枠を広げる"
        case .fullGlossary: return "すべての用語を読む"
        case .moreReview: return "復習問題を解く"
        }
    }

    /// 復習の無料枠を使い切り、実際に次の問題が残っているときだけ追加する。
    static func shouldOfferMoreReview(isSubscribed: Bool, hasResolvedSubscription: Bool,
                                     isInitialPractice: Bool, freeRemaining: Int, remainingReviewCount: Int) -> Bool {
        hasResolvedSubscription && !isSubscribed && !isInitialPractice
            && freeRemaining == 0 && remainingReviewCount > 0
    }
}

/// 答えは無料で読める用語の詳細に紐づける。
enum HomeOtomoTermQuiz: String, CaseIterable {
    case cpu = "t.cpu"
    case lan = "t.lan"
    case byte = "t.byte"
    case pdca = "s.pdca"
    case malware = "t.malware"

    var question: String {
        switch self {
        case .cpu: return "命令を実行する装置って何だっけ？"
        case .lan: return "建物の中などで使うネットワークは？"
        case .byte: return "8ビットをまとめた単位は何だっけ？"
        case .pdca: return "計画・実行・評価・改善、何のサイクル？"
        case .malware: return "悪意のあるソフトの総称は何だっけ？"
        }
    }

    static func rotating(_ day: Int) -> Self {
        let quizzes = allCases
        return quizzes[((day % quizzes.count) + quizzes.count) % quizzes.count]
    }
}
