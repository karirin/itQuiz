"""Exercise current persistence adapters with cold caches, retries and server failures.

Firebase/SwiftUI are deterministic stand-ins. Real transaction bodies, queue,
dungeon reward settlement, balance callback and map appearance guard are compiled.
"""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def declaration(source, marker):
    start = source.index(marker)
    opening = source.index('{', start)
    end, depth = opening + 1, 1
    while depth:
        depth += (source[end] == '{') - (source[end] == '}')
        end += 1
    return source[start:end]


auth = (ROOT / 'Managers/AuthManager.swift').read_text()
story = (ROOT / 'Story/StoryView.swift').read_text()
swift = r'''
import Foundation
struct DispatchQueue {
    static let main = DispatchQueue()
    static var delayed: [() -> Void] = []
    func async(execute: () -> Void) { execute() }
    func asyncAfter(deadline: DispatchTime, execute: @escaping () -> Void) { Self.delayed.append(execute) }
    static func fireTimeouts() { let work = delayed; delayed = []; work.forEach { $0() } }
}
struct Animation { static func easeInOut(duration: Double) -> Animation { Animation() } }
func withAnimation(_ animation: Animation? = nil, _ block: () -> Void) { block() }
enum InventoryItemType: String, Codable { case ticket; var userFieldKey: String { "ticket" } }
struct InventoryReward: Codable, Hashable { let type: InventoryItemType; let amount: Int; static func merged(_ values: [Self]) -> [Self] { values } }
enum Event { case value }
struct Snapshot { let value: Any?; func exists() -> Bool { value != nil } }
final class MutableData { var value: Any?; init(_ value: Any?) { self.value = value } }
struct TransactionResult {
    let success: Bool
    static func abort() -> Self { Self(success: false) }
    static func success(withValue: MutableData) -> Self { Self(success: true) }
}
final class Database {
    static let shared = Database()
    static func database() -> Database { shared }
    var values: [String: [String: Any]] = [:]
    var pending: [() -> Void] = []
    var failWrites = false
    var cancelReads = false
    var missingRead = false
    var stallReads = false
    var writes = 0
    var transactions = 0
    func reference() -> DatabaseReference { DatabaseReference(path: "") }
    func reset(_ value: [String: Any], path: String) {
        values[path] = value; failWrites = false; cancelReads = false
        missingRead = false; stallReads = false; writes = 0; transactions = 0
        pending = []; DispatchQueue.delayed = []
    }
    func drain() { while !pending.isEmpty { pending.removeFirst()() } }
}
final class DatabaseReference {
    let path: String
    init(path: String) { self.path = path }
    func child(_ key: String) -> DatabaseReference { DatabaseReference(path: path + "/" + key) }
    func observeSingleEvent(of: Event, with callback: @escaping (Snapshot) -> Void,
                            withCancel cancel: @escaping (Error) -> Void) {
        let db = Database.shared
        if db.stallReads { return }
        if db.cancelReads { cancel(NSError(domain: "denied", code: 1)); return }
        callback(Snapshot(value: db.missingRead ? nil : db.values[path]))
    }
    func getData(completion: @escaping (Error?, Snapshot?) -> Void) {
        let db = Database.shared
        if db.stallReads { return }
        if db.cancelReads { completion(NSError(domain: "denied", code: 1), nil); return }
        completion(nil, Snapshot(value: db.missingRead ? nil : db.values[path]))
    }
    func runTransactionBlock(_ block: @escaping (MutableData) -> TransactionResult,
                            andCompletionBlock completion: @escaping (Error?, Bool, Snapshot?) -> Void,
                            withLocalEvents: Bool = false) {
        precondition(!withLocalEvents, "Speculative transaction events must stay hidden")
        let db = Database.shared; db.transactions += 1
        // Production seeding must survive a missing local cache.
        let initial = block(MutableData(nil))
        if !initial.success {
            completion(nil, false, Snapshot(value: db.values[path])); return
        }
        db.pending.append {
            // Replay against authoritative state after competing writes have committed.
            let current = MutableData(db.values[self.path])
            let outcome = block(current)
            if outcome.success && !db.failWrites {
                db.values[self.path] = current.value as? [String: Any]; db.writes += 1
                completion(nil, true, Snapshot(value: current.value))
            } else {
                completion(db.failWrites ? NSError(domain: "rejected", code: 1) : nil,
                           false, Snapshot(value: db.values[self.path]))
            }
        }
    }
}
final class GuildManager {
    static let shared = GuildManager()
    var xp = 0
    func recordExperience(_ amount: Int) { xp += amount }
    func recordDungeonStep() {}
}
'''
swift += (ROOT / 'Quiz/OtomoProgress.swift').read_text()
swift += (ROOT / 'Quiz/QuizQuestion.swift').read_text()
swift += (ROOT / 'Quiz/ProgressionReward.swift').read_text()
swift += declaration(auth, 'struct Avatar:') + '\n'
swift += r'''
final class AuthManager {
    static let shared = AuthManager()
    static var hasUnlimitedCoins = false
    var currentUserId: String? = "test-" + UUID().uuidString
    var experience = 0, level = 1, money = 0
    var coinBalanceError: String?
    var levelUpEvent: ProgressionLevelUp?
    var recentQuizRewardChanges: [QuizRewardExperienceChange] = []
    var publishedProgressionRewards = Set<String>()
    var titles: [String] = []
    var tickets = 0
    var publishedOtomoAwards: [OtomoExperienceAward] = []
    func intValue(from value: Any?) -> Int { ProgressionRewardMutation.integer(value) }
    func setInventoryCount(_ value: Int, for type: InventoryItemType) { tickets = value }
    func saveTitleForUser(userId: String, title: String) { titles.append(title) }
    func publishOtomoExperience(for award: OtomoExperienceAward, in data: [String: Any], userID: String) {
        publishedOtomoAwards.append(award)
    }
    func recordDungeonStep(position: Int, advanced: Bool = false) {}
'''
for marker in ['func enqueueQuizReward(', 'private func submitProgressionReward(',
               'func commitProgressionReward(', 'func consumeLevelUpEvent()',
               'func addExperience(', 'func addMoney(', 'func fetchCoinBalance(', 'func getUserMoney(',
               'func grantRewardBundle(', 'private func firebaseSafeKey(']:
    swift += declaration(auth, marker).replace('private func', 'func') + '\n'
