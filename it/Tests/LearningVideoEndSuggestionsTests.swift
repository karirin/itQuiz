import Foundation

@main
enum LearningVideoEndSuggestionsTests {
    static func main() throws {
        let catalog = try JSONDecoder().decode(LearningVideoCatalog.self,
            from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))).validated()
        let current = catalog.topics[0].items(shorts: false)[0]
        let choices = LearningVideoEndSuggestions.choices(after: current, in: catalog, records: [:])
        precondition(choices.map(\.item.topicID) == ["dhcp_nat", "subnet"])
        precondition(choices.map(\.heading) == ["次の動画", "おすすめ"])
        precondition(choices.allSatisfy { $0.item.id != current.id && !$0.item.isShort && !$0.completed })

        let watched = [choices[0].id: LearningVideoProgress(completed: true)]
        let fresh = LearningVideoEndSuggestions.choices(after: current, in: catalog, records: watched)
        precondition(fresh.count == 2 && fresh.allSatisfy { $0.id != choices[0].id })

        let allWatched = Dictionary(uniqueKeysWithValues: catalog.topics.map {
            ($0.main.file, LearningVideoProgress(completed: true))
        })
        let rewatch = LearningVideoEndSuggestions.choices(after: current, in: catalog, records: allWatched)
        precondition(rewatch.count == 2 && rewatch.allSatisfy(\.completed))

        let single = LearningVideoCatalog(exam: catalog.exam, topics: [catalog.topics[0]])
        precondition(LearningVideoEndSuggestions.choices(after: current, in: single, records: [:]).isEmpty)
        let pair = LearningVideoCatalog(exam: catalog.exam, topics: Array(catalog.topics.prefix(2)))
        let one = LearningVideoEndSuggestions.choices(after: current, in: pair, records: [:])
        precondition(one.count == 1 && one[0].heading == "次の動画")
        let firstShort = catalog.shorts[0]
        let shortChoices = LearningVideoEndSuggestions.choices(after: firstShort, in: catalog, records: [:])
        precondition(shortChoices.map(\.heading) == ["次の動画", "おすすめ"])
        precondition(shortChoices[0].id == catalog.shorts[1].id, "Continue the same topic in order")
        precondition(shortChoices[1].item.topicID == "dhcp_nat")
        let afterTopic = LearningVideoEndSuggestions.choices(after: catalog.shorts[2], in: catalog, records: [:])
        precondition(afterTopic[0].id == catalog.shorts[3].id, "Continue to the next topic after part three")
        precondition(afterTopic[1].item.topicID != afterTopic[0].item.topicID)
        let shortWatched = [shortChoices[1].id: LearningVideoProgress(completed: true)]
        let freshShort = LearningVideoEndSuggestions.choices(after: firstShort, in: catalog, records: shortWatched)
        precondition(freshShort[1].id != shortChoices[1].id && !freshShort[1].completed)
        let allShortsWatched = Dictionary(uniqueKeysWithValues: catalog.shorts.map {
            ($0.id, LearningVideoProgress(completed: true))
        })
        precondition(LearningVideoEndSuggestions.choices(after: firstShort, in: catalog,
            records: allShortsWatched).allSatisfy(\.completed))
        let singleShortTopic = LearningVideoTopic(id: "only", title: "ショート1本", category: "テクノロジ系",
            main: catalog.topics[0].main, shorts: [firstShort.clip])
        let singleShortCatalog = LearningVideoCatalog(exam: catalog.exam, topics: [singleShortTopic])
        precondition(LearningVideoEndSuggestions.choices(after: singleShortCatalog.shorts[0],
            in: singleShortCatalog, records: [:]).isEmpty)
        let singleTopicShorts = LearningVideoEndSuggestions.choices(after: single.shorts[0], in: single, records: [:])
        precondition(singleTopicShorts.count == 2 && Set(singleTopicShorts.map(\.id)).count == 2)
        let twoShortTopic = LearningVideoTopic(id: "pair", title: "ショート2本", category: "テクノロジ系",
            main: catalog.topics[0].main, shorts: Array(catalog.topics[0].shorts.prefix(2)))
        let twoShortCatalog = LearningVideoCatalog(exam: catalog.exam, topics: [twoShortTopic])
        precondition(LearningVideoEndSuggestions.choices(after: twoShortCatalog.shorts[1],
            in: twoShortCatalog, records: [:]).count == 1)

        let future = LearningVideoTopic(id: "future", title: "追加テーマ", category: "テクノロジ系",
            main: LearningVideoClip(file: "future.mp4", title: nil, seconds: 12), shorts: [])
        let extended = LearningVideoCatalog(exam: catalog.exam, topics: catalog.topics + [future])
        let fallback = LearningVideoEndSuggestions.choices(after: future.items(shorts: false)[0], in: extended, records: [:])
        precondition(fallback.count == 2 && fallback.allSatisfy { $0.item.topicID != "future" })

        // Every main lesson, including the last and newly added fields, produces
        // only distinct, real catalog videos; access flags remain untouched.
        for topic in catalog.topics {
            let item = topic.items(shorts: false)[0]
            let suggestions = LearningVideoEndSuggestions.choices(after: item, in: catalog, records: [:])
            precondition(suggestions.count == 2 && Set(suggestions.map(\.id)).count == 2)
            for suggestion in suggestions {
                precondition(suggestion.item.topicID != item.topicID)
                let original = catalog.topics.first { $0.id == suggestion.item.topicID }!
                precondition(suggestion.item.clip.access == original.main.access)
                precondition(suggestion.item.freePreview == original.main.preview)
            }
        }
        for item in catalog.shorts {
            let suggestions = LearningVideoEndSuggestions.choices(after: item, in: extended, records: [:])
            precondition(suggestions.count == 2 && Set(suggestions.map(\.id)).count == 2)
            for suggestion in suggestions {
                precondition(suggestion.item.isShort && suggestion.id != item.id)
                let original = catalog.shorts.first { $0.id == suggestion.id }!
                precondition(suggestion.item.clip.access == original.clip.access)
                precondition(suggestion.item.freePreview == nil)
            }
        }
        print("PASS: main and short choices, continuation, unwatched priority, completion, unique candidates, singleton, future topics and preserved access")
    }
}
