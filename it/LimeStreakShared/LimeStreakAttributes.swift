import ActivityKit
import Foundation

@available(iOS 16.1, *)
struct LimeStreakAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var streakCount: Int
        var deadlineEpoch: TimeInterval
        var phase: LimeStreakPhase
        var costume: LimeCostume

        var presentation: LimeStreakPresentation {
            .init(count: min(max(streakCount, 0), 500), phase: phase,
                  deadline: Date(timeIntervalSince1970: deadlineEpoch), costume: costume)
        }

        init(_ presentation: LimeStreakPresentation) {
            streakCount = presentation.count
            deadlineEpoch = presentation.deadline.timeIntervalSince1970
            phase = presentation.phase
            costume = presentation.costume
        }
    }

    var accountKey: String
}
