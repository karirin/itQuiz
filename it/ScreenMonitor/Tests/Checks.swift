import SwiftUI

@main
struct Checks {
    @MainActor static func main() async throws {
        _ = NSApplication.shared
        try await testPublisher()
        var screens = VisibleQuestScreens()
        let root = UUID(), quiz = UUID(), sheet = UUID(), paywall = UUID()
        screens.update(quiz, screen: .practice, depth: 2)
        screens.update(root, screen: .home, depth: 0)
        precondition(screens.current == .practice)
        screens.update(quiz, screen: .results, depth: 2)
        precondition(screens.current == .results)
        screens.update(sheet, screen: .video, depth: 3)
        screens.update(paywall, screen: .premium, depth: 3)
        screens.update(sheet, screen: .shorts, depth: 3)
        precondition(screens.current == .premium)
        screens.update(paywall, screen: nil, depth: 3)
        precondition(screens.current == .shorts)
        screens.update(sheet, screen: nil, depth: 3)
        precondition(screens.current == .results)
        screens.update(root, screen: .analysis, depth: 0)
        screens.update(quiz, screen: nil, depth: 2)
        precondition(screens.current == .analysis)
        screens.update(root, screen: nil, depth: 0)
        precondition(screens.current == nil)

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func decode(_ string: String) throws -> ActivitySnapshot {
            try ActivitySnapshot(data: Data(string.utf8), serverTime: now)
        }
        let empty = try decode("null")
        precondition(empty.total == 0 && empty.occupied == 0)
        precondition(empty.rows.count == QuestScreen.allCases.count)
        precondition(Set(empty.rows.map(\.id)).count == empty.rows.count)
        precondition(empty.rows.allSatisfy { NSImage(systemSymbolName: $0.icon, accessibilityDescription: nil) != nil })
        precondition((try? decode("{\"bad\":42}")) == nil)
        let sample = try decode("""
            {
              "a": {"one":{"screen":"home","at":1799999985000},"two":{"screen":"practice","at":1800000000020}},
              "b": {"one":{"screen":"practice","at":1799999940001}},
              "c": {"one":{"screen":"home","at":1799999940000}},
              "d": {"one":{"screen":"video","at":1800000000000}},
              "e": {"one":{"screen":"home","at":1800000001000}},
              "f": {"one":{"screen":"futureScreen","at":1799999999900}},
              "g": {"one":{"screen":"home","at":1799999999999},"two":{"screen":"practice","at":1799999999999}}
            }
            """)
        precondition(sample.total == 5 && sample.occupied == 3)
        precondition(sample.rows.first == ScreenRow(screen: .practice, count: 3))
        precondition(sample.matching(search: " 動画 ", occupiedOnly: true).map(\.screen) == [.video])
        precondition(sample.matching(search: "ホーム", occupiedOnly: true).isEmpty)
        precondition(sample.matching(search: "ホーム", occupiedOnly: false).count == 2)
        precondition(sample.matching(search: "", occupiedOnly: true).count == sample.occupied)
        precondition(sample.rows.contains(ScreenRow(screen: nil, count: 1)))
        print("PASS navigation, overlap, disconnect expiry, uniqueness, ties, filtering, unknown destinations and icons")
        let midnight = ISO8601DateFormatter().date(from: "2026-12-16T15:00:00Z")!
        let audience = Data("""
            {"startedAt":1794841200000,"days":{
                "2026-11-17":{"all":10,"home":10},
                "2026-11-18":{"all":1,"home":1},
                "2026-12-10":{"all":1,"home":2},
                "2026-12-11":{"all":2,"video":1},
                "2026-12-16":{"video":1},
                "2026-12-17":{"all":2,"home":2,"video":1}
            }}
            """.utf8)
        func summary(_ period: ActivityPeriod) throws -> ActivitySnapshot {
            try ActivitySnapshot(data: audience, serverTime: midnight, period: period)
        }
        let today = try summary(.today), week = try summary(.week), month = try summary(.month)
        precondition(today.total == 2 && today.occupied == 2 && today.rows.first?.count == 2)
        precondition(today.rows.reduce(0) { $0 + $1.count } > today.total)
        precondition(week.total == 4 && week.rows.first == ScreenRow(screen: .video, count: 3))
        precondition(month.total == 6 && month.rows.first == ScreenRow(screen: .home, count: 5))
        precondition(week.coverage.hasPrefix("12/11"))
        let waiting = try ActivitySnapshot(data: Data("null".utf8), serverTime: midnight, period: .week)
        precondition(waiting.total == 0 && waiting.occupied == 0)
        let first = Data("{\"startedAt\":\(Int(midnight.timeIntervalSince1970 * 1000))}".utf8)
        let partial = try ActivitySnapshot(data: first, serverTime: midnight, period: .month)
        precondition(partial.coverage.hasPrefix("12/17 00:00"))
        print("PASS JST midnight, today, rolling 7 and 30 days, partial coverage and overlapping screens")
        for screen in QuestScreen.allCases.filter(\.isBasics) {
            for number in 1...16 {
                let key = screen.rawValue + (screen.usesLessonNumber ? ":\(number)" : "")
                precondition(QuestDestination(courseKey: key)?.screen == screen)
            }
        }
        for invalid in ["home", "practice:1", "basicsQuestion", "basicsQuestion:0", "basicsBoss:17",
                        "basicsQuestion:01", "basicsQuestion:1:2", "basicsClear:free", "basicsAreas:1"] {
            precondition(QuestDestination(courseKey: invalid) == nil)
        }
        let liveCourse = try decode(#"{"a":{"one":{"screen":"basicsBoss:16","at":1800000000000}}}"#)
        precondition(liveCourse.screenCount(.basicsBoss) == 1)
        let modes = Data("""
          {"startedAt":1794841200000,
           "days":{"2026-12-16":{"all":1,"practice":2,"league":1,"basicsClear":1},
                   "2026-12-17":{"all":2,"learning":1,"practice":1,"leagueBattle":1,"leagueResult":1,"gacha":1}},
           "groups":{"2026-12-16":{"league":1,"basics":1,"lesson16":1,"cleared16":1},
                     "2026-12-17":{"league":1,"story":1,"dungeon":2,"basics":1,"lesson16":1,"questions":1}}}
          """.utf8)
        let modeReport = try ActivitySnapshot(data: modes, serverTime: midnight, period: .week, source: .modes)
        let modeCounts = Dictionary(uniqueKeysWithValues: modeReport.modeRows.map { ($0.id, $0.count) })
        precondition(modeCounts == ["学習モード": 1, "問題演習": 3, "ガチャ": 1, "ストーリーモード": 1,
                                    "リーグ戦": 2, "ダンジョン": 2, "基礎から学ぶ": 2])
        precondition(modeReport.groups["lesson16"] == 2 && modeReport.groups["cleared16"] == 1)
        let courseReport = try ActivitySnapshot(data: modes, serverTime: midnight, period: .today, source: .basics)
        precondition(courseReport.groups["lesson16"] == 1 && courseReport.groups["cleared16"] == nil)
        print("PASS modes, independent practice, course keys, live lessons and unique lesson counts")
        let report = Data("""
            {"rowCount":3, "totals":[{"dimensionValues":[{"value":"RESERVED_TOTAL"}],"metricValues":[{"value":"12"}]}],
             "rows":[{"dimensionValues":[{"value":"learning_video_start"}],"metricValues":[{"value":"8"}]},
                     {"dimensionValues":[{"value":"unrelated"}],"metricValues":[{"value":"12"}]},
                     {"dimensionValues":[{"value":"learning_video_library_open"}],"metricValues":[{"value":"9"}]}]}
            """.utf8)
        let analytics = try ActivitySnapshot(data: report, serverTime: midnight, period: .week, source: .analytics)
        precondition(analytics.total == 12 && analytics.occupied == 2)
        precondition(analytics.rows.map(\.event) == [.videos, .playback])
        precondition(analytics.rows.map(\.count) == [9, 8])
        precondition(analytics.rows.first?.name == "動画一覧を開く")
        let emptyReport = try ActivitySnapshot(data: Data(#"{"kind":"analyticsData#runReport"}"#.utf8),
                                               serverTime: midnight, period: .today, source: .analytics)
        precondition(emptyReport.total == 0 && emptyReport.rows.isEmpty)
        precondition((try? ActivitySnapshot(data: Data("{}".utf8), serverTime: midnight, period: .today, source: .analytics)) == nil)
        let request = try AnalyticsReport.request(for: .month)
        let payload = String(decoding: request.httpBody!, as: UTF8.self)
        precondition(payload.contains("29daysAgo") && payload.contains("6109181726") && payload.contains("totalUsers"))
        precondition(UsageEvent.allCases.allSatisfy { NSImage(systemSymbolName: $0.label.icon, accessibilityDescription: nil) != nil })
        print("PASS Analytics total users, overlapping audiences, event filtering, ordering and 30-day iOS request")
        if CommandLine.arguments.contains("--live") {
            let client = PresenceClient()
            for period in [ActivityPeriod.today, .week, .month] {
                let data = try await client.snapshot(period: period, source: .analytics)
                print("PASS GA4 \(period.rawValue) • \(data.total) users • \(data.occupied) events")
                print(data.rows.map { "\($0.name) \($0.count)" })
            }
            for kind in [UsageSource.modes, .basics] {
                let data = try await client.snapshot(period: .week, source: kind)
                print("PASS \(kind.rawValue) • \(data.total) accounts • \(data.groups)")
            }
            for period in ActivityPeriod.allCases {
                let result = try await client.snapshot(period: period)
                print("PASS \(period.rawValue) • \(result.coverage) • \(result.total) users • \(result.occupied) screens")
                print(result.rows.filter { $0.count > 0 }.map { "\($0.name) \($0.count)" })
            }
        }
    }
}
