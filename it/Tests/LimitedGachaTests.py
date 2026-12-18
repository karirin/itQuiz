"""Run production schedules, every weighted roll, and expiry during Firebase retries."""
from pathlib import Path
import json
import os
import subprocess
import tempfile
import unicodedata

ROOT = Path(__file__).resolve().parents[1]


def declaration(source, marker):
    start = source.index(marker)
    opening = source.index('{', start)
    end, depth = opening + 1, 1
    while depth:
        depth += (source[end] == '{') - (source[end] == '}')
        end += 1
    return source[start:end]


gacha = (ROOT / 'Gacha/GachaView.swift').read_text()
auth = (ROOT / 'Managers/AuthManager.swift').read_text()
swift = (ROOT / 'Gacha/LimitedGachaEvent.swift').read_text() + r'''

struct Color {
    init(hex: String) {}
    init(red: Double, green: Double, blue: Double) {}
    static let gray = Color(hex: ""), blue = gray, cyan = gray, purple = gray, pink = gray, white = gray
    static let orange = gray, yellow = gray, red = gray
    func opacity(_ value: Double) -> Self { self }
}
var roll = 0
var testDate = ISO8601DateFormatter().date(from: "2026-10-30T00:00:00+09:00")!
func nextRoll(in range: Range<Int>) -> Int { precondition(range.contains(roll)); return roll }
'''
swift += declaration(gacha, 'enum GachaRarity:') + '\n'
swift += declaration(gacha, 'enum GachaMode {') + '\n'
# Only substitute entropy and the clock; the catalog, selection and commit code are production code.
swift += declaration(gacha, 'class GachaManager {').replace(
    'Int.random(in: 0..<totalProbability)', 'nextRoll(in: 0..<totalProbability)'
).replace('LimitedGachaEvent.now', 'testDate') + '\n'
swift += r'''
enum R2ArtworkCatalog { static let isPrototype = true }
struct Avatar { let name: String; let attack: Int; let health: Int; let usedFlag: Int; let count: Int }
enum InventoryItemType { case ticket; var userFieldKey: String { "ticket" } }
final class MutableData { var value: Any?; init(_ value: Any?) { self.value = value } }
struct DataSnapshot { let value: Any? }
struct TransactionResult {
    let committed: Bool
    static func abort() -> Self { Self(committed: false) }
    static func success(withValue: MutableData) -> Self { Self(committed: true) }
}
enum Event { case value }
final class Database {
    static let shared = Database()
    var data: [String: Any] = [:]
    var beforeRead: (() -> Void)?
    var beforeRetry: (() -> Void)?
    var fail = false
    static func database() -> Database { shared }
    func reference() -> DatabaseReference { DatabaseReference() }
}
final class DatabaseReference {
    var key: String? { UUID().uuidString }
    func child(_ name: String) -> Self { self }
    func childByAutoId() -> Self { self }
    func observeSingleEvent(of: Event, with callback: (DataSnapshot) -> Void, withCancel: (Error) -> Void) {
        Database.shared.beforeRead?()
        callback(DataSnapshot(value: Database.shared.data))
    }
    func runTransactionBlock(_ block: (MutableData) -> TransactionResult,
        andCompletionBlock completion: (Error?, Bool, DataSnapshot?) -> Void) {
        let database = Database.shared
        _ = block(MutableData(nil))
        database.beforeRetry?()
        let current = MutableData(database.data)
        let result = block(current)
        let committed = result.committed && !database.fail
        if committed { database.data = current.value as! [String: Any] }
        completion(nil, committed, DataSnapshot(value: database.data))
    }
}
final class AuthManager {
    static var hasUnlimitedCoins = false
    var currentUserId: String? = "user"
    var money = 0
    func intValue(from value: Any?) -> Int { value as? Int ?? 0 }
    func setInventoryCount(_ count: Int, for type: InventoryItemType) {}
    func ownedAvatar(from data: [String: Any]) -> Avatar? {
        guard let name = data["name"] as? String, let attack = data["attack"] as? Int,
              let health = data["health"] as? Int else { return nil }
        return Avatar(name: name, attack: attack, health: health,
                      usedFlag: data["usedFlag"] as? Int ?? 0, count: data["count"] as? Int ?? 1)
    }
    func saveOfflineOwnedAvatars(_ avatars: [Avatar], userId: String) {}

'''
for marker in ['    func commitGachaResult(', '    func commitGachaResults(']:
    swift += declaration(auth, marker).replace('LimitedGachaEvent.now', 'testDate') + '\n'
