"""Exercise production dungeon preloading with deterministic Firebase stand-ins."""
from pathlib import Path
import os
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
auth = Path(os.environ.get("ITQUIZ_AUTH_SOURCE", ROOT / "Managers/AuthManager.swift")).read_text()
story = (ROOT / "Story/StoryView.swift").read_text()


def block(source, marker):
    opening = source.index("{", source.index(marker))
    depth, end = 1, opening + 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[opening + 1:end - 1]


# Returning to the map must preload even after the one-time map setup has run.
appearance = block(story, ".onAppear {\n                    isDungeonVisible = true")
assert appearance.index("startDungeonBattlePlayerPreload()") < appearance.index("guard !hasAppeared")
assert "onDismiss: resumeBattlePlayerPreload" in story
assert "resumeBattlePlayerPreload()" in block(story, "private func finishMonsterBattlePresentation()")
assert "stopDungeonBattlePlayerPreload()" in block(story, ".onChange(of: isPresented)")
assert "stopDungeonBattlePlayerPreload()" in block(story, ".onChange(of: scenePhase)")
assert "if !viewModel.showMonsterQuizList && !viewModel.showUserStoryQuiz" in story
for file in ("StoryQuizView.swift", "StoryUserQuizView.swift"):
    battle = (ROOT / "Quiz" / file).read_text()
    assert "authManager.fetchDungeonBattlePlayer" in block(battle, "private func prepareBattlePlayer()")

source = r'''
import Foundation
@propertyWrapper struct Published<T> {
    var wrappedValue: T
    init(wrappedValue: T) { self.wrappedValue = wrappedValue }
}
enum FirebaseAuth { struct User { let uid: String } }
typealias DatabaseHandle = UInt
enum Event { case value }
struct Snapshot { let value: Any? }
struct DispatchQueue {
    static let main = DispatchQueue()
    static var delayed: [() -> Void] = []
    func async(execute: () -> Void) { execute() }
    func asyncAfter(deadline: DispatchTime, execute: @escaping () -> Void) { Self.delayed.append(execute) }
    static func fireTimeouts() { let work = delayed; delayed = []; work.forEach { $0() } }
}
final class DatabaseReference {
    let path: String
    var callbacks: [DatabaseHandle: (Snapshot) -> Void] = [:]
    var cancelled: ((Error) -> Void)?
    var singleRead: ((Snapshot) -> Void)?
    var singleReadCancelled: ((Error) -> Void)?
    var reads = 0
    init(_ path: String) { self.path = path }
    func child(_ name: String) -> DatabaseReference { Database.ref(path + "/" + name) }
    func observe(_ event: Event, with callback: @escaping (Snapshot) -> Void,
                 withCancel cancel: @escaping (Error) -> Void) -> DatabaseHandle {
        reads += 1; let id = DatabaseHandle(reads); callbacks[id] = callback; cancelled = cancel; return id
    }
    func removeObserver(withHandle handle: DatabaseHandle) { callbacks.removeValue(forKey: handle) }
    func send(_ value: Any?) { Array(callbacks.values).forEach { $0(Snapshot(value: value)) } }
    func observeSingleEvent(of event: Event, with callback: @escaping (Snapshot) -> Void,
                            withCancel cancel: @escaping (Error) -> Void) {
        reads += 1; singleRead = callback; singleReadCancelled = cancel
    }
}
final class Database {
    static var refs: [String: DatabaseReference] = [:]
    static func database() -> Database { Database() }
    func reference() -> DatabaseReference { Self.ref("") }
    static func ref(_ path: String) -> DatabaseReference {
        if let ref = refs[path] { return ref }
        let ref = DatabaseReference(path); refs[path] = ref; return ref
    }
}
'''
source += "private struct DungeonBattlePlayerInfo {" + block(auth, "private struct DungeonBattlePlayerInfo") + "}\n"
source += "final class Probe {\n @Published var user: FirebaseAuth.User? {" + block(auth, "@Published var user:") + "}\n"
source += auth[auth.index("    private typealias BattlePlayerCompletion"):auth.index("    init() {", auth.index("    private typealias BattlePlayerCompletion"))]
source += r'''
    var levelUpEvent: Int?
    var recentQuizRewardChanges: [Int] = []
    var avatarSelectionRevision = 0
    var avatars: [Int] = []
    var currentUserId: String? { user?.uid }
    var fallbackReads = 0
    var fallbackCompletions: [(String?, [[String: Any]]?, Int?, Int?, Int?, Int?) -> Void] = []
    func fetchUserInfo(completion: @escaping (String?, [[String: Any]]?, Int?, Int?, Int?, Int?) -> Void) {
        fallbackReads += 1; fallbackCompletions.append(completion)
    }
'''
for name in ("startDungeonBattlePlayerPreload", "stopDungeonBattlePlayerPreload"):
    source += f"func {name}() {{" + block(auth, "func " + name + "()") + "}\n"
