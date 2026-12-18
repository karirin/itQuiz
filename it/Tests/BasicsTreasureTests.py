"""Check the live Swift reward mapping, claim persistence and retry semantics without an account."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
auth = (root / 'Managers/AuthManager.swift').read_text()
# Compile the real inventory values without the Firebase-backed manager or its UI.
inventory = (auth[auth.index('enum InventoryItemType'):auth.index('    var accentColor:')]
             + auth[auth.index('    var userFieldKey:'):auth.index('extension InventoryReward')])
sources = [
    'import Foundation',
    inventory,
    (root / 'Quiz/OtomoProgress.swift').read_text(),
    (root / 'Quiz/QuizQuestion.swift').read_text(),
    (root / 'Quiz/ProgressionReward.swift').read_text().split('enum DungeonSettlementMutation')[0],
    (root / 'Quiz/BasicsTreasure.swift').read_text(),
    r'''
let uid = "test-user"
let suite = UUID().uuidString
let defaults = UserDefaults(suiteName: suite)!
defer { defaults.removePersistentDomain(forName: suite) }
let robot: [InventoryItemType] = [.mekaGachaTicket, .staminaPotion, .boostTicket, .normalGachaTicket]
var outcomes = Set<Int>()
for i in 0..<80 {
    let chest = BasicsTreasure(group: 5, userID: "user-\(i)")!
    let retry = BasicsTreasure(group: 5, userID: "user-\(i)")!
    precondition(chest.reward == retry.reward && chest.itemInput == retry.itemInput)
    precondition(chest.reward.items.first?.type == robot[chest.itemInput!])
    outcomes.insert(chest.itemInput!)
}
precondition(outcomes.count == 4)
precondition(BasicsTreasure.meadow == [.lime, .lagoon, .bloom, .sky, .lagoon, .bot, .lime, .royal])
precondition(BasicsTreasure(group: 63, userID: uid) == nil && BasicsTreasure(group: 0, userID: "") == nil)
let skins: [BasicsTreasure.Variant] = [.moon, .pearl, .flame, .ice, .forest, .chip]
for (index, skin) in skins.enumerated() { precondition(skin.skinInput == Float(index)) }
var lastSeen = [String: Int]()
for area in 0..<12 {
    let start = area == 0 ? 0 : 8 + (area - 1) * 5
    let end = area == 0 ? 8 : start + 5
    var variants = 0
    for group in start..<end {
        let chest = BasicsTreasure(group: group, userID: uid)!
        if chest.variant != nil {
            variants += 1
            let file = "chest-variants-\(chest.kind.rawValue).riv"
            precondition(FileManager.default.fileExists(atPath: file), file)
        }
        let art = chest.variant?.rawValue ?? chest.kind.rawValue
        if let previous = lastSeen[art] { precondition(group - previous >= (previous < 8 ? 6 : 10), "Repeat: \(art) at \(group)") }
        lastSeen[art] = group
    }
    precondition((2...3).contains(variants))
}
precondition(lastSeen.count == 12)
for group in 8..<63 {
    let chest = BasicsTreasure(group: group, userID: uid)!
    precondition(chest.lessonNumber == (group-8)%5*2+1)
    for done in 0...6 {
        let state = #"{"version":"hardware-1","progress":{"\#(group)":{"v":8,"done":\#(done)}}}"#
        let claimed = BasicsTreasure.claiming(group, progress: state)
        precondition((claimed != nil) == (1...2).contains(done))
        if let claimed { precondition(BasicsTreasure.claiming(group, progress: claimed) == nil) }
    }
}
var user: [String: Any] = ["userMoney": 47, "experience": 89, "level": 1]
for group in BasicsTreasure.meadow.indices {
    let chest = BasicsTreasure(group: group, userID: uid)!
    let state = #"{"version":"hardware-1","chapter":1,"progress":{"\#(group)":{"v":7,"done":1,"claimed":false,"resume":{"1":{"pos":2}}}}}"#
    let claimed = BasicsTreasure.claiming(group, progress: state)!
    precondition(BasicsTreasure.claiming(group, progress: claimed) == nil)
    precondition(BasicsTreasure.claiming(group, progress: state.replacingOccurrences(of: "\"done\":1", with: "\"done\":0")) == nil)
    precondition(BasicsTreasure.claiming(group, progress: "{}") == nil)
    precondition(claimed.contains("\"pos\":2"))
    let reward = chest.reward
    switch chest.kind {
    case .bloom: precondition(chest.itemInput == 1 && reward.items.first?.type == .boostTicket)
    case .lime: precondition(reward.items.first?.type == .staminaPotion)
    case .sky: precondition(reward.items.first?.type == .normalGachaTicket)
    case .royal: precondition(reward.coins == 500)
    case .lagoon: precondition(reward.coins == 100)
    case .bot: precondition(reward.items.first?.type == robot[chest.itemInput!])
    }
    precondition(ProgressionRewardOutbox.enqueue(reward, defaults: defaults))
    precondition(ProgressionRewardOutbox.enqueue(reward, defaults: defaults))
    precondition(ProgressionRewardOutbox.pending(userID: uid, defaults: defaults).count == group + 1)
    precondition(ProgressionRewardOutbox.pending(userID: "other", defaults: defaults).isEmpty)
    user = ProgressionRewardMutation.apply(reward, to: user)!
    let twice = ProgressionRewardMutation.apply(reward, to: user)!
    precondition(NSDictionary(dictionary: user).isEqual(to: twice))
}
precondition(user["userMoney"] as? Int == 747 && user["experience"] as? Int == 89)
precondition((user["progressionRewardReceipts"] as? [String: Any])?.count == 8)
precondition(robot.reduce(0) { $0 + (user[$1.userFieldKey] as? Int ?? 0) } == 5)
print("PASS 8 treasure receipts / 700 coins / 5 items / 4 stable robot outcomes")
'''
]
with tempfile.TemporaryDirectory() as directory:
    main = Path(directory) / 'main.swift'
    main.write_text('\n'.join(sources))
    subprocess.run(['swift', '-DDEBUG', str(main)], cwd=root / 'Quiz/ITBasics.bundle', check=True)
