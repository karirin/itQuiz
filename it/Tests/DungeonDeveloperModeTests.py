"""Exercise production dungeon movement in Debug and Release with simulated transaction retries."""
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "Story/StoryView.swift").read_text()
mutations = (ROOT / "Quiz/ProgressionReward.swift").read_text()


def declaration(marker, source=source):
    start = source.index(marker)
    opening = source.index("{", start)
    end, depth = opening + 1, 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[start:end]


support = r'''
import Foundation
struct DispatchQueue {
    static let main = DispatchQueue()
    func async(execute: () -> Void) { execute() }
}
final class AuthManager {
    static let shared = AuthManager()
    var currentUserId: String? = "player"
    var steps = 0
    func recordDungeonStep(position: Int, advanced: Bool = false) {
        precondition(advanced, "only a committed move counts toward travel missions")
        steps += 1
    }
}
final class GuildManager {
    static let shared = GuildManager()
    func recordDungeonStep() {}
}
final class MutableData {
    var value: Any?
    init(_ value: Any?) { self.value = value }
}
struct TransactionResult {
    let data: MutableData?
    static func abort() -> Self { Self(data: nil) }
    static func success(withValue data: MutableData) -> Self { Self(data: data) }
}
struct DataSnapshot { let value: Any? }
final class DatabaseReference {
    var attempts = 0
    var writes = 0
    var saved: [String: Any] = [:]
    var fails = false
    var onCommit: (([String: Any]) -> Void)?
    var deferred: (() -> Void)?
    var delay = false
    func child(_ key: String) -> DatabaseReference { self }
    func runTransactionBlock(_ change: @escaping (MutableData) -> TransactionResult,
                             andCompletionBlock done: @escaping (Error?, Bool, DataSnapshot?) -> Void,
                             withLocalEvents: Bool) {
        attempts += 1
        precondition(!withLocalEvents)
        // Model a cold cache followed by the retry with server data.
        guard change(MutableData(nil)).data != nil else { done(nil, false, nil); return }
        let commit = {
            guard !self.fails,
                  let data = change(MutableData(self.saved)).data?.value as? [String: Any] else {
                done(nil, false, nil)
                return
            }
            self.writes += 1
            self.saved = data
            self.onCommit?(data)
            done(nil, true, DataSnapshot(value: data))
        }
        if delay { deferred = commit } else { commit() }
    }
    func setValue(_ value: Int, completion: (Error?, DatabaseReference) -> Void) {
        writes += 1
        completion(fails ? NSError(domain: "test", code: 1) : nil, self)
    }
}
'''
swift_class = r'''
final class PositionViewModel {
    struct Constants { static let finalFloor = __FINAL_FLOOR__ }
    let authManager = AuthManager.shared
    let dbRef = DatabaseReference()
    let progressUserID = "player"
    var userPosition: Int
    var stamina: Int
    var showStaminaAlert = false
    var showMovementError = false
    var isPositionFetched = true
    var isMoving = false
    var isSettlementPending = false
    var activeMoveID: UUID?
    init(position: Int = 1, stamina: Int = 100) {
        userPosition = position
        self.stamina = stamina
        dbRef.saved = ["position": position, "stamina": stamina]
        dbRef.onCommit = { [weak self] data in
            self?.userPosition = data["position"] as! Int
            self?.stamina = data["stamina"] as! Int
        }
    }
'''

expansion = (ROOT / "Quiz/DungeonExpansion.swift").read_text()
final_floor = int(re.search(r"static let finalFloor = (\d+)", expansion)[1])
swift_class = swift_class.replace("__FINAL_FLOOR__", str(final_floor))

