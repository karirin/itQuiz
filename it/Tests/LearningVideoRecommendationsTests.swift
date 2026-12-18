import Foundation

@main
enum LearningVideoRecommendationsTests {
    static func main() throws {
        for file in CommandLine.arguments.dropFirst() {
            let input = try Data(contentsOf: URL(fileURLWithPath: file))
            let catalog = try JSONDecoder().decode(LearningVideoCatalog.self, from: input).validated()
            let a = catalog.topics[0]
            let b = catalog.topics.first { $0.category != a.category }!
            let now = Date()
            var records = ["removed.mp4": LearningVideoProgress(completed: true, updatedAt: now)]
            func picks() -> LearningVideoRecommendations? {
                LearningVideoRecommendations.make(in: catalog, records: records)
            }
            precondition(picks() == nil)
            records[a.main.file] = LearningVideoProgress(seconds: 0)
            precondition(picks() == nil)
            records[a.main.file] = LearningVideoProgress(seconds: 8)
            let initial = picks()!
            precondition(initial.source.id == a.id && !initial.topics.isEmpty)
            let expected = ["dns": "dhcp_nat", "fe_complement": "fe_bitmask", "coef": "cashflow", "boki_basics": "boki_groups"]
            if let first = expected[a.id] { precondition(initial.topics[0].id == first) }
            records[b.shorts[0].file] = LearningVideoProgress(completed: true, updatedAt: now)
            precondition(picks()?.source.id == b.id)
            records[a.shorts[0].file] = LearningVideoProgress(seconds: 6, updatedAt: now.addingTimeInterval(10))
            precondition(picks()?.source.id == a.id)
            records[initial.topics[0].main.file] = LearningVideoProgress(completed: true)
            if let after = picks() {
                precondition(!after.topics.contains { $0.id == initial.topics[0].id || $0.id == a.id || $0.id == b.id })
            }
            for topic in catalog.topics {
                records = [topic.main.file: LearningVideoProgress(completed: true)]
                if let result = picks() {
                    let ids = result.topics.map(\.id)
                    precondition((1...6).contains(ids.count) && Set(ids).count == ids.count)
                    precondition(!ids.contains(topic.id) && ids == picks()!.topics.map(\.id))
                } else {
                    precondition(catalog.topics.filter { $0.category == topic.category }.count == 1)
                }
            }
            records = Dictionary(uniqueKeysWithValues: catalog.topics.map { ($0.main.file, LearningVideoProgress(completed: true)) })
            precondition(picks() == nil)
            print("PASS", catalog.exam, catalog.topics.count, "topics, related order, shorts, history, no repeats and exhaustion")
        }
    }
}
