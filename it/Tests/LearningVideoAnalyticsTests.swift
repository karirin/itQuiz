import Foundation

@main
struct LearningVideoAnalyticsTests {
    @MainActor static func main() {
        var now = 0.0
        var events: [(String, [String: Any])] = []
        let tracker = LearningVideoPlaybackAnalytics(clock: { now }, sink: { events.append(($0, $1)) })
        let item = LearningVideoItem(topicID: "dns", topicTitle: "DNS", clip:
            LearningVideoClip(file: "dns.mp4", title: nil, seconds: 100), isShort: false)
        func count(_ name: String) -> Int { events.filter { $0.0 == "learning_video_" + name }.count }
        func watched() -> Double {
            events.filter { $0.0 == "learning_video_engagement" }
                .reduce(0) { $0 + ($1.1["watch_seconds"] as! Double) }
        }
        tracker.open(item, entrySource: "home", source: "resume_card", resume: 10)
        now = 20 // Loading is not watching.
        tracker.sample(isPlaying: false, position: 10, duration: 100)
        assert(count("select") == 1 && count("start") == 0 && watched() == 0)
        tracker.sample(isPlaying: true, position: 10, duration: 100)
        now = 25
        tracker.sample(isPlaying: true, position: 15, duration: 100)
        now = 26 // Seeking to the end must not add 80 seconds of watching.
        tracker.sample(isPlaying: true, position: 95, duration: 100)
        tracker.suspend(reason: "background")
        tracker.suspend(reason: "background")
        assert(count("start") == 1 && count("complete") == 0 && watched() == 6)
        now = 1000 // Background, pause and buffering time are excluded.
        tracker.sample(isPlaying: false, position: .nan, duration: .nan)
        tracker.sample(isPlaying: true, position: 95, duration: 100)
        now = 1016
        tracker.sample(isPlaying: true, position: 99, duration: 100)
        assert(count("engagement") == 2 && watched() == 22)
        now = 1017
        tracker.complete()
        tracker.complete()
        assert(count("complete") == 1 && watched() == 23)
        let firstSession = events[0].1["video_session_id"] as! String
        tracker.sample(isPlaying: false, position: 100, duration: 100)
        now = 2000
        tracker.sample(isPlaying: true, position: 0, duration: 100) // Native replay.
        assert(count("select") == 2 && count("start") == 2)
        assert(events.last!.1["video_session_id"] as! String != firstSession)
        now = 2003
        tracker.finish(reason: "close")
        tracker.finish(reason: "close")
        assert(watched() == 26 && count("end") == 1)

        tracker.open(item, entrySource: "learning_mode", source: "topic_main", resume: 0)
        tracker.fail(stage: "load")
        tracker.fail(stage: "playback")
        assert(count("error") == 1 && count("start") == 2)
        tracker.open(item, entrySource: "learning_mode", source: "retry", resume: 0)
        tracker.sample(isPlaying: true, position: 0, duration: 100)
        now += 2
        let short = LearningVideoItem(topicID: "dns", topicTitle: "DNS", clip:
            LearningVideoClip(file: "dns_short1.mp4", title: "要点", seconds: 30), isShort: true)
        tracker.open(short, entrySource: "learning_mode", source: "short_navigation", resume: 0)
        tracker.sample(isPlaying: true, position: 0, duration: 30)
        now += 4
        tracker.sample(isPlaying: false, position: 4, duration: 30)
        now += 100
        tracker.finish(reason: "close")
        assert(watched() == 32 && count("start") == 4 && count("complete") == 1)
        assert(events.last!.1["video_id"] as! String == "dns_short1.mp4")
        assert(events.last!.1["video_type"] as! String == "short")
        assert(events.last!.1["entry_source"] as! String == "learning_mode")
        let ap = LearningVideoItem(topicID: "ap_amdahl", topicTitle: "アムダールの法則", clip:
            LearningVideoClip(file: "ap_amdahl.mp4", title: nil, seconds: 84.9), isShort: false)
        tracker.open(ap, entrySource: "home", source: "topic_main", resume: 0)
        tracker.sample(isPlaying: true, position: 0, duration: 84.9)
        assert(events.last!.0 == "learning_video_start")
        assert(events.last!.1["video_id"] as? String == ap.id && events.last!.1["topic_id"] as? String == ap.topicID)
        assert(events.last!.1["entry_source"] as? String == "home")
        // ITストラテジスト(st_)も同じイベントに topic_id 付きで記録される
        let st = LearningVideoItem(topicID: "st_sla", topicTitle: "SLAとサービスレベル管理", clip:
            LearningVideoClip(file: "st_sla_short3.mp4", title: "この問題わかる？", seconds: 30, access: "free"), isShort: true)
        assert(LearningVideoExam(identifier: st.id) == .strategy && LearningVideoExam(identifier: st.topicID) == .strategy)
        let stStart = events.count
        tracker.open(st, entrySource: "home", source: "topic_short", resume: 0)
        tracker.sample(isPlaying: true, position: 0, duration: 30)
        now += 30
        tracker.complete()
        tracker.finish(reason: "close")
        let stEvents = events[stStart...].filter { $0.1["topic_id"] as? String == "st_sla" }
        for name in ["learning_video_select", "learning_video_start", "learning_video_complete", "learning_video_end"] {
            assert(stEvents.contains { $0.0 == name && $0.1["video_id"] as? String == "st_sla_short3.mp4"
                && $0.1["video_type"] as? String == "short" }, name)
        }
        for (name, parameters) in events {
            assert(name.count <= 40 && parameters.count <= 25)
            assert(parameters["account_id"] == nil && parameters["url"] == nil)
            for value in parameters.values { if let number = value as? Double { assert(number.isFinite) } }
        }
        print("Learning video analytics passed: actual start, loading, pause, buffering, background, seek, interval deltas, completion, replay, retry, switch, duplicate cleanup and payload limits")
    }
}