integer = declaration("static func integer(", mutations)
support += "enum ProgressionRewardMutation {\n" + integer + "\n}\n"
support += declaration("enum DungeonSettlementMutation", mutations) + "\n"
support += swift_class
methods = "\n".join(declaration(marker) for marker in [
    "var dungeonStaminaCost:", "var canEnterDungeon:",
    "private func updateDungeon(", "func incrementPosition(",
])
debug_method = declaration("func setPositionForDebug(")
checks = r'''
}
func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    precondition(condition(), message)
}
#if DEBUG
let expectedCost = 0
#else
let expectedCost = 10
#endif
for startingStamina in [0, 9, 10, 100] {
    let model = PositionViewModel(stamina: startingStamina)
    check(model.dungeonStaminaCost == expectedCost, "Build configuration must control stamina cost")
    model.incrementPosition(from: 1)
    let canEnter = startingStamina >= expectedCost
    check(model.userPosition == (canEnter ? 2 : 1), "Movement eligibility")
    check(model.stamina == (canEnter ? startingStamina - expectedCost : startingStamina), "Movement cost")
    check(model.showStaminaAlert == !canEnter, "Insufficient stamina alert")
    check(model.dbRef.writes == (canEnter ? 1 : 0), "Blocked movement must not persist")

    let saved = ["position": 1, "stamina": startingStamina]
    let rival = DungeonSettlementMutation.apply(id: "rival", expectedPosition: 1, victory: true,
        staminaCost: 0, finalFloor: 300, to: saved)
    check(rival?["position"] as? Int == 2 && rival?["stamina"] as? Int == startingStamina,
          "Rival battle victory remains free")
    let defeat = DungeonSettlementMutation.apply(id: "defeat", expectedPosition: 1, victory: false,
        staminaCost: expectedCost, finalFloor: 300, to: saved)
    if canEnter {
        check(defeat?["stamina"] as? Int == startingStamina - expectedCost, "Defeat cost")
    } else {
        check(defeat == nil, "Insufficient stamina does not write a defeat charge")
    }
}
for position in [1, 150, 200, 250, 299] {
    let model = PositionViewModel(position: position, stamina: 47)
    model.dbRef.fails = true
    model.incrementPosition(from: position)
    check(model.userPosition == position && model.stamina == 47, "Failed movement preserves actual state")
}
for position in [149, 150, 199, 200, 249, 250, 299] {
    let model = PositionViewModel(position: position)
    model.incrementPosition(from: position)
    check(model.userPosition == position + 1, "Chapter boundaries remain traversable")
}
let finalFloorModel = PositionViewModel(position: 300)
finalFloorModel.incrementPosition(from: 300)
check(finalFloorModel.dbRef.attempts == 0, "Final floor cannot grant repeat progress")

let loading = PositionViewModel()
loading.isPositionFetched = false
loading.incrementPosition(from: 1)
check(loading.dbRef.attempts == 0, "An unconfirmed initial floor cannot be saved")

let stale = PositionViewModel()
stale.dbRef.saved = ["position": 85, "stamina": 26]
stale.incrementPosition(from: 1)
check(stale.dbRef.writes == 0 && stale.dbRef.saved["position"] as? Int == 85
      && stale.dbRef.saved["stamina"] as? Int == 26, "A cold-cache retry cannot rewind existing progress")

let delayed = PositionViewModel(position: 24)
delayed.dbRef.delay = true
delayed.incrementPosition(from: 24)
delayed.incrementPosition(from: 24)
check(delayed.isMoving && delayed.dbRef.attempts == 1 && delayed.userPosition == 24,
      "A queued movement disables repeat taps and waits for confirmation")
delayed.dbRef.saved["position"] = 25
delayed.dbRef.saved["stamina"] = 60
delayed.dbRef.deferred?()
check(!delayed.isMoving && delayed.dbRef.writes == 0 && delayed.dbRef.saved["stamina"] as? Int == 60,
      "A move retried after another device advances cannot spend stamina")
delayed.incrementPosition(from: 23)
check(delayed.dbRef.attempts == 1, "An old on-screen action cannot move the current floor")

let remoteStamina = PositionViewModel(position: 8)
remoteStamina.dbRef.saved["stamina"] = 42
remoteStamina.incrementPosition(from: 8)
check(remoteStamina.stamina == 42 - expectedCost, "Deduct movement cost from saved stamina")

let existing = DungeonSettlementMutation.initialize(["position": 85, "stamina": 26, "other": true], maxStamina: 100)
check(existing?["position"] as? Int == 85 && existing?["stamina"] as? Int == 26
      && existing?["other"] as? Bool == true, "Initialization preserves existing fields")
let legacy = DungeonSettlementMutation.initialize(["position": 45], maxStamina: 100)
check(legacy?["position"] as? Int == 45 && legacy?["stamina"] as? Int == 100, "Legacy progress fills only missing fields")
let new = DungeonSettlementMutation.initialize(nil, maxStamina: 100)
check(new?["position"] as? Int == 1 && new?["stamina"] as? Int == 100, "A new dungeon receives the initial values")
var recovery: [String: Any] = ["position": 45, "stamina": 26, "lastActiveTime": 1_000.0]
check(DungeonSettlementMutation.recoverElapsedStamina(at: 1_125, interval: 60, maximum: 100, in: &recovery),
      "Elapsed recovery uses saved stamina")
check(DungeonSettlementMutation.recoverElapsedStamina(at: 1_125, interval: 60, maximum: 100, in: &recovery)
      && recovery["stamina"] as? Int == 28, "Repeated recovery at the same time does not pay twice")
#if DEBUG
let model = PositionViewModel(stamina: 0)
let startingSteps = AuthManager.shared.steps
for position in [300, 299, 251, 250, 201, 200, 151, 150, 52, 101, 1] {
    var success = false
    model.setPositionForDebug(position) { if case .success = $0 { success = true } }
    check(success && model.userPosition == position, "Developer travel can jump forward and backward")
    check(model.stamina == 0, "Developer travel must preserve stamina")
}
check(AuthManager.shared.steps == startingSteps, "Teleporting must not grant dungeon step credit")
for invalidPosition in [0, 301] {
    let writes = model.dbRef.writes
    var failed = false
    model.setPositionForDebug(invalidPosition) { if case .failure = $0 { failed = true } }
    check(failed && model.userPosition == 1 && model.dbRef.writes == writes, "Invalid destinations cannot be saved")
}
model.dbRef.fails = true
model.setPositionForDebug(150) { _ in }
check(model.userPosition == 1, "Failed teleport must preserve the current position")
AuthManager.shared.currentUserId = nil
let writes = model.dbRef.writes
model.setPositionForDebug(52) { _ in }
check(model.dbRef.writes == writes, "Teleport requires a signed-in user")
#endif
print("Dungeon developer mode checks passed")
'''

with tempfile.TemporaryDirectory() as directory:
    path = Path(directory)
    swift = path / "Tests.swift"
    swift.write_text(support + methods + "\n#if DEBUG\n" + debug_method + "\n#endif\n" + checks)
    for configuration in ["Debug", "Release"]:
        binary = path / configuration
        flags = ["-D", "DEBUG"] if configuration == "Debug" else []
        subprocess.run(["xcrun", "swiftc", "-swift-version", "5", *flags, str(swift), "-o", str(binary)], check=True)
        subprocess.run([str(binary)], check=True)
        print(f"{configuration}: passed")
