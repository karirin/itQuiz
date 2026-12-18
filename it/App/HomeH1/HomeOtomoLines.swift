import Foundation

/// オトモのセリフを選ぶときの状況。ホームへの訪問ごとに選び、表示中は固定する。
struct HomeOtomoLineContext: Equatable {
    var date: Date
    var otomoName: String
    var loginStreak: Int
    var calendar: Calendar = .current
    var chatterOffset: Int = 0
    var lineIndex: Int? = nil

    var speechStyle: HomeOtomoSpeechStyle { .forOtomo(named: otomoName) }

    enum TimeSlot: Equatable {
        case morning, daytime, night, lateNight
    }

    var timeSlot: TimeSlot {
        switch calendar.component(.hour, from: date) {
        case 5..<11: return .morning
        case 11..<21: return .daytime
        case 21..<24: return .night
        default: return .lateNight
        }
    }

    var isWeekend: Bool { calendar.isDateInWeekend(date) }

    /// 日付ごとに1つずつ増える番号。時刻やタイムゾーンの細かい違いでセリフが変わらないようにする。
    var dayNumber: Int {
        let start = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: Date(timeIntervalSince1970: 0), to: start).day ?? 0
    }
}

/// ホームの吹き出しでオトモが話すセリフ。吹き出しは2行なので、どのセリフも短くする。
enum HomeOtomoLines {
    /// 連続ログインを祝う日数。この日だけは学習の誘いより先に祝う。
    static let streakMilestones: Set<Int> = [3, 7, 14, 30, 50, 100, 200, 365]

    static func isStreakMilestone(_ streak: Int) -> Bool {
        streakMilestones.contains(streak) || (streak > 0 && streak % 100 == 0)
    }

    static func line(for suggestion: HomeOtomoSuggestion, isSubscribed: Bool, context: HomeOtomoLineContext) -> String {
        let offset = suggestion == .studyTip(.chatter) ? context.chatterOffset : 0
        let lines = candidates(for: suggestion, isSubscribed: isSubscribed, context: context)
        if let index = context.lineIndex, !lines.isEmpty {
            return lines[(index + offset) % lines.count]
        }
        return pick(from: lines,
                    key: suggestion.id, day: context.dayNumber, offset: offset)
    }

    static func randomLineIndex(for suggestion: HomeOtomoSuggestion, isSubscribed: Bool,
                                context: HomeOtomoLineContext, excluding previous: String?) -> Int {
        let lines = candidates(for: suggestion, isSubscribed: isSubscribed, context: context)
        let different = lines.indices.filter { lines[$0] != previous }
        return different.randomElement() ?? lines.indices.first ?? 0
    }

    /// 提案ごとのセリフの候補。件数を伝える提案は、言い回しが変わっても件数が分かるようにする。
    static func candidates(for suggestion: HomeOtomoSuggestion, isSubscribed: Bool, context: HomeOtomoLineContext) -> [String] {
        switch suggestion {
        case .studyPlan, .weeklyReport, .firstWeek: return [suggestion.message(isSubscribed: isSubscribed)]
        case .initialPractice:
            return context.speechStyle.lines(for: .initialPractice, fallback: [
                "はじめまして！まずは3問、一緒にやってみよう",
                "ボク、キミと冒険したいな。まずは3問！",
                "最初はカンタンな問題だよ。気軽にいこう！",
            ])
        case .learning(let activity):
            return learningLines(for: activity, isSubscribed: isSubscribed, context: context)
        case .allDone:
            return context.speechStyle.lines(for: .allDone, fallback: [
                "今日もおつかれさま！ダンジョンで腕だめししよ",
                "キミのおかげでボク、元気いっぱい！冒険いこう",
                "完ぺきな1日だね！ごほうびにダンジョンへ！",
            ]) + streakLines(context) + chatterLines(context)
        case .openLearningMode:
            return context.speechStyle.lines(for: .openLearningMode, fallback: [
                "どの分野からやる？キミが選んでいいよ！",
                "好きなところから始めよう。ボクもついてくよ",
            ]) + timeSlotLines(context) + chatterLines(context)
        case .registerName:
            return context.speechStyle.lines(for: .registerName, fallback: [
                "ねえ、キミのこと何て呼べばいい？",
                "名前を教えてくれたら、もっと仲良くなれるかも！",
            ])
        case .studyTip(let topic):
            return context.speechStyle.studyLines(for: topic, isSubscribed: isSubscribed)
        case .termQuiz(let quiz):
            return [quiz.question]
        case .loginMilestone(let streak):
            return milestoneLines(streak, context: context)
        }
    }

