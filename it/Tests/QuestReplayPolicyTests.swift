import Foundation

@main
struct QuestReplayPolicyTests {
    static func main() {
        var state = QuestReplayPolicy()
        state.foreground = true
        state.screen = .practice
        precondition(state.destination == nil)
        state.account = "learner"
        precondition(state.destination == nil)
        state.consentAccount = state.account
        precondition(state.destination == "問題演習")
        state.foreground = false
        precondition(state.destination == nil)
        state.foreground = true
        let first = NSObject(), second = NSObject()
        state.presentingAds.insert(ObjectIdentifier(first))
        state.presentingAds.insert(ObjectIdentifier(second))
        state.presentingAds.remove(ObjectIdentifier(first))
        precondition(state.destination == nil)
        state.presentingAds.remove(ObjectIdentifier(second))
        precondition(state.destination == "問題演習")
        let input = UUID()
        state.privateInputs.insert(input)
        precondition(state.destination == nil)
        state.privateInputs.remove(input)
        precondition(state.destination == "問題演習")
        state.account = "other"
        precondition(state.destination == nil)
        state.account = nil
        precondition(state.destination == nil)
        state.account = "learner"
        state.consentAccount = nil
        precondition(state.destination == nil)
        state.consentAccount = state.account
        let allowed: Set<QuestScreen> = [
            .learning, .practice, .review, .results, .weakness, .topics, .topicPractice,
            .bookmarks, .videoTopic, .videoPractice, .dungeon, .dungeonBattle, .dungeonResult
        ]
        for screen in QuestScreen.allCases {
            state.screen = screen
            precondition((state.destination != nil) == allowed.contains(screen), screen.rawValue)
        }
        precondition(Set(allowed.compactMap(\.replayName)).count == allowed.count)
        state.screen = nil
        precondition(state.destination == nil)
        print("PASS: consent, foreground, account switch, revocation, private input, overlapping ads and \(QuestScreen.allCases.count) screens")
    }
}
