import Foundation

@main
struct LimeStreakTests {
    static func main() throws {
        let formatter = ISO8601DateFormatter()
        func date(_ value: String) -> Date { formatter.date(from: value)! }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let now = date("2026-12-06T13:00:00Z")
        var snapshot = LimeStreakSnapshot(ownerID: "first", count: 7,
            lastClaimAt: date("2026-12-05T03:00:00Z"), costume: .wizard, updatedAt: now)
        assert(snapshot.presentation(at: date("2026-12-06T12:59:59Z"), calendar: calendar).phase == .evening)
        assert(snapshot.presentation(at: now, calendar: calendar).phase == .night)
        assert(snapshot.presentation(at: date("2026-12-06T14:45:00Z"), calendar: calendar).phase == .urgent)
        assert(snapshot.presentation(at: date("2026-12-06T15:00:00Z"), calendar: calendar).phase == .expired)
        assert(snapshot.presentation(at: date("2026-12-06T15:00:00Z"), calendar: calendar).count == 0)

        snapshot.count = 8; snapshot.lastClaimAt = now
        assert(snapshot.presentation(at: now, calendar: calendar).phase == .done)
        assert(snapshot.presentation(at: date("2026-12-06T15:00:00Z"), calendar: calendar).phase == .evening)
        assert(snapshot.presentation(at: date("2026-12-06T15:00:00Z"), calendar: calendar).count == 8)
        snapshot.count = 999
        assert(snapshot.presentation(at: now, calendar: calendar).count == 500)
        assert(snapshot.presentation(at: now, calendar: calendar).nextCount == 500)
        snapshot.lastClaimAt = date("2026-12-05T03:00:00Z")
        assert(!snapshot.presentation(at: now, calendar: calendar).nudge.contains("501"))
        snapshot.lastClaimAt = now.addingTimeInterval(3600)
        assert(snapshot.presentation(at: now, calendar: calendar).count == 0)
        snapshot.lastClaimAt = nil
        assert(snapshot.presentation(at: now, calendar: calendar).count == 0)
        snapshot.ownerID = nil
        assert(snapshot.presentation(at: now, calendar: calendar).phase == .unavailable)
        snapshot.ownerID = ""
        assert(snapshot.presentation(at: now, calendar: calendar).phase == .unavailable)

        let timeline = snapshot.timelineDates(from: now, calendar: calendar)
        for expected in ["2026-12-06T14:45:00Z", "2026-12-06T15:00:00Z", "2026-12-07T13:00:00Z"] {
            assert(timeline.contains(date(expected)))
        }
        assert(timeline == timeline.sorted())
        assert(Set(timeline).count == timeline.count)

        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let spring = date("2026-03-08T07:00:00Z")
        assert(snapshot.presentation(at: spring, calendar: calendar).deadline == date("2026-03-09T04:00:00Z"))
        let autumn = date("2026-11-01T07:00:00Z")
        assert(snapshot.presentation(at: autumn, calendar: calendar).deadline == date("2026-11-02T05:00:00Z"))

        let suite = "LimeStreakTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        snapshot.ownerID = "first"; snapshot.count = 30; snapshot.costume = .ninja; snapshot.lastClaimAt = now
        LimeStreakStorage.save(snapshot, to: defaults)
        assert(LimeStreakStorage.load(from: defaults) == snapshot)
        LimeStreakStorage.clear(from: defaults)
        assert(LimeStreakStorage.load(from: defaults).ownerID == nil)
        assert(LimeStreakStorage.load(from: defaults).count == 0)
        assert(LimeCostume.allCases.count == 20)
        for costume in LimeCostume.allCases {
            assert(Set([LimeStreakPhase.evening, .night, .urgent, .done].map { costume.artwork(for: $0) }).count == 4)
        }
        print("Passed: calendar boundaries, confirmed counts, 500-day cap, DST, timelines, storage isolation and 80 pose names.")
    }
}