swift += r'''
}
var checks = 0
func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    checks += 1
    precondition(condition(), message)
}
func date(_ value: String) -> Date { ISO8601DateFormatter().date(from: value)! }
let calendar = LimitedGachaEvent.calendar
let schedules: [(LimitedGachaEvent, Int, Int, Int, Int)] = [
    (.setsubun, 1, 18, 2, 8), (.sakura, 4, 1, 4, 22),
    (.rainySeason, 6, 8, 6, 29), (.tanabata, 7, 7, 7, 28),
    (.summerFestival, 8, 3, 8, 24), (.halloween, 10, 11, 11, 1),
    (.christmas, 12, 8, 12, 29)
]
// Explicit boundaries, including next year's recurrence and centuries with different leap rules.
for year in [2024, 2026, 2027, 2028, 2032, 2100] {
    for (event, sm, sd, em, ed) in schedules {
        let start = calendar.date(from: DateComponents(year: year, month: sm, day: sd))!
        let end = calendar.date(from: DateComponents(year: year, month: em, day: ed))!
        check(!event.isActive(at: start.addingTimeInterval(-1)), "Opened before JST midnight")
        check(event.isActive(at: start), "Not open at start")
        check(event.isActive(at: end.addingTimeInterval(-0.001)), "Closed before final instant")
        check(!event.isActive(at: end), "End must be exclusive")
        check(event.interval(containingYearOrMonthOf: start).end == end, "Wrong seasonal end")
        check(end.timeIntervalSince(start) == 21 * 86400, "Seasonal event must last three weeks")
    }
    for month in 1...12 {
        let first = calendar.date(from: DateComponents(year: year, month: month, day: 1))!
        let days = calendar.range(of: .day, in: .month, for: first)!.count
        let event = LimitedGachaEvent.divineFestival
        let interval = event.interval(containingYearOrMonthOf: first)
        if [1, 2, 4, 6, 7, 10, 12].contains(month) {
            check(interval.duration == 0, "Paused month must not have a festival interval")
            check(event.periodText(at: first) == "今月は開催しません", "Paused period must not display reversed dates")
            for day in 1...days {
                let instant = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
                check(!event.isActive(at: instant), "Festival must stay paused throughout the month")
                check(event.interval(containingYearOrMonthOf: instant) == interval, "Paused interval must stay consistent")
            }
            continue
        }
        let startDay: Int
        let lastDay: Int
        switch month {
        case 8: (startDay, lastDay) = (24, 31)
        default: (startDay, lastDay) = (days - 13, days)
        }
        let start = calendar.date(from: DateComponents(year: year, month: month, day: startDay))!
        let end = calendar.date(byAdding: .day, value: lastDay, to: first)!
        check(interval.start == start && interval.end == end, "Wrong monthly festival period")
        check(startDay >= 15, "Festival must not move to the beginning of a month")
        check(event.isActive(at: start), "Festival must open at JST midnight")
        check(event.isActive(at: end.addingTimeInterval(-0.001)), "Festival must include its final instant")
        if start > first {
            check(!event.isActive(at: start.addingTimeInterval(-1)), "Festival opens early")
        }
        if calendar.component(.month, from: end) == month {
            check(!event.isActive(at: end), "Festival must close at the end of its period")
        }
        for day in 1...days {
            let instant = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
            check(event.isActive(at: instant) == (start <= instant && instant < end), "Festival must run only on the scheduled days")
            check(event.interval(containingYearOrMonthOf: instant) == interval, "Displayed festival period must stay consistent throughout the month")
        }
    }
}
check(LimitedGachaEvent.active(at: date("2026-10-30T18:00:00+09:00")) == [.halloween], "Halloween must replace the festival")
check(LimitedGachaEvent.active(at: date("2026-01-30T18:00:00+09:00")) == [.setsubun], "Setsubun must replace the festival")
check(LimitedGachaEvent.active(at: date("2026-06-30T18:00:00+09:00")).isEmpty, "June must not reopen the festival after the rainy season")
check(LimitedGachaEvent.active(at: date("2026-01-04T00:00:00+09:00")).isEmpty, "January festival is paused")
check(LimitedGachaEvent.active(at: date("2026-02-20T00:00:00+09:00")).isEmpty, "February festival is paused")
check(LimitedGachaEvent.active(at: date("2026-04-25T00:00:00+09:00")).isEmpty, "April festival is paused")
check(LimitedGachaEvent.active(at: date("2026-10-10T23:59:59+09:00")).isEmpty, "October festival is paused")
check(LimitedGachaEvent.active(at: date("2026-12-07T23:59:59+09:00")).isEmpty, "December festival is paused")
check(LimitedGachaEvent.active(at: date("2026-12-08T00:00:00+09:00")) == [.christmas], "Christmas must open on its existing date")
check(LimitedGachaEvent.active(at: date("2026-06-08T00:00:00+09:00")) == [.rainySeason], "Rainy season must open on June 8")
check(LimitedGachaEvent.active(at: date("2026-07-07T00:00:00+09:00")) == [.tanabata], "Tanabata must open on July 7")
check(LimitedGachaEvent.active(at: date("2026-12-29T00:00:00+09:00")).isEmpty, "Festival must not reopen after Christmas")
check(LimitedGachaEvent.divineFestival.periodText(at: date("2026-09-01T00:00:00+09:00")) == "9月17日〜9月30日 23:59（日本時間）", "Displayed festival period must match the approved schedule")
for year in [2026, 2028] {
    for month in 1...12 {
        let boundary = calendar.date(from: DateComponents(year: year, month: month, day: 1))!
        check(!LimitedGachaEvent.divineFestival.isActive(at: boundary), "Festival must not reopen at a month boundary")
    }
    var day = calendar.date(from: DateComponents(year: year, month: 1, day: 1))!
    while calendar.component(.year, from: day) == year {
        let events = LimitedGachaEvent.active(at: day)
        check(events.count <= 1, "Only one event can appear on any day")
        if let seasonal = schedules.first(where: { $0.0.isActive(at: day) })?.0 {
            check(events == [seasonal], "Seasonal event must be the only active event")
        }
        day = calendar.date(byAdding: .day, value: 1, to: day)!
    }
}
check(LimitedGachaEvent.active(at: date("2026-03-10T18:00:00+09:00")).isEmpty, "Off-season must have no event cards")
check(LimitedGachaEvent.halloween.isActive(at: date("2026-10-10T15:00:00Z")), "Must use JST instead of device timezone")
check(LimitedGachaEvent.setsubun.periodText(at: date("2027-01-25T00:00:00+09:00")).contains("2月7日"), "Period must show final included date")

var catalogs: [[String: String]] = []
let newEvents: Set<LimitedGachaEvent> = [.rainySeason, .tanabata]
let existingCostumeBases = Set(LimitedGachaEvent.allCases.filter { !newEvents.contains($0) }
    .flatMap(\.companions).compactMap(\.baseCompanionName)).subtracting(["ライム"])
let newCostumeBases = newEvents.flatMap { event in
    event.companions.compactMap(\.baseCompanionName).filter { $0 != "ライム" }
}
check(newCostumeBases.count == 10 && Set(newCostumeBases).count == 10,
      "New events must share only Lime among their costume bases")
check(existingCostumeBases.isDisjoint(with: newCostumeBases),
      "New events must prioritize companions without existing seasonal costumes")
let permanentSources: [GachaMode] = [.normal, .rare, .meka, .god, .guardian, .deepSea]
let permanentNames = permanentSources.map { mode in
    Set(GachaManager(mode: mode).catalogItems.map(\.name))
}
for event in LimitedGachaEvent.allCases {
    testDate = event.interval(containingYearOrMonthOf: date("2026-05-30T00:00:00+09:00")).start
    let manager = GachaManager(event: event)
    let items = manager.catalogItems
    check(items.count == (event == .divineFestival ? 15 : 13), "Approved catalog count changed")
    check(Set(items.map(\.name)).count == items.count, "Duplicate companion in catalog")
    check(items.reduce(0) { $0 + $1.probability } == 10000, "Weights must total 10000")
    check(items.allSatisfy { $0.attack > 0 && $0.health > 0 && $0.probability > 0 }, "Invalid companion stats")
    if event == .divineFestival {
        check(event.companions.allSatisfy(\.isOriginal), "Festival must contain only original companions")
        check(event.companions.allSatisfy { companion in
            permanentNames.allSatisfy { !$0.contains(companion.name) }
        }, "Festival must not reuse a permanent companion")
    } else if event != .halloween {
        let costumes = event.companions.filter { !$0.isOriginal }
        let originals = event.companions.filter(\.isOriginal)
        let sources = Set(costumes.compactMap(\.baseCompanionName))
        check(costumes.count == 6 && originals.count == 7, "Seasonal costume/original balance must be 6/7")
        check(costumes.contains { $0.baseCompanionName == "ライム" }, "Every future seasonal event must include Lime")
        for (mode, names) in zip(permanentSources, permanentNames) {
            check(!sources.isDisjoint(with: names), "Event must include a source from \(mode)")
        }
        check(originals.allSatisfy { companion in
            permanentNames.allSatisfy { !$0.contains(companion.name) }
        }, "Original seasonal companions must have unique names")
    }
    check(manager.gachaCost == (event == .divineFestival ? 2000 : 1000), "Wrong initial cost")
    let legend = items.filter { $0.rarity == .godLegendRare }.reduce(0) { $0 + $1.probability }
    let highest = items.filter { $0.rarity == .godMythicRare }.reduce(0) { $0 + $1.probability }
    check(legend == 30 && highest == 10, "Legend/highest totals must be 0.3%/0.1%")
    if event == .divineFestival {
        check(items.filter { $0.rarity == .godSuperRare }.count == 8, "Festival SR count")
        check(items.filter { $0.rarity == .godUltraRare }.count == 4, "Festival UR count")
        check(!items.contains { $0.rarity == .godRare }, "Festival must guarantee SR or better")
    } else {
        check(items.filter { $0.rarity == .godRare }.count == 4, "Seasonal R count")
        check(items.filter { $0.rarity == .godSuperRare }.count == 4, "Seasonal SR count")
        check(items.filter { $0.rarity == .godUltraRare }.count == 2, "Seasonal UR count")
    }
    // Exercise all 10000 legal entropy values before and after shuffling the real catalog.
    for pass in 0..<2 {
        if pass == 1 { manager.shuffleItems() }
        var counts: [String: Int] = [:]
        for value in 0..<10000 {
            roll = value
            guard let item = manager.drawGacha() else { fatalError("Active event returned no result") }
            counts[item.name, default: 0] += 1
        }
        for item in items { check(counts[item.name] == item.probability, "Wrong weighted rate for \(item.name)") }
    }
    roll = 0
    check(manager.drawFive().count == 5, "Active five-draw must contain five companions")
    testDate = event.interval(containingYearOrMonthOf: testDate).end
    check(manager.drawGacha() == nil, "Expired single draw must be blocked")
    check(manager.drawFive().isEmpty, "Expired batch and retry must be blocked")
    check(event.companions.allSatisfy { LimitedGachaEvent.companionByName[$0.name] != nil }, "Expired companions must stay registered")
    catalogs += event.companions.map { ["name": $0.name, "image": $0.placeholderImageName] }
}
// Seasonal high-rarity companions slightly exceed the corresponding Deep Sea slots.
let deepSeaItems = GachaManager(mode: .deepSea).catalogItems
let seasonalItems = LimitedGachaEvent.halloween.companions
let comparableTiers: [(LimitedGachaTier, GachaRarity)] = [
    (.ultraRare, .deepSeaUltraRare),
    (.legendRare, .deepSeaLegendRare),
    (.highest, .deepSeaUltimateRare)
]
for (seasonalTier, deepSeaRarity) in comparableTiers {
    let seasonalSlots = seasonalItems.filter { $0.tier == seasonalTier }
    let deepSeaSlots = deepSeaItems.filter { $0.rarity == deepSeaRarity }
    check(seasonalSlots.count == deepSeaSlots.count, "High-rarity comparison slot count changed")
    for (seasonal, deepSea) in zip(seasonalSlots, deepSeaSlots) {
        check(seasonal.attack > deepSea.attack && seasonal.health > deepSea.health,
              "Seasonal high-rarity stats must exceed matching Deep Sea slot")
    }
}
// The monthly festival is above every seasonal companion of the same rarity.
let festivalItems = LimitedGachaEvent.divineFestival.companions
for tier in [LimitedGachaTier.superRare, .ultraRare, .legendRare, .highest] {
    let seasonalSlots = seasonalItems.filter { $0.tier == tier }
    let festivalSlots = festivalItems.filter { $0.tier == tier }
    check(!seasonalSlots.isEmpty && !festivalSlots.isEmpty, "Festival comparison tier is empty")
    check(festivalSlots.map(\.attack).min()! > seasonalSlots.map(\.attack).max()!,
          "Festival attack must exceed every seasonal companion in the same tier")
    check(festivalSlots.map(\.health).min()! > seasonalSlots.map(\.health).max()!,
          "Festival HP must exceed every seasonal companion in the same tier")
}
check(Set(LimitedGachaEvent.allCases.flatMap(\.companions).map(\.name)).count == 106,
      "Limited companion names must stay unique across events")
for mode in [GachaMode.rare, .meka, .god, .guardian, .deepSea] {
    let items = GachaManager(mode: mode).catalogItems
    let total = items.reduce(0) { $0 + $1.probability }
    let legend = items.filter { $0.rarity.rawValue.lowercased().contains("legend") }.reduce(0) { $0 + $1.probability }
    let highest = items.filter { $0.rarity.rawValue.lowercased().contains("mythic") || $0.rarity.rawValue.lowercased().contains("ultimate") }.reduce(0) { $0 + $1.probability }
    check(0.003 < Double(legend) / Double(total), "Limited legend total must be lower than permanent")
    if highest > 0 { check(0.001 < Double(highest) / Double(total), "Limited highest total must be lower than permanent") }
    check(0.004 < Double(legend + highest) / Double(total), "Limited top-tier total must be lower")
}

let auth = AuthManager()
func commit(event: LimitedGachaEvent, count: Int) -> Bool {
    var result: Bool?
    let companion = event.companions[0]
    let avatar = Avatar(name: companion.name, attack: companion.attack, health: companion.health, usedFlag: 0, count: 1)
    let avatars = Array(repeating: avatar, count: count)
    auth.commitGachaResults(avatars: avatars, coinCost: event.coinCost * count, limitedEvent: event) { result = $0 }
    while result == nil { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.001)) }
    return result!
}
for event in [LimitedGachaEvent.halloween, .rainySeason, .tanabata, .divineFestival] {
    let end = event.interval(containingYearOrMonthOf: date("2026-05-15T00:00:00+09:00")).end
    let beforeEnd = end.addingTimeInterval(-1)
    let companion = event.companions[0]
    for count in [1, 5] {
        for expiryStage in ["before", "read", "retry", "none", "failure"] {
            Database.shared.data = ["userMoney": 10000, "avatars": ["old": ["name": companion.name, "count": 2, "usedFlag": 1]]]
            Database.shared.beforeRead = nil
            Database.shared.beforeRetry = nil
            Database.shared.fail = expiryStage == "failure"
            testDate = expiryStage == "before" ? end : beforeEnd
            if expiryStage == "read" { Database.shared.beforeRead = { testDate = end } }
            if expiryStage == "retry" { Database.shared.beforeRetry = { testDate = end } }
            let before = NSDictionary(dictionary: Database.shared.data)
            let result = commit(event: event, count: count)
            if expiryStage == "none" {
                check(result, "Active draw should commit")
                check(Database.shared.data["userMoney"] as! Int == 10000 - event.coinCost * count, "Charge exactly once")
                let inventory = Database.shared.data["avatars"] as! [String: [String: Any]]
                check(inventory.count == 1 && inventory["old"]!["count"] as! Int == 2 + count, "Merge duplicates once after retry")
                check(inventory["old"]!["usedFlag"] as! Int == 1, "Keep equipped companion")
            } else {
                check(!result, "Expired/failed commit must fail")
                check(before.isEqual(to: Database.shared.data), "Aborted draw must preserve coins and companions")
            }
        }
    }
}
// A festival lobby left open during seasonal priority cannot debit coins or award companions.
for pausedDate in ["2026-01-04", "2026-02-20", "2026-04-25", "2026-06-01", "2026-06-20", "2026-06-30",
                   "2026-07-01", "2026-07-20", "2026-07-31", "2026-10-05", "2026-10-30", "2026-12-05"] {
for count in [1, 5] {
    testDate = date(pausedDate + "T12:00:00+09:00")
    let festival = LimitedGachaEvent.divineFestival
    let manager = GachaManager(event: festival)
    check(manager.drawGacha() == nil && manager.drawFive().isEmpty, "Suppressed festival draws must be blocked")
    Database.shared.data = ["userMoney": 10000]
    Database.shared.beforeRead = nil
    Database.shared.beforeRetry = nil
    Database.shared.fail = false
    let before = NSDictionary(dictionary: Database.shared.data)
    let companion = festival.companions[0]
    let avatar = Avatar(name: companion.name, attack: companion.attack, health: companion.health, usedFlag: 0, count: 1)
    var committed: Bool?
    auth.commitGachaResults(avatars: Array(repeating: avatar, count: count), coinCost: festival.coinCost * count,
                            limitedEvent: festival) { committed = $0 }
    while committed == nil { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.001)) }
    check(committed == false && before.isEqual(to: Database.shared.data), "Suppressed festival commit must preserve balance and inventory")
    committed = nil
    auth.commitGachaResult(avatar: avatar, coinCost: festival.coinCost, limitedEvent: festival) { committed = $0 }
    while committed == nil { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.001)) }
    check(committed == false && before.isEqual(to: Database.shared.data), "Paused single commit must preserve balance and inventory")
}
}
let artworkSuite = "LimitedGachaArtworkTests.\(UUID().uuidString)"
let artworkDefaults = UserDefaults(suiteName: artworkSuite)!
defer { artworkDefaults.removePersistentDomain(forName: artworkSuite) }
for event in LimitedGachaEvent.allCases {
    let artworkCount = event == .divineFestival ? 6 : 3
    check(event.cardImageNames.count == artworkCount && Set(event.cardImageNames).count == artworkCount,
          "Divine festival needs six distinct artworks; seasonal events keep three")
    var previous: String?
    for _ in 0..<100 {
        // 新しいdefaultsインスタンスでも保存した前回値を参照する。
        let reopenedDefaults = UserDefaults(suiteName: artworkSuite)!
        let selected = LimitedGachaArtworkRotation.next(for: event, defaults: reopenedDefaults)
        check(event.cardImageNames.contains(selected), "Artwork must belong to the active event")
        check(selected != previous, "Reopening must not repeat the previous artwork")
        previous = selected
    }
}
print("LimitedGacha: \(checks) production schedule, probability, transaction and artwork checks passed")
let data = try JSONSerialization.data(withJSONObject: catalogs, options: [.sortedKeys])
print(String(data: data, encoding: .utf8)!)
'''

