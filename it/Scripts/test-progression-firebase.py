#!/usr/bin/env python3
"""Run production adapters with Firebase iOS SDK against a LOCAL demo emulator.

Usage: python3 Scripts/test-progression-firebase.py DERIVED_DATA BOOTED_SIMULATOR
Requires the database emulator at 127.0.0.1:9951, demo-progression-regression.
No production configuration, accounts, credentials or database are used.
"""
from pathlib import Path
import subprocess
import sys
import tempfile
import json
import os
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
PROJECT = 'demo-progression-regression'
BASE = f'http://127.0.0.1:9951'

# Fail before touching fixtures when CoreSimulator is unavailable.
if len(sys.argv) != 3:
    raise SystemExit("Usage: test-progression-firebase.py DERIVED_DATA BOOTED_SIMULATOR")
try:
    inventory = subprocess.run(['xcrun', 'simctl', 'list', 'devices', 'available', '-j'],
        check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=15)
except (subprocess.SubprocessError, OSError) as error:
    raise SystemExit("CoreSimulator is unavailable; SDK runtime tests were not run: " + str(error))
devices = json.loads(inventory.stdout).get('devices', {})
if not any(device.get('udid') == sys.argv[2] and device.get('state') == 'Booted'
           for group in devices.values() for device in group):
    raise SystemExit("The selected simulator must be available and Booted; SDK runtime tests were not run")


def declaration(source, marker):
    start = source.index(marker)
    opening = source.index('{', start)
    end, depth = opening + 1, 1
    while depth:
        depth += (source[end] == '{') - (source[end] == '}')
        end += 1
    return source[start:end]


# Explicit localhost and a demo namespace; owner bypass is for these fixtures only.
rules = {'rules': {'users': {'$uid': {'.read': "$uid !== 'unreadable'", '.write': "$uid !== 'denied'"}},
                   'storys': {'$uid': {'.read': True, '.write': "$uid !== 'denied'"}}}}
request = urllib.request.Request(f'{BASE}/.settings/rules.json?ns={PROJECT}',
    data=json.dumps(rules).encode(), method='PUT', headers={'Content-Type': 'application/json', 'Authorization': 'Bearer owner'})
urllib.request.urlopen(request, timeout=5).read()
for path, value in [('users/denied', {'level': 1, 'experience': 90, 'userMoney': 250}),
                    ('storys/denied', {'position': 2, 'stamina': 100})]:
    request = urllib.request.Request(f'{BASE}/{path}.json?ns={PROJECT}',
        data=json.dumps(value).encode(), method='PUT', headers={'Content-Type': 'application/json', 'Authorization': 'Bearer owner'})
    urllib.request.urlopen(request, timeout=5).read()

source = '''
import Foundation
import FirebaseCore
import FirebaseDatabase
enum InventoryItemType: String, Codable { case ticket; var userFieldKey: String { "ticket" } }
struct InventoryReward: Codable, Hashable { let type: InventoryItemType; let amount: Int }
final class GuildManager {
    static let shared = GuildManager()
    func recordExperience(_ amount: Int) {}
    func recordDungeonStep() {}
}
'''
source += (ROOT / 'Quiz/OtomoProgress.swift').read_text()
source += (ROOT / 'Quiz/QuizQuestion.swift').read_text()
source += (ROOT / 'Quiz/ProgressionReward.swift').read_text()
source += '''
final class AuthManager {
    static var shared: AuthManager!
    static var hasUnlimitedCoins = false
    let database: Database
    var currentUserId: String?
    var experience = 0, level = 1, money = 0
    var coinBalanceError: String?
    var levelUpEvent: ProgressionLevelUp?
    var recentQuizRewardChanges: [QuizRewardExperienceChange] = []
    var publishedProgressionRewards = Set<String>()
    var titles: [String] = []
    init(database: Database, uid: String) { self.database = database; currentUserId = uid }
    func intValue(from value: Any?) -> Int { ProgressionRewardMutation.integer(value) }
    func setInventoryCount(_ value: Int, for type: InventoryItemType) {}
    func saveTitleForUser(userId: String, title: String) { titles.append(title) }
    func publishOtomoExperience(for award: OtomoExperienceAward, in data: [String: Any], userID: String) {}
    func recordDungeonStep(position: Int, advanced: Bool = false) {}
'''
auth = (ROOT / 'Managers/AuthManager.swift').read_text()
for marker in ['func commitProgressionReward(', 'func consumeLevelUpEvent()', 'func enqueueQuizReward(',
               'private func submitProgressionReward(', 'func addMoney(', 'func fetchCoinBalance(']:
    # Inject a named Firebase client so two independent caches can compete.
    source += declaration(auth, marker).replace('Database.database()', 'database').replace('private func', 'func') + '\n'