    private static func learningLines(for activity: HomeLearningActivity, isSubscribed: Bool, context: HomeOtomoLineContext) -> [String] {
        if activity.isCompleted {
            return context.speechStyle.lines(for: .completed(activity.questionCount),
                                             fallback: [activity.message(isSubscribed: isSubscribed)])
        }
        let remaining = activity.remainingCount
        if activity.answeredCount > 0 {
            return context.speechStyle.lines(for: .resume(remaining), fallback: [
                "あと\(remaining)問！ここでやめたらもったいないよ〜",
                "さっきの続き、ボク覚えてるよ！残り\(remaining)問",
                "もうひと押し！残り\(remaining)問でゴールだよ",
            ])
        }
        switch activity {
        case .quickQuiz:
            // 祝う日は、ほかのセリフに混ぜず必ず祝う。
            if let celebration = streakCelebration(context) { return [celebration] }
            return context.speechStyle.lines(for: .quickQuiz, fallback: [
                "今日もちょっとだけ一緒にがんばろ！",
                "3問ならすぐ終わるよ。やってみない？",
                "キミが問題を解くと、ボクも強くなれるんだ！",
            ]) + timeSlotLines(context)
        case .savedITReview(let progress):
            if !isSubscribed {
                return context.speechStyle.lines(for: .freeReview(progress.questionCount), fallback: [
                    "まちがえた問題、\(progress.questionCount)問なら無料で復習できるよ！",
                    "\(progress.questionCount)問だけ無料で復習しよ。リベンジだ！",
                ])
            }
            return context.speechStyle.lines(for: .review(progress.questionCount), fallback: [
                "前にまちがえた問題、今ならきっと解けるよ！",
                "\(progress.questionCount)問の復習が待ってるよ。リベンジしよう！",
                "まちがえた問題こそ、伸びるチャンスなんだって",
            ])
        case .scheduledReview(let count):
            return context.speechStyle.lines(for: .scheduledReview(count), fallback: [
                "そろそろ忘れかけてる問題が\(count)問あるよ",
                "\(count)問、今が覚え直すいちばんいい時だよ！",
                "苦手な\(count)問をやっつけに行こう！",
            ])
        }
    }

    private static func streakCelebration(_ context: HomeOtomoLineContext) -> String? {
        let streak = context.loginStreak
        guard isStreakMilestone(streak) else { return nil }
        return milestoneLines(streak, context: context).first
    }

    private static func milestoneLines(_ streak: Int, context: HomeOtomoLineContext) -> [String] {
        return context.speechStyle.lines(for: .milestone(streak),
                                         fallback: ["\(streak)日連続！キミの努力、ちゃんと見てるよ"])
    }

    private static func streakLines(_ context: HomeOtomoLineContext) -> [String] {
        guard context.loginStreak >= 2 else { return [] }
        return context.speechStyle.lines(for: .streak(context.loginStreak),
                                         fallback: ["\(context.loginStreak)日連続だね！明日も待ってるよ"])
    }

    private static func timeSlotLines(_ context: HomeOtomoLineContext) -> [String] {
        var lines: [String]
        switch context.timeSlot {
        case .morning:
            lines = context.speechStyle.lines(for: .morning, fallback: ["おはよう！朝の1問は頭がスッキリするよ"])
        case .daytime: lines = []
        case .night:
            lines = context.speechStyle.lines(for: .night, fallback: ["寝る前の復習は記憶に残りやすいんだって"])
        case .lateNight:
            lines = context.speechStyle.lines(for: .lateNight, fallback: ["夜ふかしさん？1問だけやったら寝よ〜"])
        }
        if context.isWeekend && context.timeSlot != .lateNight {
            lines += context.speechStyle.lines(for: .weekend, fallback: ["今日はお休み？ちょっとだけ一緒に勉強しよ"])
        }
        return lines
    }

    /// オトモの性格が見えるひとこと。学習の案内が要らない提案にだけ混ぜる。
    private static func chatterLines(_ context: HomeOtomoLineContext) -> [String] {
        var lines = context.speechStyle.conversationLines
        lines += context.speechStyle.learningChatter + context.speechStyle.terminologyChatter
        // 長い名前だと吹き出しに収まらないので、短い名前のときだけ話す。
        let name = context.otomoName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty && name.count <= 6 {
            lines += context.speechStyle.lines(for: .name(name), fallback: ["\(name)って名前、気に入ってるんだ"])
        }
        return lines
    }

    /// 日付と提案の種類から1つ選ぶ。提案ごとにずらし、切り替えても同じ番号のセリフが並ばないようにする。
    private static func pick(from lines: [String], key: String, day: Int, offset: Int) -> String {
        guard !lines.isEmpty else { return "" }
        // hashValueは起動ごとに変わるため、文字コードの和で安定した値にする。
        let keyOffset = key.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        let index = (day + keyOffset + offset) % lines.count
        return lines[(index + lines.count) % lines.count]
    }
}