with tempfile.TemporaryDirectory(prefix='limited-gacha-tests-') as directory:
    path = Path(directory) / 'main.swift'
    path.write_text(swift)
    binary = Path(directory) / 'tests'
    subprocess.run(['xcrun', 'swiftc', str(path), '-o', str(binary)], check=True)
    for timezone in ['UTC', 'America/Los_Angeles']:
        env = dict(os.environ, TZ=timezone)
        output = subprocess.check_output([str(binary)], env=env, text=True)
        lines = output.splitlines()
        print(f'{timezone}: {lines[0]}')
    companions = json.loads(lines[-1])

assets = {unicodedata.normalize('NFC', path.stem) for path in (ROOT / 'Assets.xcassets').rglob('*.imageset')}
for companion in companions:
    assert companion['image'] == 'questionmark.circle.fill' or unicodedata.normalize('NFC', companion['image']) in assets, f"Missing placeholder for {companion['name']}"
print(f'LimitedGacha: all {len(companions)} entries have an image or an original-character symbol')
for event in ['setsubun', 'sakura', 'rainySeason', 'tanabata', 'summerFestival', 'halloween', 'christmas', 'divineFestival']:
    suffixes = ['', '-2', '-3', '-4', '-5', '-6'] if event == 'divineFestival' else ['', '-2', '-3']
    artwork_bytes = []
    for suffix in suffixes:
        name = f'limited-card-{event}{suffix}'
        assert name in assets, f'Missing event artwork: {name}'
        path = ROOT / 'Assets.xcassets/SeasonalBanners' / f'{name}.imageset'
        data = json.loads((path / 'Contents.json').read_text())
        image = path / data['images'][0]['filename']
        assert image.is_file(), f'Missing image file: {name}'
        artwork_bytes.append(image.read_bytes())
    assert len(set(artwork_bytes)) == len(suffixes), f'Duplicate event artwork: {event}'
