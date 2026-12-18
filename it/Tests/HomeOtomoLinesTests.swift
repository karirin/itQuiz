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

        let retry = HomeOtomoSuggestion.firstWeek(OtomoWeekOffer(day: 1, kind: .retry(InitialPracticeContent.questions[2])))
        check(retry.actionTitle == "この1問に再挑戦", "retry opens one question")
        check(HomeOtomoLines.line(for: retry, isSubscribed: false, context: context()).contains("DNS"), "retry names yesterday's topic")
        let perfect = HomeOtomoSuggestion.firstWeek(OtomoWeekOffer(day: 2, kind: .newThree))
        check(perfect.actionTitle == "新しい3問に挑戦", "perfect day offers three")
        let comeback = HomeOtomoSuggestion.firstWeek(OtomoWeekOffer(day: 7, kind: .warmupOne))
        check(comeback.actionTitle == "1問やってみる", "day without prior answers offers one")

        let randomPool = HomeOtomoSuggestion.candidates(offersInitialPractice: false,
            learningActivities: [.quickQuiz(.notStarted)], scheduledReviewCount: 0,
            isSubscribed: false, allowsPremiumTips: false, randomizesTopics: true)
        check(randomPool.contains(.studyTip(.chatter)), "random opening includes conversation")
        check(randomPool.contains(.studyTip(.theme)), "random opening includes theme learning")
        check(HomeOtomoTermQuiz.allCases.allSatisfy { randomPool.contains(.termQuiz($0)) }, "random opening includes all term quizzes")
        check(!randomPool.contains(.studyTip(.missionReward)), "no unclaimable reward")
        check(!randomPool.contains(.studyTip(.fullGlossary)), "unresolved subscription excludes paid prompts")
        let initialPool = HomeOtomoSuggestion.candidates(offersInitialPractice: true,
            learningActivities: [], scheduledReviewCount: 0, isSubscribed: false,
            randomizesTopics: true)
        check(initialPool == [.initialPractice], "first practice remains first")
        let phraseSuggestion = HomeOtomoSuggestion.studyTip(.chatter)
        let phrases = HomeOtomoLines.candidates(for: phraseSuggestion, isSubscribed: false, context: context())
        for previous in phrases {
            var visit = context()
            visit.lineIndex = HomeOtomoLines.randomLineIndex(for: phraseSuggestion,
                isSubscribed: false, context: visit, excluding: previous)
            let line = HomeOtomoLines.line(for: phraseSuggestion, isSubscribed: false, context: visit)
            check(line != previous, "successive visits avoid the previous phrase")
            check(line == HomeOtomoLines.line(for: phraseSuggestion, isSubscribed: false, context: visit), "rendering keeps the visit phrase stable")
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
            .loginMilestone(7),
        ] + HomeOtomoStudyTopic.allCases
            .filter { $0 != .story && $0 != .missionReward && $0 != .chatter }
            .map(HomeOtomoSuggestion.studyTip)
        let otherSuggestions: [HomeOtomoSuggestion] = [.studyTip(.story), .studyTip(.missionReward), .studyTip(.chatter)]
            + HomeOtomoTermQuiz.allCases.map(HomeOtomoSuggestion.termQuiz)

        // 同じ日・同じ時間帯なら、開き直しても同じセリフ。
        for suggestion in suggestions + otherSuggestions {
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
            ("星詠みポラリ", .scholarly), ("メンダコ メロ", .shy),
            ("屋台ねずみチュロ", .playful), ("福鈴こま犬", .guardian),
        ]
        check(Set(voices.map { $0.1 }).count == HomeOtomoSpeechStyle.allCases.count, "全口調を検証する")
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
        for suggestion in suggestions + otherSuggestions {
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

        // 通常の話題を中心に、未加入者への案内だけを低頻度で混ぜる。
        var premiumDays = 0
        var dailyTips: Set<HomeOtomoStudyTopic> = []
        var dailyQuizzes: Set<HomeOtomoTermQuiz> = []
        for offset in 0..<42 {
            let day = calendar.date(byAdding: .day, value: offset, to: date(1, 14))!
            func recommendation(on date: Date, subscribed: Bool = false, resolved: Bool = true,
                                hasReward: Bool = true) -> HomeOtomoSuggestion {
                let cards = HomeOtomoSuggestion.candidates(offersInitialPractice: false, learningActivities: [],
                    scheduledReviewCount: 0, isSubscribed: subscribed, allowsPremiumTips: resolved,
                    hasMissionReward: hasReward, date: date, calendar: calendar)
                check(cards.count == 2, "学習と提案を1件ずつ出す")
                return cards[1]
            }
            let suggestion = recommendation(on: day)
            if case .studyTip(let topic) = suggestion {
                dailyTips.insert(topic)
                if topic.requiresPremium { premiumDays += 1 }
            }
            if case .termQuiz(let quiz) = suggestion { dailyQuizzes.insert(quiz) }
            check(suggestion == recommendation(on: calendar.date(byAdding: .hour, value: 1, to: day)!),
                  "同じ日の提案は開き直しても変わらない")
            let forSubscriber = recommendation(on: day, subscribed: true)
            let waiting = recommendation(on: day, resolved: false)
            for card in [forSubscriber, waiting] {
                if case .studyTip(let tip) = card {
                    check(!tip.requiresPremium, "加入済みと購入状態の確認中は加入案内を出さない")
                }
            }
            check(recommendation(on: day, hasReward: false) != .studyTip(.missionReward),
                  "受け取れる報酬がない日はミッションを案内しない")
        }
        check(premiumDays == 6, "プレミアムの案内は14日中2日だけ")
        check(dailyTips == [.theme, .bookmarks, .story, .chatter, .missionReward, .unlimitedBookmarks, .fullGlossary],
              "テーマ学習やストーリーも日替わりで表示される")
        check(dailyQuizzes == Set(HomeOtomoTermQuiz.allCases), "用語クイズの問題も入れ替わる")
        check(dailyQuizzes.allSatisfy { LearningLibraryAccessPolicy.canReadTerm($0.rawValue, subscribed: false) },
              "用語クイズの答えは未加入者も読める")

        var chatting = context()
        let firstChatter = HomeOtomoLines.line(for: .studyTip(.chatter), isSubscribed: false, context: chatting)
        chatting.chatterOffset += 1
        check(firstChatter != HomeOtomoLines.line(for: .studyTip(.chatter), isSubscribed: false, context: chatting),
              "同じ日も、もうひとことを押すと別の雑談に切り替わる")

        let initial = HomeOtomoSuggestion.candidates(offersInitialPractice: true, learningActivities: [],
            scheduledReviewCount: 0, isSubscribed: false, needsNameRegistration: true)
        check(initial == [.initialPractice, .registerName], "初回は体験と名前登録に集中する")
        let pending = HomeOtomoSuggestion.candidates(offersInitialPractice: false,
            learningActivities: [.savedITReview(fresh)], scheduledReviewCount: 8, isSubscribed: true,
            needsNameRegistration: true)
        check(pending.first == .learning(.savedITReview(fresh)), "両方ある日は今日の復習を優先する")
        check(pending.count == 2 && pending[1].learningActivity == nil,
              "復習と苦手克服を並べず、次に日替わりの提案を出す")
        let scheduled = HomeOtomoSuggestion.candidates(offersInitialPractice: false,
            learningActivities: [.quickQuiz(quick)], scheduledReviewCount: 8, isSubscribed: true, loginStreak: 7)
        check(scheduled == [.learning(.scheduledReview(count: 8)), .loginMilestone(7)],
              "復習がなければ苦手克服を出し、もう1枠で節目を祝う")
        let finished = HomeOtomoSuggestion.candidates(offersInitialPractice: false,
            learningActivities: [.quickQuiz(DailyQuickQuizProgress(questionCount: 3, answeredCount: 3))],
            scheduledReviewCount: 0, isSubscribed: false)
        check(finished.first == .allDone, "完了した学習を再表示せず、おつかれさまを先に伝える")

        for (name, _) in voices {
            let spoken = context(name: name)
            let chatter = HomeOtomoLines.candidates(for: .allDone, isSubscribed: false, context: spoken)
            for keyword in ["苦手", "ブックマーク", "用語"] {
                check(chatter.contains { $0.contains(keyword) }, "雑談にも学習の話題がある: \(name) \(keyword)")
            }
            for topic in HomeOtomoStudyTopic.allCases {
                let lines = HomeOtomoLines.candidates(for: .studyTip(topic), isSubscribed: false, context: spoken)
                if topic.requiresPremium {
                    check(lines.allSatisfy { !$0.contains("プレミアム") }, "プラン説明ではなく学習へ誘う: \(name)")
                    let subscribed = HomeOtomoLines.candidates(for: .studyTip(topic), isSubscribed: true, context: spoken)
                    check(subscribed.allSatisfy { !$0.contains("プレミアム") }, "加入後は加入案内の文言を残さない")
                }
                if topic == .unlimitedBookmarks {
                    check(topic.actionTitle == "保存枠を広げる", "保存の無料枠を残して拡大に誘う")
                }
                if topic == .fullGlossary {
                    check(topic.actionTitle == "すべての用語を読む", "用語の解説へ誘う")
                }
            }
        }


        // 表示時だけでなく、タップ時の再判定にも使う実際の条件を検証する。
        for subscribed in [false, true] {
            for resolved in [false, true] {
                for initial in [false, true] {
                    for remaining in [0, 1, 5] {
                        for due in [0, 1, 20] {
                            let offer = HomeOtomoStudyTopic.shouldOfferMoreReview(isSubscribed: subscribed,
                                hasResolvedSubscription: resolved, isInitialPractice: initial,
                                freeRemaining: remaining, remainingReviewCount: due)
                            check(offer == (!subscribed && resolved && !initial && remaining == 0 && due > 0),
                                  "無料分完了・残問あり・未加入確認済みのときだけ追加復習へ誘う")
                        }
                    }
                }
            }
        }
        check(HomeOtomoStudyTopic.moreReview.actionTitle == "復習問題を解く", "プラン説明ではなく演習のボタンにする")
        check(HomeOtomoStudyTopic.fullGlossary.actionTitle == "すべての用語を読む", "用語も学習の行動を案内する")
        check(!HomeOtomoStudyTopic.bookmarks.requiresPremium && !HomeOtomoStudyTopic.glossary.requiresPremium, "無料の機能入口は保持する")

        let afterFree = HomeOtomoSuggestion.candidates(offersInitialPractice: false, learningActivities: [],
            scheduledReviewCount: 8, isSubscribed: false, offersMoreReview: true)
        check(afterFree.count == 2 && afterFree.first == .studyTip(.moreReview),
              "無料復習の完了後も、追加復習と別の提案を1件ずつ出す")
        let subscribed = HomeOtomoSuggestion.candidates(offersInitialPractice: false, learningActivities: [],
            scheduledReviewCount: 8, isSubscribed: true, offersMoreReview: true)
        check(!subscribed.contains(.studyTip(.moreReview)), "加入済みなら通常の復習候補に戻る")
        let unresolved = HomeOtomoSuggestion.candidates(offersInitialPractice: false, learningActivities: [],
            scheduledReviewCount: 8, isSubscribed: false, allowsPremiumTips: false, offersMoreReview: true)
        check(!unresolved.contains(.studyTip(.moreReview)), "加入確認中は追加復習の誘いを出さない")

        print("HomeOtomoLinesTests: \(checks) checks passed")
    }
}