source += "func fetchDungeonBattlePlayer(completion: @escaping (String?, [[String: Any]]?, Int?, Int?, Int?, Int?) -> Void) {"
source += block(auth, "func fetchDungeonBattlePlayer(") + "}\n}\n"
source += "final class ProfileReadProbe { var currentUserId: String? = \"Legacy\"\n"
source += "func fetchUserInfo(completion: @escaping (String?, [[String: Any]]?, Int?, Int?, Int?, Int?) -> Void) {"
source += block(auth, "func fetchUserInfo(") + "}\n}\n"
source += r'''
var checks = 0
func check(_ value: Bool, _ description: String) { checks += 1; precondition(value, description) }
func data(hp: Int = 120, attack: Int = 24, equipment: Int = 20) -> [String: Any] {
    ["userName": "Player", "userMoney": 100, "userHp": hp, "userAttack": attack, "tutorialNum": 0,
     "avatars": ["active": ["name": "Slime", "usedFlag": 1, "attack": equipment, "health": 30],
                 "inactive": ["usedFlag": 0, "attack": 900]]]
}
let p = Probe(); p.user = FirebaseAuth.User(uid: "A")
let ref = Database.ref("/users/A")
p.startDungeonBattlePlayerPreload(); p.startDungeonBattlePlayerPreload()
check(ref.reads == 1, "map reappearance shares the observer")
var responses = 0
p.fetchDungeonBattlePlayer { _, avatars, _, hp, attack, _ in
    responses += 1
    check(hp == 120 && attack == 24 && avatars?.count == 1, "pending battle gets valid equipped stats")
}
check(responses == 0 && p.fallbackReads == 0, "early battle shares the in-flight preload")
ref.send(data())
check(responses == 1, "preload completes a waiting battle once")
p.fetchDungeonBattlePlayer { _, _, _, hp, _, _ in responses += 1; check(hp == 120, "ready battle completes synchronously") }
check(responses == 2 && p.fallbackReads == 0 && ref.reads == 1, "prepared battle needs no extra read")
ref.send(data(hp: 200, attack: 50, equipment: 80))
p.fetchDungeonBattlePlayer { _, avatars, _, hp, attack, _ in
    check(hp == 200 && attack == 50 && avatars?.first?["attack"] as? Int == 80, "equipment and stats refresh on the map")
}
check(responses == 2, "profile updates never reinitialize an existing battle")
DispatchQueue.fireTimeouts()
check(ref.callbacks.count == 1, "timeout cannot discard a successful preload")
let oldCallback = ref.callbacks.values.first!
p.stopDungeonBattlePlayerPreload()
oldCallback(Snapshot(value: data(hp: 999)))
check(ref.callbacks.isEmpty, "leaving dungeon removes the observer")
p.fetchDungeonBattlePlayer { _, _, _, hp, _, _ in check(hp == 140, "fallback after map exit uses a fresh read") }
check(p.fallbackReads == 1, "stopped preload cannot serve stale cached stats")
p.fallbackCompletions.removeFirst()("Player", [], 100, 140, 30, 0)

// Account changes cancel pending work and reject callbacks from the old account.
p.startDungeonBattlePlayerPreload()
var failed = 0
p.fetchDungeonBattlePlayer { _, _, _, hp, _, _ in if hp == nil { failed += 1 } }
let oldAccountCallback = ref.callbacks.values.first!
p.user = FirebaseAuth.User(uid: "B")
check(failed == 1 && ref.callbacks.isEmpty, "account switch clears and fails the old preload")
p.startDungeonBattlePlayerPreload()
oldAccountCallback(Snapshot(value: data(hp: 999)))
let b = Database.ref("/users/B")
b.send(data(hp: 77))
p.fetchDungeonBattlePlayer { _, _, _, hp, _, _ in check(hp == 77, "old account response cannot overwrite new stats") }
p.user = nil
check(b.callbacks.isEmpty, "sign out removes observer")

// Timeouts and permission errors leave the existing retry path available.
p.user = FirebaseAuth.User(uid: "C"); p.startDungeonBattlePlayerPreload()
let c = Database.ref("/users/C")
p.fetchDungeonBattlePlayer { _, _, _, hp, _, _ in if hp == nil { failed += 1 } }
DispatchQueue.fireTimeouts()
check(failed == 2 && c.callbacks.isEmpty, "stalled preload fails without retaining the listener")
p.fetchDungeonBattlePlayer { _, _, _, hp, _, _ in check(hp == nil, "fallback must reject account changes too") }
check(p.fallbackReads == 2, "retry uses normal loading after a preload timeout")
p.user = FirebaseAuth.User(uid: "D")
p.fallbackCompletions.removeFirst()("Old", [], 100, 999, 999, 0)
p.startDungeonBattlePlayerPreload()
let d = Database.ref("/users/D")
struct Denied: Error {}
p.fetchDungeonBattlePlayer { _, _, _, hp, _, _ in if hp == nil { failed += 1 } }
d.cancelled?(Denied())
check(failed == 3 && d.callbacks.isEmpty, "permission denial exposes failure and releases observer")
p.startDungeonBattlePlayerPreload(); d.send(["userName": "Incomplete"])
p.fetchDungeonBattlePlayer { _, _, _, hp, _, _ in check(hp == 100, "invalid prefetched data uses the retry fetch") }
check(p.fallbackReads == 3, "invalid cached profile is never marked ready")
p.fallbackCompletions.removeFirst()("Player", [], 100, 100, 20, 0)
p.stopDungeonBattlePlayerPreload(); p.startDungeonBattlePlayerPreload(); d.send(data(hp: 160))
p.fetchDungeonBattlePlayer { _, _, _, hp, _, _ in check(hp == 160, "returning to dungeon reloads the current profile") }

// Legacy profiles may have no tutorial state even though their battle stats are complete.
var legacy = data(hp: 130, attack: 26)
legacy.removeValue(forKey: "tutorialNum")
private let legacyInfo = DungeonBattlePlayerInfo(data: legacy)
check(legacyInfo?.hp == 130 && legacyInfo?.attack == 26 && legacyInfo?.tutorial == 0,
      "missing tutorial state must not reject valid battle stats")
p.user = FirebaseAuth.User(uid: "Legacy"); p.startDungeonBattlePlayerPreload()
let legacyRef = Database.ref("/users/Legacy")
var legacyResponses = 0
p.fetchDungeonBattlePlayer { name, avatars, money, hp, attack, tutorial in
    legacyResponses += 1
    check(name == "Player" && avatars?.count == 1 && money == 100 && hp == 130 && attack == 26 && tutorial == 0,
          "preload completes a legacy battle without falling back or changing stats")
}
legacyRef.send(legacy)
check(legacyResponses == 1 && p.fallbackReads == 3, "legacy preload succeeds exactly once without another read")

let reader = ProfileReadProbe()
var singleResponses = 0
reader.fetchUserInfo { name, avatars, money, hp, attack, tutorial in
    singleResponses += 1
    check(name == "Player" && avatars?.count == 1 && money == 100 && hp == 130 && attack == 26 && tutorial == 0,
          "ordinary profile read also accepts missing tutorial state")
}
legacyRef.singleRead?(Snapshot(value: legacy))
check(singleResponses == 1, "legacy fallback completes exactly once")
for step in [0, 4, 7, 8] {
    var profile = legacy; profile["tutorialNum"] = step
    check(DungeonBattlePlayerInfo(data: profile)?.tutorial == step, "preload preserves saved tutorial state")
    reader.fetchUserInfo { _, _, _, hp, _, tutorial in
        check(hp == 130 && tutorial == step, "ordinary read preserves saved tutorial state")
    }
    legacyRef.singleRead?(Snapshot(value: profile))
}
for field in ["avatars", "userMoney", "userHp", "userAttack"] {
    var incomplete = legacy; incomplete.removeValue(forKey: field)
    check(DungeonBattlePlayerInfo(data: incomplete) == nil, "preload must reject missing required stats")
    reader.fetchUserInfo { _, avatars, money, hp, attack, tutorial in
        check(avatars == nil && money == nil && hp == nil && attack == nil && tutorial == nil,
              "ordinary read must reject missing required stats")
    }
    legacyRef.singleRead?(Snapshot(value: incomplete))
}
reader.fetchUserInfo { _, _, _, hp, _, _ in check(hp == nil, "permission denial still fails ordinary read") }
legacyRef.singleReadCancelled?(Denied())
reader.currentUserId = nil
reader.fetchUserInfo { _, _, _, hp, _, _ in check(hp == nil, "signed-out ordinary read still fails") }
print("Dungeon preload: \(checks) checks passed")
'''

with tempfile.TemporaryDirectory(prefix="itquiz-dungeon-preload-") as tmp:
    directory = Path(tmp)
    swift = directory / "Tests.swift"
    swift.write_text(source)
    binary = directory / "tests"
    subprocess.run(["xcrun", "swiftc", "-swift-version", "5", str(swift), "-o", str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