source += '''
}
final class Progress {
    struct Constants { static let finalFloor = 300 }
    let authManager: AuthManager
    let dbRef: DatabaseReference
    var userPosition = 2, stamina = 100, shields = 0
    init(auth: AuthManager) { authManager = auth; dbRef = auth.database.reference() }
    func refreshRecoveryCountdown() {}
    func consumeDefeatShield() -> Bool { if shields == 0 { return false }; shields -= 1; return true }
'''
story = (ROOT / 'Story/StoryView.swift').read_text()
for marker in ['var dungeonStaminaCost:', 'func commitDungeonSettlement(']:
    source += declaration(story, marker) + '\n'
source += r'''
}
var checks = 0
func check(_ value: @autoclosure () -> Bool, _ message: String) {
    checks += 1
    guard value() else { print("FAIL " + message); exit(1) }
}
func wait(_ condition: () -> Bool) {
    let deadline = Date(timeIntervalSinceNow: 20)
    while !condition() && Date() < deadline { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)) }
    check(condition(), "callback completes before timeout")
}
func client(_ name: String) -> Database {
    let options = FirebaseOptions(googleAppID: "1:1234567890:ios:0000000000000000000000", gcmSenderID: "1234567890")
    options.projectID = "demo-progression-regression"
    options.databaseURL = "https://demo-progression-regression.firebaseio.com"
    FirebaseApp.configure(name: name, options: options)
    let db = Database.database(app: FirebaseApp.app(name: name)!)
    db.useEmulator(withHost: "127.0.0.1", port: 9951)
    return db
}
func write(_ db: Database, _ path: String, _ data: [String: Any]) {
    var done = false
    db.reference().child(path).setValue(data) { error, _ in check(error == nil, "fixture saves"); done = true }
    wait { done }
}
func read(_ db: Database, _ path: String) -> [String: Any] {
    var value: [String: Any]?
    db.reference().child(path).getData { error, snapshot in
        check(error == nil, "server read succeeds"); value = snapshot?.value as? [String: Any]
    }
    wait { value != nil }; return value!
}
func integer(_ data: [String: Any], _ key: String) -> Int { ProgressionRewardMutation.integer(data[key]) }
let dbA = client("progression-A"), dbB = client("progression-B")
let uid = "test-" + UUID().uuidString
let a = AuthManager(database: dbA, uid: uid), b = AuthManager(database: dbB, uid: uid)
AuthManager.shared = a
UserDefaults.standard.removeObject(forKey: "progressionRewards.v1.denied")
write(dbA, "users/" + uid, ["level": 1, "experience": 90, "userMoney": 250])
func reward(_ id: String, xp: Int = 0, coins: Int = 0) -> ProgressionReward {
    ProgressionReward(id: id, userID: uid, experience: xp, coins: coins)!
}
var callbacks = 0
let first = reward("one", xp: 20, coins: 30), second = reward("two", xp: 5, coins: 40)
a.commitProgressionReward(first) { check($0, "client A commits"); callbacks += 1 }
b.commitProgressionReward(second) { check($0, "client B commits"); callbacks += 1 }
wait { callbacks == 2 }
let both = read(dbA, "users/" + uid)
check(integer(both, "level") == 2 && integer(both, "experience") == 15, "two independent caches preserve XP")
check(integer(both, "userMoney") == 320, "two independent caches preserve coins")
check(integer(both, "userAttack") == 22 && integer(both, "userHp") == 110, "SDK stores final level stats")
callbacks = 0
for c in [a, b] { c.commitProgressionReward(first) { check($0, "duplicate acknowledges"); callbacks += 1 } }
wait { callbacks == 2 }
check(integer(read(dbA, "users/" + uid), "userMoney") == 320, "two-client duplicate does not pay twice")
let aNotice = a.consumeLevelUpEvent(), bNotice = b.consumeLevelUpEvent()
check(aNotice != nil || bNotice != nil, "committed level has a notice")
var done = false
a.commitProgressionReward(reward("third", xp: 200)) { check($0, "second level commits"); done = true }
wait { done }
check(a.consumeLevelUpEvent()?.level == 3, "second level also notifies with SDK")
// Offline rewards persist before any networking, then replay once after reconnect.
dbA.goOffline()
check(a.enqueueQuizReward(sessionID: "offline", userID: uid, experience: 10, coins: 100), "offline reward is queued")
let pending = ProgressionRewardOutbox.pending(userID: uid)
check(pending.count == 1, "offline reward retained")
dbA.goOnline()
for _ in 0..<2 {
    done = false
    a.commitProgressionReward(pending[0]) { check($0, "reconnect/replay commits"); done = true }
    wait { done }
}
check(integer(read(dbA, "users/" + uid), "userMoney") == 420, "offline replay pays once")
ProgressionRewardOutbox.acknowledge(pending[0])
// Actual server permission rejection never publishes the award and keeps it queued.
let denied = AuthManager(database: dbA, uid: "denied")
done = false
denied.addMoney(amount: 100) { check(!$0, "server permission denial is reported"); done = true }
wait { done }
check(denied.money == 0 && denied.levelUpEvent == nil, "permission denial cannot publish coins or level")
check(ProgressionRewardOutbox.pending(userID: "denied").count == 1, "permission denial keeps reward pending")
check(integer(read(dbA, "users/denied"), "userMoney") == 250, "rejected award does not change server balance")
for id in [uid, "missing", "unreadable"] {
    let reader = AuthManager(database: dbB, uid: id)
    done = false
    reader.fetchCoinBalance { value in
        switch value {
        case .success(let coins): check(id == uid && coins == 420, "balance returns current server coins")
        case .failure: check(id != uid, "missing/denied balance completes with an error")
        }
        done = true
    }
    wait { done }
}
// The real SDK executes duplicate settlement requests using the same receipt.
write(dbA, "storys/" + uid, ["position": 2, "stamina": 100])
let progress = Progress(auth: a)
callbacks = 0
let battle = DungeonRewardSettlement(kind: .victory, expectedPosition: 2, staminaCost: 10)
let combinedReward = ProgressionReward(id: "battle-one", userID: uid, experience: 10, coins: 10, dungeon: battle)!
for _ in 0..<2 {
    progress.commitDungeonSettlement(combinedReward) { result in
        check(result == .applied, "SDK settlement succeeds")
        callbacks += 1
    }
}
wait { callbacks == 2 }
let position = read(dbA, "storys/" + uid)
check(integer(position, "position") == 3 && integer(position, "stamina") == 90,
      "duplicate SDK settlement advances and charges once")
let deniedProgress = Progress(auth: denied)
done = false
let deniedReward = ProgressionReward(id: "battle-denied", userID: "denied", experience: 10, coins: 10, dungeon: battle)!
deniedProgress.commitDungeonSettlement(deniedReward) { result in
    check(result == nil, "denied settlement must fail")
    done = true
}
wait { done }
check(deniedProgress.userPosition == 2 && deniedProgress.stamina == 100, "denied progress preserves local state")
check(integer(read(dbA, "storys/denied"), "position") == 2, "denied progress preserves server state")
UserDefaults.standard.removeObject(forKey: "progressionRewards.v1." + uid)
UserDefaults.standard.removeObject(forKey: "progressionRewards.v1.denied")
print("Firebase SDK progression: \(checks) checks passed; localhost demo emulator only")
exit(0)
'''