print('LimitedGacha: all 27 event artworks exist and each event has distinct images')

# New companions must ship their own usable transparent artwork, including originals.
import re
import struct
import zlib
source = (ROOT / 'Gacha/LimitedGachaEvent.swift').read_text().split('    var companions:')[1]
for event in ['rainySeason', 'tanabata']:
    block = source.split('        case .' + event + ':')[1].split('        case .')[0]
    names = re.findall(r'\("([^\"]+)", (?:nil|"[^\"]+")\)', block)
    assert len(names) == 13
    for name in names:
        folder = ROOT / 'Assets.xcassets/SeasonalLimited' / (name + '.imageset')
        data = json.loads((folder / 'Contents.json').read_text())
        path = folder / data['images'][0]['filename']
        png = path.read_bytes()
        assert png[:8] == b'\x89PNG\r\n\x1a\n', name
        width, height, depth, color, compression, filtering, interlace = struct.unpack('>IIBBBBB', png[16:29])
        assert width >= 400 and height >= 400 and depth == 8 and color == 6 and interlace == 0, name
        chunks, offset = [], 8
        while offset < len(png):
            length = struct.unpack('>I', png[offset:offset + 4])[0]
            if png[offset + 4:offset + 8] == b'IDAT':
                chunks.append(png[offset + 8:offset + 8 + length])
            offset += length + 12
        first = zlib.decompressobj().decompress(b''.join(chunks), width * 4 + 1)
        mode, row = first[0], bytearray(first[1:])
        assert mode in range(5), name
        for index in range(len(row)):
            left = row[index - 4] if index >= 4 else 0
            # On the first row Up is zero and Paeth reduces to Sub.
            if mode in (1, 4):
                row[index] = (row[index] + left) & 255
            elif mode == 3:
                row[index] = (row[index] + left // 2) & 255
        assert min(row[3::4]) == 0, f'Missing transparent margin: {name}'
print('LimitedGacha: all 26 new companions have their own transparent artwork')
