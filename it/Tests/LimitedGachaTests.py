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
        let startDay: Int
        let lastDay: Int
        switch month {
        case 1: (startDay, lastDay) = (4, 17)
        case 4: (startDay, lastDay) = (22, 30)
        case 8: (startDay, lastDay) = (24, 31)
        case 10: (startDay, lastDay) = (1, 10)
        case 12: (startDay, lastDay) = (1, 7)
        default: (startDay, lastDay) = (days - 13, days)
        }
        let start = calendar.date(from: DateComponents(year: year, month: month, day: startDay))!
        let end = calendar.date(byAdding: .day, value: lastDay, to: first)!
        let event = LimitedGachaEvent.divineFestival
        let interval = event.interval(containingYearOrMonthOf: first)
        check(interval.start == start && interval.end == end, "Wrong monthly festival period")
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
check(LimitedGachaEvent.active(at: date("2026-06-30T18:00:00+09:00")) == [.divineFestival], "Festival must run in months without a seasonal overlap")
check(LimitedGachaEvent.active(at: date("2026-01-04T00:00:00+09:00")) == [.divineFestival], "January festival must run before Setsubun")
check(LimitedGachaEvent.active(at: date("2026-10-10T23:59:59+09:00")) == [.divineFestival], "October festival must run before Halloween")
check(LimitedGachaEvent.active(at: date("2026-12-07T23:59:59+09:00")) == [.divineFestival], "December festival must run before Christmas")
check(LimitedGachaEvent.active(at: date("2026-12-08T00:00:00+09:00")) == [.christmas], "Christmas must immediately follow the festival")
check(LimitedGachaEvent.active(at: date("2026-12-29T00:00:00+09:00")).isEmpty, "Festival must not reopen after Christmas")
check(LimitedGachaEvent.divineFestival.periodText(at: date("2026-10-01T00:00:00+09:00")) == "10月1日〜10月10日 23:59（日本時間）", "Displayed festival period must match the shortened October schedule")
for year in [2026, 2028] {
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
let permanentSources: [GachaMode] = [.normal, .rare, .meka, .god, .guardian, .deepSea]
let permanentNames = permanentSources.map { mode in
    Set(GachaManager(mode: mode).catalogItems.map(\.name))
}
for event in LimitedGachaEvent.allCases {
    testDate = event.interval(containingYearOrMonthOf: date("2026-06-30T00:00:00+09:00")).start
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
check(Set(LimitedGachaEvent.allCases.flatMap(\.companions).map(\.name)).count == 80,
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
for event in [LimitedGachaEvent.halloween, .divineFestival] {
    let end = event.interval(containingYearOrMonthOf: date("2026-10-15T00:00:00+09:00")).end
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
for count in [1, 5] {
    testDate = date("2026-10-30T12:00:00+09:00")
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
}
let artworkSuite = "LimitedGachaArtworkTests.\(UUID().uuidString)"
let artworkDefaults = UserDefaults(suiteName: artworkSuite)!
defer { artworkDefaults.removePersistentDomain(forName: artworkSuite) }
for event in LimitedGachaEvent.allCases {
    check(Set(event.cardImageNames).count == 3, "Each event needs three distinct artworks")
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
for event in ['setsubun', 'sakura', 'summerFestival', 'halloween', 'christmas', 'divineFestival']:
    for suffix in ['', '-2', '-3']:
        name = f'limited-card-{event}{suffix}'
        assert name in assets, f'Missing event artwork: {name}'
        path = ROOT / 'Assets.xcassets/SeasonalBanners' / f'{name}.imageset'
        data = json.loads((path / 'Contents.json').read_text())
        assert (path / data['images'][0]['filename']).is_file(), f'Missing image file: {name}'
print('LimitedGacha: all 18 event artworks exist')