swift += r'''
}
final class Progress {
    struct Constants { static let finalFloor = 300 }
    let authManager: AuthManager
    let dbRef = Database.shared.reference()
    init(auth: AuthManager) { authManager = auth }
'''
for marker in ['var dungeonStaminaCost:', 'func commitDungeonSettlement(']:
    swift += declaration(story, marker) + '\n'
swift += r'''
}
final class MapAuth { func startDungeonBattlePlayerPreload() {} }
final class MapModel {
    var active = false
    var starts = 0
    func startStaminaRecoveryTimer() { if !active { starts += 1 }; active = true }
}
final class MapProbe {
    var isDungeonVisible = false, hasAppeared = false
    let authManager = MapAuth(), viewModel = MapModel()
    func appear() {
'''
# Both battles persist the original encounter's position when they complete.
for name in ["StoryQuizView", "StoryUserQuizView"]:
    battle = (ROOT / "Quiz" / (name + ".swift")).read_text()
    finish = declaration(battle, "private func finishBattle()")
    assert "let position = battleStartPosition" in finish
    assert "queueBattleResult(" in finish and "from: position" in finish
    assert finish.index("queueBattleResult(") < finish.index("showCompletionMessage = true")
result = (ROOT / "Quiz/StoryQuizResultView.swift").read_text()
assert "settleDungeonBattle" not in result
sync = (ROOT / "Quiz/LearningSyncCoordinator.swift").read_text()
assert sync.index("commitDungeonSettlement(reward)") < sync.index("commitProgressionReward(reward)")
assert sync.index("if dungeonReceipt == .superseded") < sync.index("commitProgressionReward(reward)")

