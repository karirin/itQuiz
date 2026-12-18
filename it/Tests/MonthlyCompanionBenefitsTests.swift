import Foundation

@main
enum MonthlyCompanionBenefitsTests {
    static func main() throws {
        typealias Benefits = MonthlyCompanionBenefits
        let iso = ISO8601DateFormatter()
        let december = iso.date(from: "2026-12-31T14:59:59Z")!
        let january = iso.date(from: "2026-12-31T15:00:00Z")!
        precondition(Benefits.period(at: december) == 202612)
        precondition(Benefits.period(at: january) == 202701)
        precondition(Benefits.key("a") != Benefits.key("b"))
        precondition(Benefits.load(Data([0xFF])) == Benefits())

        var state = Benefits()
        for item in Benefits.Item.allCases {
            precondition(state.preview(item, period: 202612, tryingOn: true) == [item: 202612])
            precondition(!state.toggle(item, period: 202612, isMember: true))
        }
        precondition(!state.claim(202612, at: december, isMember: false))
        precondition(!state.claim(202612, at: january, isMember: true))
        precondition(state == Benefits())
        precondition(state.claim(202612, at: december, isMember: true))
        precondition(!state.claim(202612, at: december, isMember: true))
        precondition(state.equipped.isEmpty)
        for item in Benefits.Item.allCases {
            precondition(!state.toggle(item, period: 202612, isMember: false))
            precondition(state.toggle(item, period: 202612, isMember: true))
        }

        let encoded = try JSONEncoder().encode(state)
        var restored = Benefits.load(encoded)
        precondition(restored == state && restored.equipped.count == 3)
        precondition(!restored.toggle(.frame, period: 202612, isMember: false))
        precondition(restored.claim(202701, at: january, isMember: true))
        precondition(restored.toggle(.frame, period: 202701, isMember: true))
        precondition(restored.equipped == [.frame: 202701, .companion: 202612, .outfit: 202612])
        precondition(restored.preview(.companion, period: 202612, tryingOn: false) == [.frame: 202701, .outfit: 202612])
        precondition(restored.toggle(.companion, period: 202612, isMember: true))
        precondition(restored.equipped == [.frame: 202701, .outfit: 202612])
        precondition(restored.claimed == [202612, 202701])
        print("Monthly companion benefits passed")
    }
}
