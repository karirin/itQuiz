import Foundation

@main
struct DefeatChecks {
    static func main() {
        for name in ["", "computerSystemMonster1", "ReviewWhiteBeardMonster", "魔王"] {
            let variants = (0..<4).map { QuizMonsterDefeatStyle.resolve(imageName: name, attackStyle: $0) }
            precondition(Set(variants.map(\.rawValue)).count == 4)
            precondition(QuizMonsterDefeatStyle.resolve(imageName: name, attackStyle: Int.max).rawValue >= 0)
            for style in QuizMonsterDefeatStyle.allCases {
                for reduceMotion in [false, true] {
                    for index in 0...100 {
                        let p = Double(index) / 100
                        let pose = QuizMonsterDefeatChoreography.pose(style: style, progress: p, reduceMotion: reduceMotion)
                        precondition(pose.scaleX.isFinite && pose.scaleY.isFinite && pose.opacity.isFinite)
                        precondition(pose.opacity >= 0 && pose.opacity <= 1)
                        if index == 0 { precondition(pose.opacity == 1 && pose.rotation == 0) }
                        if index == 100 { precondition(pose.opacity == 0) }
                        if reduceMotion {
                            precondition(pose.scaleX == 1 && pose.scaleY == 1 && pose.rotation == 0 && pose.rise == 0)
                        }
                    }
                }
            }
        }
        precondition(0.15 + 0.5 + QuizMonsterDefeatChoreography.duration < 1.2)
        precondition(0.5 + QuizMonsterDefeatChoreography.duration < 1.0)
        for style in [QuizMonsterDefeatStyle.crystal, .burst] {
            for index in 0..<12 {
                let start = QuizMonsterDefeatChoreography.fragment(index: index, style: style, progress: 0)
                precondition(start.x == 0 && start.y == 0 && start.rotation == 0)
                precondition(start.scale == 1 && start.opacity == 1)
                for step in -10...110 {
                    let pose = QuizMonsterDefeatChoreography.fragment(index: index, style: style,
                                                                     progress: Double(step) / 100)
                    precondition(pose.x.isFinite && pose.y.isFinite && pose.rotation.isFinite)
                    precondition(abs(pose.x) < 0.8 && abs(pose.y) < 0.8 && abs(pose.rotation) <= 65)
                    precondition(pose.scale >= 0.7 && pose.scale <= 1)
                    precondition(pose.opacity >= 0 && pose.opacity <= 1)
                    if step >= 100 { precondition(pose.opacity == 0) }
                }
            }
        }
        let crystal = QuizMonsterDefeatChoreography.fragment(index: 0, style: .crystal, progress: 0.5)
        let burst = QuizMonsterDefeatChoreography.fragment(index: 0, style: .burst, progress: 0.5)
        precondition(abs(burst.x) > abs(crystal.x), "Burst must have a wider silhouette than crystal")
        var playback = QuizMonsterDefeatPlayback()
        precondition(!playback.begin(imageName: "a", isDefeated: false, isEnabled: true))
        precondition(playback.begin(imageName: "a", isDefeated: true, isEnabled: true))
        precondition(!playback.begin(imageName: "a", isDefeated: true, isEnabled: true))
        precondition(!playback.begin(imageName: "a", isDefeated: true, isEnabled: false))
        precondition(!playback.begin(imageName: "a", isDefeated: true, isEnabled: true))
        precondition(!playback.begin(imageName: "a", isDefeated: false, isEnabled: true))
        precondition(playback.begin(imageName: "a", isDefeated: true, isEnabled: true))
        precondition(!playback.begin(imageName: "b", isDefeated: true, isEnabled: false))
        precondition(!playback.begin(imageName: "b", isDefeated: true, isEnabled: true))
        precondition(playback.begin(imageName: "c", isDefeated: true, isEnabled: true))
        print("PASS: four variants, bounded poses and 12 sprite fragments, distinct burst spread, reduced motion, complete fade, controller deadlines, replacement/reset, pause/resume")
    }
}