appearance = declaration(story, '.onAppear {\n                    isDungeonVisible = true')
swift += appearance[appearance.index('{') + 1:appearance.index('let userDefaults')]
swift += r'''
    }
}
var checks = 0
func check(_ value: @autoclosure () -> Bool, _ message: String) {
    checks += 1; precondition(value(), message)
}
let db = Database.shared
let auth = AuthManager()
let uid = auth.currentUserId!
let userPath = "/users/" + uid
let storyPath = "/storys/" + uid
func state(_ path: String, _ key: String) -> Int { ProgressionRewardMutation.integer(db.values[path]?[key]) }
func reward(_ id: String, xp: Int = 0, coins: Int = 0, items: [InventoryReward] = [],
            otomoAward: OtomoExperienceAward? = nil) -> ProgressionReward {
    ProgressionReward(id: id, userID: uid, experience: xp, coins: coins, items: items, otomoAward: otomoAward)!
}
func commit(_ reward: ProgressionReward) -> Bool {
    var result = false
    auth.commitProgressionReward(reward) { result = $0 }; db.drain()
    return result
}
// Both requests start from Lv1/90. Server retries must preserve both awards.
db.reset(["level": 1, "experience": 90, "userMoney": 250], path: userPath)
auth.commitProgressionReward(reward("A", xp: 20, coins: 30)) { check($0, "first award commits") }
auth.commitProgressionReward(reward("B", xp: 5, coins: 40)) { check($0, "competing award commits") }
db.drain()
check(auth.level == 2 && auth.experience == 15, "concurrent XP cannot roll level back")
check(auth.money == 320, "concurrent coins accumulate")
check(state(userPath, "userAttack") == 22 && state(userPath, "userHp") == 110, "stats use final level")
check(commit(reward("A", xp: 20, coins: 30)), "duplicate is acknowledged")
check(auth.experience == 15 && auth.money == 320, "receipt prevents duplicate awards")
let firstNotice = auth.consumeLevelUpEvent()
check(firstNotice?.previousLevel == 1 && firstNotice?.level == 2, "confirmed level event records old/new levels")
check(auth.consumeLevelUpEvent() == nil, "notice consumes once")
check(commit(reward("C", xp: 300)), "next level commits")
check(auth.consumeLevelUpEvent()?.level == 3, "second level also notifies")
check(auth.titles == ["レベル３"], "title occurs after successful save")
check(commit(reward("C", xp: 300)), "replayed level event acknowledges")
check(auth.consumeLevelUpEvent() == nil && auth.titles.count == 1, "replay cannot repeat notice/title")
// No speculative profile, coins or title after a rejected write.
let before = (auth.money, auth.level, auth.experience, auth.titles.count)
db.failWrites = true
check(!commit(reward("denied", xp: 2000, coins: 500)), "server rejection reports failure")
check(auth.money == before.0 && auth.level == before.1 && auth.experience == before.2,
      "failed save cannot claim XP or coins")
check(auth.levelUpEvent == nil && auth.titles.count == before.3, "failed save cannot notify or title")
db.failWrites = false
check(commit(reward("denied", xp: 2000, coins: 500)), "same receipt retries after failure")
check(auth.level == 7 && auth.titles.contains("レベル５"), "multi-level award grants crossed milestone")
check(state(userPath, "userAttack") == 32 && state(userPath, "userHp") == 160, "multi-level stats atomic")
check(commit(reward("items", items: [.init(type: .ticket, amount: 2)])), "items save with reward")
check(commit(reward("items", items: [.init(type: .ticket, amount: 2)])) && auth.tickets == 2,
      "item retries are idempotent")
// User switch before completion must not mutate the new account's UI.
auth.commitProgressionReward(reward("switch", xp: 10, coins: 10)) { check($0, "old account can finish its captured write") }
auth.currentUserId = "another-account"
let uiBefore = auth.money; db.drain()
check(auth.money == uiBefore, "old account completion cannot change current UI")
auth.currentUserId = uid
// Durable outbox survives a fresh defaults instance and remains partitioned by UID.
let suite = "ProgressionTests-" + UUID().uuidString
let defaults = UserDefaults(suiteName: suite)!
let legacy = """
{"id":"legacy","userID":"player","experience":0,"coins":1,"items":[]}
"""
check((try! JSONDecoder().decode(ProgressionReward.self, from: Data(legacy.utf8))).otomoAward == nil,
      "old queued awards still decode")
let legacyAvatar = """
{"name":"ネッキー","attack":20,"health":20,"usedFlag":1,"count":2}
"""
let starter = try! JSONDecoder().decode(Avatar.self, from: Data(legacyAvatar.utf8))
check(starter.otomoProgress.level == 1 && starter.effectiveHealth == 20 && starter.count == 2,
      "old cached avatars start at level one with their original stats")
let otomo = OtomoExperienceAward(name: "ネッキー", experience: 10)!
let queued = reward("quiz-queued", xp: 20, coins: 30, otomoAward: otomo)
db.values[userPath]?["avatars"] = [
    "original": ["name": "ネッキー", "usedFlag": 0, "otomoExperience": 95],
    "duplicate": ["name": "ネッキー", "usedFlag": 0, "count": 3],
    "equipped": ["name": "タマ", "usedFlag": 1]
]
check(ProgressionRewardOutbox.enqueue(queued, defaults: defaults), "offline enqueue succeeds")
check(ProgressionRewardOutbox.enqueue(queued, defaults: defaults), "duplicate enqueue succeeds")
check(!ProgressionRewardOutbox.enqueue(reward("quiz-queued", xp: 99), defaults: defaults), "cannot alter an in-flight reward")
let relaunched = UserDefaults(suiteName: suite)!
check(ProgressionRewardOutbox.pending(userID: uid, defaults: relaunched) == [queued], "restart retains exact pending reward")
check(ProgressionRewardOutbox.pending(userID: "other", defaults: relaunched).isEmpty, "accounts never share rewards")
let startingPlayerExperience = state(userPath, "experience")
check(commit(queued), "reconnected upload succeeds")
let coinsOnce = auth.money
check(commit(queued), "lost acknowledgement retries safely")
check(auth.money == coinsOnce, "lost acknowledgement cannot double award")
check(auth.recentQuizRewardChanges.count == 1, "a replay cannot repeat the quiz experience change")
let growth = auth.recentQuizRewardChanges.first
check(growth?.id == queued.id && growth?.previousExperience == startingPlayerExperience
    && growth?.currentExperience == auth.experience, "quiz receipt records the exact player progress")
check(growth?.previousOtomoExperience == 95 && growth?.currentOtomoExperience == 105,
      "quiz receipt records the participating companion's progress across the level boundary")
let owned = db.values[userPath]?["avatars"] as! [String: [String: Any]]
check(owned["original"]?["otomoExperience"] as? Int == 105 && owned["duplicate"]?["otomoExperience"] as? Int == 105,
      "replayed XP applies once to the participating companion, including legacy duplicate rows")
check(owned["equipped"]?["otomoExperience"] == nil && owned["duplicate"]?["count"] as? Int == 3,
      "switching companions or owning copies does not change XP attribution")
check(auth.publishedOtomoAwards.last == otomo, "confirmed XP reaches the roster")
auth.commitProgressionReward(reward("otomo-A", otomoAward: otomo)) { check($0, "first companion award commits") }
auth.commitProgressionReward(reward("otomo-B", otomoAward: otomo)) { check($0, "second companion award commits") }
db.drain()
check((db.values[userPath]?["avatars"] as? [String: [String: Any]])?["original"]?["otomoExperience"] as? Int == 125,
      "concurrent companion awards add to the latest saved XP")
check(OtomoProgress(experience: 99).level == 1 && OtomoProgress(experience: 100).level == 2,
      "first level requires 100 XP")
let maxAward = OtomoExperienceAward(name: "ネッキー", experience: OtomoProgress.maximumExperience)!
check(commit(reward("maximum", otomoAward: maxAward)), "maximum growth commits")
let capped = (db.values[userPath]?["avatars"] as? [String: [String: Any]])?["original"]?["otomoGrowthExperience"] as? Int
check(capped == OtomoProgress.maximumExperience && OtomoProgress(experience: capped ?? 0).level == 50,
      "XP and level stop at the cap")
let legacyQuiz = reward("quiz-legacy", xp: 20, otomoAward: otomo)
let legacyReceipt = QuizRewardExperienceChange(reward: legacyQuiz, receipt: ["previousLevel": 1, "level": 2])
check(legacyReceipt.currentExperience == nil && legacyReceipt.currentOtomoExperience == nil,
      "old quiz receipts fall back to the current profile")
ProgressionRewardOutbox.acknowledge(queued, defaults: relaunched)
check(ProgressionRewardOutbox.pending(userID: uid, defaults: defaults).isEmpty, "only success removes pending reward")
defaults.removePersistentDomain(forName: suite)
// The legacy coin API is now persisted and emits success only after commit.
db.failWrites = true
var addSucceeded = true
let existingMoney = auth.money
auth.addMoney(amount: 100) { addSucceeded = $0 }; db.drain()
check(!addSucceeded && auth.money == existingMoney, "coin failure preserves UI balance")
let retained = ProgressionRewardOutbox.pending(userID: uid)
check(retained.count == 1 && retained[0].coins == 100, "failed coin award remains queued")
db.failWrites = false
check(commit(retained[0]), "retained coin award recovers")
ProgressionRewardOutbox.acknowledge(retained[0])
// Every balance read completes once, and failures are distinguishable from zero.
for failure in ["none", "missing", "denied", "timeout"] {
    db.missingRead = failure == "missing"; db.cancelReads = failure == "denied"; db.stallReads = failure == "timeout"
    var callbacks = 0, succeeded = false
    auth.fetchCoinBalance { result in callbacks += 1; if case .success = result { succeeded = true } }
    DispatchQueue.fireTimeouts()
    check(callbacks == 1, "balance completes exactly once: " + failure)
    check(succeeded == (failure == "none"), "balance result distinguishes failure: " + failure)
}
db.missingRead = false; db.cancelReads = false; db.stallReads = false
// A durable dungeon result can retry either transaction after a restart.
let model = Progress(auth: auth)
func dungeonReward(_ id: String, kind: DungeonRewardSettlement.Kind, at position: Int = 2,
                   cost: Int = 10, coins: Int = 10, supply: Bool = false) -> ProgressionReward {
    let dungeon = DungeonRewardSettlement(kind: kind, expectedPosition: position, staminaCost: cost)
    return ProgressionReward(id: id, userID: uid, experience: 0, coins: coins,
                             items: supply ? [.init(type: .ticket, amount: 1)] : [], dungeon: dungeon)!
}
func settle(_ reward: ProgressionReward) -> DungeonSettlementMutation.Receipt? {
    var receipt: DungeonSettlementMutation.Receipt?
    model.commitDungeonSettlement(reward) { receipt = $0 }; db.drain()
    return receipt
}
db.reset(["position": 2, "stamina": 100], path: storyPath)
let chest = dungeonReward("treasure-one", kind: .treasure, coins: 0, supply: true)
check(ProgressionRewardOutbox.enqueue(chest), "treasure stored before moving")
db.failWrites = true
check(settle(chest) == nil && state(storyPath, "position") == 2, "failed move leaves chest reachable")
db.failWrites = false
check(settle(chest) == .applied && state(storyPath, "position") == 3 &&
      state(storyPath, "stamina") == 90, "reconnected move commits once")
db.failWrites = true
let ticketsBefore = auth.tickets
check(!commit(chest), "inventory write can fail after position is committed")
check(ProgressionRewardOutbox.pending(userID: uid) == [chest], "pending award survives separate write failure")
db.failWrites = false
let restored = ProgressionRewardOutbox.pending(userID: uid)[0]
check(settle(restored) == .applied && commit(restored), "the same receipt can resume and grant the missing item")
check(settle(restored) == .applied && commit(restored), "repeat after a lost acknowledgement succeeds")
check(state(storyPath, "stamina") == 90 && auth.tickets == ticketsBefore + 1, "replay cannot charge or grant twice")
ProgressionRewardOutbox.acknowledge(restored)
let stale = dungeonReward("quiz-stale", kind: .victory)
check(settle(stale) == .superseded && settle(stale) == .superseded, "another device's move suppresses rewards on every retry")
check(state(storyPath, "position") == 3 && state(storyPath, "stamina") == 90, "a stale result does not affect progress")

for (name, kind, position, stamina, cost, expectedPosition, expectedStamina) in [
    ("victory", DungeonRewardSettlement.Kind.victory, 2, 100, 10, 3, 90),
    ("defeat", .defeat, 2, 100, 10, 2, 90),
    ("shield", .defeat, 2, 100, 0, 2, 100),
    ("rival", .victory, 2, 100, 0, 3, 100),
    ("final", .victory, 300, 100, 10, 300, 100)
] {
    db.reset(["position": position, "stamina": stamina], path: storyPath)
    let battle = dungeonReward("quiz-" + name, kind: kind, at: position, cost: cost)
    check(settle(battle) == .applied && settle(battle) == .applied, name + " retries use the same receipt")
    check(state(storyPath, "position") == expectedPosition && state(storyPath, "stamina") == expectedStamina,
          name + " advances and charges correctly")
}
db.reset(["position": 2, "stamina": 9], path: storyPath)
let insufficient = dungeonReward("insufficient", kind: .victory)
check(settle(insufficient) == nil && state(storyPath, "position") == 2, "insufficient stamina is retryable")
db.values[storyPath]?["stamina"] = 10
check(settle(insufficient) == .applied && state(storyPath, "stamina") == 0, "recovered stamina releases the queued battle")

db.reset(["position": 2, "stamina": 100], path: storyPath)
let accountBattle = dungeonReward("quiz-account", kind: .victory)
var returned: DungeonSettlementMutation.Receipt?
model.commitDungeonSettlement(accountBattle) { returned = $0 }
auth.currentUserId = "new-account"
db.drain()
check(returned == nil && state(storyPath, "position") == 2, "account switches reject the stale transaction")
auth.currentUserId = uid
check(settle(accountBattle) == .applied, "original account can retry its result")

let win = DungeonRivalRating.updates(battleID: "one", userID: uid, rivalID: "other", victory: true)
let loss = DungeonRivalRating.updates(battleID: "two", userID: uid, rivalID: "other", victory: false)
check(win.count == 2 && win.values.reduce(0, +) == 0 && loss.count == 2 && loss.values.reduce(0, +) == 0,
      "one atomic update records both sides")
var ledger = win.merging(loss) { _, new in new }
ledger.merge(win) { _, new in new }
let changes = Dictionary(uniqueKeysWithValues: ledger.compactMap { key, value -> (String, Int)? in
    guard key.hasPrefix("users/" + uid + "/"), let id = key.split(separator: "/").last else { return nil }
    return (String(id), value)
})
let rating = DungeonRivalRating.rating(in: ["rankMatchPoint": 195, "rank": 2, DungeonRivalRating.resultsKey: changes])
check(rating.points == 195 && rating.rank == 2, "replays do not duplicate points and independent matches accumulate")
let rankUp = DungeonRivalRating.rating(in: ["rankMatchPoint": 195, "rank": 2, DungeonRivalRating.resultsKey: ["one": 10]])
check(rankUp.points == 205 && rankUp.rank == 3, "existing rank baseline survives the point threshold")
// Re-entering a retained map starts exactly one recovery timer.
let map = MapProbe(); map.appear(); map.appear()
check(map.viewModel.starts == 1 && map.viewModel.active, "reappearance does not create duplicate timer")
map.viewModel.active = false; map.appear()
check(map.viewModel.starts == 2 && map.viewModel.active, "return after disappear resumes recovery")
check(ProgressionReward(id: "bad/key", userID: uid, experience: 1, coins: 1) == nil, "invalid Firebase key rejected")
check(ProgressionReward(id: "bad", userID: uid, experience: -1, coins: 1) == nil, "negative XP rejected")
// Story coin and user EXP rewards must commit atomically and survive lost acknowledgements.
db.reset(["level": 1, "experience": 90, "userMoney": 100], path: userPath)
var storyPaid = false
let storyTitleCount = auth.titles.count
let storyGuildXP = GuildManager.shared.xp
auth.grantRewardBundle(idempotencyKey: "story-level-reward", coinAmount: 60, itemRewards: [], experienceAmount: 220) { storyPaid = $0 }
db.drain()
check(storyPaid && state(userPath, "level") == 3 && state(userPath, "experience") == 10
      && state(userPath, "userMoney") == 160, "story EXP and coins commit in one transaction")
check(auth.levelUpEvent?.previousLevel == 1 && auth.levelUpEvent?.level == 3
      && auth.titles.count == storyTitleCount + 1 && GuildManager.shared.xp == storyGuildXP + 220,
      "story level-up retains the existing notice, title and guild EXP")
auth.grantRewardBundle(idempotencyKey: "story-level-reward", coinAmount: 999, itemRewards: [], experienceAmount: 999) { storyPaid = $0 }
db.drain()
check(storyPaid && state(userPath, "experience") == 10 && state(userPath, "userMoney") == 160,
      "a lost acknowledgement cannot double the story EXP or coins")
check(auth.titles.count == storyTitleCount + 1 && GuildManager.shared.xp == storyGuildXP + 220,
      "story receipt replay cannot repeat the title or guild EXP")
db.failWrites = true
var failedStory = true
auth.grantRewardBundle(idempotencyKey: "story-level-retry", coinAmount: 40, itemRewards: [], experienceAmount: 20) { failedStory = $0 }
db.drain()
check(!failedStory && state(userPath, "experience") == 10 && state(userPath, "userMoney") == 160,
      "failed story settlement must not partially award EXP")
db.failWrites = false
auth.grantRewardBundle(idempotencyKey: "story-level-retry", coinAmount: 40, itemRewards: [], experienceAmount: 20) { failedStory = $0 }
db.drain()
check(failedStory && state(userPath, "experience") == 30 && state(userPath, "userMoney") == 200,
      "reconnection releases the same saved story reward once")
UserDefaults.standard.removeObject(forKey: "progressionRewards.v1." + uid)
print("Progression persistence: \(checks) checks passed (Release stamina/coin rules)")
'''

with tempfile.TemporaryDirectory(prefix='progression-regression-') as directory:
    source = Path(directory) / 'main.swift'
    binary = Path(directory) / 'tests'
    source.write_text(swift)
    subprocess.run(['xcrun', 'swiftc', '-swift-version', '5', str(source), '-o', str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