derived = Path(sys.argv[1])
products = derived / 'Build/Products/Debug-iphonesimulator'
maps = derived / 'Build/Intermediates.noindex/GeneratedModuleMaps-iphonesimulator'
sdk = subprocess.check_output(['xcrun', '--sdk', 'iphonesimulator', '--show-sdk-path'], text=True).strip()
with tempfile.TemporaryDirectory(prefix='progression-firebase-') as directory:
    folder = Path(directory)
    swift = folder / 'main.swift'; swift.write_text(source)
    binary = folder / 'probe'
    command = ['xcrun', 'swiftc', '-swift-version', '5', '-target', 'arm64-apple-ios17.0-simulator',
               '-sdk', sdk, '-I', str(products), '-I', str(maps)]
    for module in maps.glob('*.modulemap'):
        command += ['-Xcc', '-fmodule-map-file=' + str(module)]
    for name in ['third-party-IsAppEncrypted', 'FirebaseSharedSwift', 'FirebaseCore', 'FirebaseCoreInternal',
                 'FirebaseCoreExtension', 'FirebaseDatabase', 'FirebaseDatabaseInternal', 'FirebaseAuthInterop',
                 'FirebaseAppCheckInterop', 'FBLPromises', 'leveldb', 'GoogleUtilities-Environment',
                 'GoogleUtilities-Logger', 'GoogleUtilities-NSData', 'GoogleUtilities-UserDefaults',
                 'GoogleUtilities-Network', 'GoogleUtilities-Reachability']:
        command.append(str(products / (name + '.o')))
    command += ['-framework', 'Foundation', '-framework', 'UIKit', '-framework', 'Security',
                '-framework', 'SystemConfiguration', '-lz', '-lc++', '-lsqlite3', '-Xlinker', '-ObjC',
                str(swift), '-o', str(binary)]
    environment = os.environ.copy(); environment["SDKROOT"] = sdk
    subprocess.run(command, check=True, env=environment)
    subprocess.run(['codesign', '--force', '--sign', '-', str(binary)], check=True)
    subprocess.run(['xcrun', 'simctl', 'spawn', sys.argv[2], str(binary)], check=True, timeout=150)
