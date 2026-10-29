import Foundation

@main
enum HomeOtomoLinesTests {
    static func main() {
        var checks = 0
        func check(_ condition: @autoclosure () -> Bool, _ message: String) {
            precondition(condition(), message)
            checks += 1
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        func date(_ day: Int, _ hour: Int) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour))!
        }
        func context(day: Int = 28, hour: Int = 14, streak: Int = 1, name: String = "ネッキー") -> HomeOtomoLineContext {
            HomeOtomoLineContext(date: date(day, hour), otomoName: name, loginStreak: streak, calendar: calendar)
        }

        let fresh = DailyReviewProgress(incorrectCount: 12, questionCount: 5, answeredCount: 0)
        let quick = DailyQuickQuizProgress(questionCount: 3, answeredCount: 0)
        let suggestions: [HomeOtomoSuggestion] = [
            .initialPractice, .allDone, .openLearningMode, .registerName,
            .learning(.savedITReview(fresh)),
            .learning(.savedITReview(DailyReviewProgress(incorrectCount: 12, questionCount: 5, answeredCount: 2))),
            .learning(.quickQuiz(quick)),
            .learning(.quickQuiz(DailyQuickQuizProgress(questionCount: 3, answeredCount: 1))),
            .learning(.quickQuiz(DailyQuickQuizProgress(questionCount: 3, answeredCount: 3))),
            .learning(.scheduledReview(count: 99)),
        ]

        // 同じ日・同じ時間帯なら、開き直しても同じセリフ。
        for suggestion in suggestions {
            let first = HomeOtomoLines.line(for: suggestion, isSubscribed: true, context: context(hour: 13))
            let again = HomeOtomoLines.line(for: suggestion, isSubscribed: true, context: context(hour: 15))
            check(first == again, "同じ日のうちはセリフが変わらない: \(suggestion.id)")
        }

        // 日が変わればセリフも変わる。
        let week = Set((1...7).map {
            HomeOtomoLines.line(for: .learning(.quickQuiz(quick)), isSubscribed: true, context: context(day: $0))
        })
        check(week.count > 1, "日ごとにセリフが入れ替わる")

        // 件数を伝える提案は、どのセリフでも件数が分かる。
        for day in 1...7 {
            let scheduled = HomeOtomoLines.line(for: .learning(.scheduledReview(count: 8)), isSubscribed: true,
                                                context: context(day: day))
            check(scheduled.contains("8問"), "苦手克服の件数を伝える")
            let resumed = HomeOtomoLines.line(
                for: .learning(.savedITReview(DailyReviewProgress(incorrectCount: 12, questionCount: 5, answeredCount: 2))),
                isSubscribed: true, context: context(day: day)
            )
            check(resumed.contains("3問"), "途中再開の残り問題数を伝える")
            let free = HomeOtomoLines.line(for: .learning(.savedITReview(fresh)), isSubscribed: false, context: context(day: day))
            check(free.contains("無料"), "未加入者には無料で復習できることを伝える")
        }

        // 連続ログインの節目は、今日の3問で必ず祝う。
        check(HomeOtomoLines.line(for: .learning(.quickQuiz(quick)), isSubscribed: true, context: context(streak: 7))
              == "7日連続！キミの努力、ちゃんと見てるよ", "節目の日は連続ログインを祝う")
        check(!HomeOtomoLines.line(for: .learning(.quickQuiz(quick)), isSubscribed: true, context: context(streak: 8))
              .contains("8日連続"), "節目でない日は祝わない")

        // 時間帯のセリフは、その時間帯にだけ出る。
        let lateNight = HomeOtomoLines.candidates(for: .openLearningMode, isSubscribed: true, context: context(hour: 1))
        let daytime = HomeOtomoLines.candidates(for: .openLearningMode, isSubscribed: true, context: context(hour: 14))
        check(lateNight.contains { $0.contains("夜ふかし") }, "深夜は夜ふかしのセリフが候補に入る")
        check(!daytime.contains { $0.contains("夜ふかし") }, "昼は夜ふかしのセリフを出さない")

        // 長い名前は吹き出しに収まらないので、名前を呼ぶセリフを出さない。
        let longName = HomeOtomoLines.candidates(for: .allDone, isSubscribed: true, context: context(name: "とても長いオトモの名前"))
        check(!longName.contains { $0.contains("とても長い") }, "長い名前は話さない")

        // 実際のおとも名から口調を選び、衣装違いでも同じ人格を保つ。
        let voices: [(String, HomeOtomoSpeechStyle)] = [
            ("ネッキー", .friendly), ("ピョン吉", .energetic), ("もりこう", .relaxed),
            ("キャット夫人", .elegant), ("忍太", .ninja), ("レッドドラゴン", .brave),
            ("メカマウス", .robot), ("黄龍", .ancient),
        ]
        for (name, style) in voices {
            check(context(name: name).speechStyle == style, "おともの口調: \(name)")
        }
        check(context(name: "カゲロウ").speechStyle == .ninja, "カゲロウは忍者の口調")
        check(context(name: "バースト").speechStyle == .robot, "メカの名前にロボがなくても判別する")
        check(context(name: "月読命").speechStyle == .ancient, "神の名前に神がなくても判別する")
        check(context(name: " ロボ長 バーグ\n").speechStyle == .robot, "前後の空白を無視する")
        check(context(name: "ロボ長 バーグ".decomposedStringWithCanonicalMapping).speechStyle == .robot,
              "結合濁点を含む名前にも対応する")
        for name in ["", "未知のおとも", "とても長いオトモの名前"] {
            check(context(name: name).speechStyle == .friendly, "未知の名前は親しみやすい口調")
        }
        for companion in LimitedGachaEvent.allCases.flatMap(\.companions) {
            if let base = companion.baseCompanionName {
                check(HomeOtomoSpeechStyle.stylesByName[base] != nil, "衣装の元キャラに口調がある: \(base)")
                check(context(name: companion.name).speechStyle == context(name: base).speechStyle,
                      "衣装で口調を変えない: \(companion.name)")
            } else {
                check(HomeOtomoSpeechStyle.stylesByName[companion.name] != nil,
                      "限定オリジナルにも口調を割り当てる: \(companion.name)")
            }
        }

        // 同じ学習状況でも、おともを替えれば表示される口調が変わる。
        for suggestion in suggestions {
            let spoken = Set(voices.map { name, _ in
                HomeOtomoLines.line(for: suggestion, isSubscribed: false, context: context(name: name))
            })
            check(spoken.count == voices.count, "種類ごとに話し方が変わる: \(suggestion.id)")
        }

        for (name, _) in voices {
            let spokenContext = context(name: name)
            for suggestion in suggestions {
                check(HomeOtomoLines.line(for: suggestion, isSubscribed: true, context: context(hour: 13, name: name))
                      == HomeOtomoLines.line(for: suggestion, isSubscribed: true, context: context(hour: 15, name: name)),
                      "どの口調でも再表示でセリフが変わらない")
            }
            let free = HomeOtomoLines.candidates(for: .learning(.savedITReview(fresh)),
                                                isSubscribed: false, context: spokenContext)
            check(free.allSatisfy { $0.contains("無料") && $0.contains("5問") },
                  "口調を変えても無料復習の件数と条件を伝える: \(name)")
            let resumed = HomeOtomoLines.candidates(
                for: .learning(.savedITReview(DailyReviewProgress(incorrectCount: 12, questionCount: 5, answeredCount: 2))),
                isSubscribed: true, context: spokenContext)
            check(resumed.allSatisfy { $0.contains("3問") }, "どの口調でも残り件数を伝える: \(name)")
            let scheduled = HomeOtomoLines.candidates(for: .learning(.scheduledReview(count: 99)),
                                                     isSubscribed: true, context: spokenContext)
            check(scheduled.allSatisfy { $0.contains("99問") }, "どの口調でも苦手克服の件数を伝える: \(name)")
            for streak in [3, 7, 14, 30, 50, 100, 200, 300, 365] {
                let celebration = HomeOtomoLines.candidates(for: .learning(.quickQuiz(quick)), isSubscribed: true,
                                                            context: context(streak: streak, name: name))
                check(celebration.count == 1 && celebration[0].contains("\(streak)日連続"),
                      "どの口調でも節目のお祝いを優先する: \(name)")
            }
            // 完了後の候補は時刻・曜日で変わらないため、候補数分の日付で全セリフが選ばれる。
            let allDone = HomeOtomoLines.candidates(for: .allDone, isSubscribed: true, context: spokenContext)
            check(allDone.count >= 29, "口調ごとに十分な雑談の候補がある: \(name)")
            check(Set(allDone).count == allDone.count, "同じ雑談を重複登録しない: \(name)")
            let selected = Set((0..<allDone.count).map { offset in
                var next = spokenContext
                next.date = calendar.date(byAdding: .day, value: offset, to: spokenContext.date)!
                return HomeOtomoLines.line(for: .allDone, isSubscribed: true, context: next)
            })
            check(selected == Set(allDone), "追加した雑談が日替わりで実際に表示される: \(name)")
        }

        // 吹き出しは2行なので、どのセリフも24文字以内に収める。
        for suggestion in suggestions {
            for (name, _) in voices {
                for subscribed in [true, false] {
                    for hour in [1, 7, 14, 22] {
                        for day in [24, 25, 28] { // 土・日・平日
                            for streak in [1, 7, 365] {
                                let lines = HomeOtomoLines.candidates(for: suggestion, isSubscribed: subscribed,
                                                                      context: context(day: day, hour: hour, streak: streak, name: name))
                                check(!lines.isEmpty, "セリフの候補がある: \(suggestion.id)")
                                for line in lines {
                                    check(line.count <= 24, "セリフが長すぎる(\(line.count)文字): \(line)")
                                }
                            }
                        }
                    }
                }
            }
        }

        // 各キャラクターの名前を使った雑談も、吹き出しの幅に収める。
        let allNames = Array(HomeOtomoSpeechStyle.stylesByName.keys)
            + LimitedGachaEvent.allCases.flatMap(\.companions).map(\.name)
        for name in allNames {
            let lines = HomeOtomoLines.candidates(for: .allDone, isSubscribed: true, context: context(name: name))
            check(lines.allSatisfy { !$0.isEmpty && $0.count <= 24 }, "名前入りのセリフも24文字以内: \(name)")
        }

        print("HomeOtomoLinesTests: \(checks) checks passed")
    }
}
