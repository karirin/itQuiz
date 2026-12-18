import Foundation
#if canImport(FirebaseAnalytics)
import FirebaseAnalytics
import FirebaseCore
#endif

/// Event payloads contain catalog metadata only: no account IDs, search text or URLs.
enum LearningVideoAnalytics {
    static func log(_ name: String, _ parameters: [String: Any]) {
#if canImport(FirebaseAnalytics)
        guard FirebaseApp.app() != nil,
              !ProcessInfo.processInfo.arguments.contains("-LearningVideoPreview") else { return }
        Analytics.logEvent(name, parameters: parameters.mapValues { value in
            if let string = value as? String { return String(string.prefix(100)) }
            return value
        })
#endif
    }
}

/// One attempt per open/retry/replay. Only AVPlayer's actual playing intervals
/// accrue monotonic wall time. Engagement events contain disjoint deltas.
@MainActor
final class LearningVideoPlaybackAnalytics {
    typealias Sink = (String, [String: Any]) -> Void
    private let clock: () -> Double
    private let sink: Sink
    private var context: [String: Any] = [:]
    private var lastTime: Double?
    private var playing = false
    private var started = false
    private var completed = false
    private var failed = false
    private var pendingSeconds = 0.0
    private var totalSeconds = 0.0
    private var position = 0.0
    private var duration = 1.0

    init(clock: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime },
         sink: @escaping Sink = LearningVideoAnalytics.log) {
        self.clock = clock
        self.sink = sink
    }

    func open(_ item: LearningVideoItem, entrySource: String, source: String, resume: Double) {
        finish(reason: "switch")
        context = ["video_id": item.id, "topic_id": item.topicID,
                   "video_title": item.title, "video_type": item.isShort ? "short" : "main",
                   "entry_source": entrySource, "play_source": source,
                   "video_session_id": UUID().uuidString,
                   "resume_seconds": resume.isFinite ? max(0, resume) : 0]
        duration = item.clip.seconds
        position = resume
        lastTime = clock()
        playing = false; started = false; completed = false; failed = false
        pendingSeconds = 0; totalSeconds = 0
        emit("learning_video_select")
    }

    func sample(isPlaying: Bool, position: Double, duration: Double) {
        guard !context.isEmpty else { return }
        advance()
        if position.isFinite { self.position = max(0, position) }
        if duration.isFinite, duration > 0 { self.duration = duration }
        // Native AVKit controls can replay a completed clip without calling open().
        if completed, isPlaying {
            context["video_session_id"] = UUID().uuidString
            context["play_source"] = "replay"
            context["resume_seconds"] = self.position
            started = false; completed = false; failed = false
            pendingSeconds = 0; totalSeconds = 0
            emit("learning_video_select")
        }
        let wasPlaying = playing
        playing = isPlaying && !completed && !failed
        if playing, !started {
            started = true
            emit("learning_video_start")
        }
        if wasPlaying && !playing { flush(reason: "pause_or_buffer") }
        else if pendingSeconds >= 15 { flush(reason: "interval") }
    }

    func suspend(reason: String) {
        guard !context.isEmpty else { return }
        advance()
        playing = false
        flush(reason: reason)
    }

    func complete() {
        guard !context.isEmpty, started, !completed, !failed else { return }
        suspend(reason: "complete")
        completed = true
        position = duration
        emit("learning_video_complete")
    }

    func fail(stage: String) {
        guard !context.isEmpty, !failed else { return }
        suspend(reason: "error")
        failed = true
        emit("learning_video_error", extra: ["error_stage": stage])
    }

    func finish(reason: String) {
        guard !context.isEmpty else { return }
        suspend(reason: reason)
        emit("learning_video_end", extra: ["end_reason": reason, "did_start": started ? 1 : 0,
                                           "did_complete": completed ? 1 : 0])
        context = [:]
        lastTime = nil
    }

    private func advance() {
        let now = clock()
        if playing, let lastTime {
            let delta = max(0, now - lastTime)
            pendingSeconds += delta
            totalSeconds += delta
        }
        lastTime = now
    }

    private func flush(reason: String) {
        guard pendingSeconds > 0 else { return }
        emit("learning_video_engagement", extra: ["watch_seconds": pendingSeconds, "end_reason": reason])
        pendingSeconds = 0
    }

    private func emit(_ name: String, extra: [String: Any] = [:]) {
        var parameters = context
        parameters["position_seconds"] = position
        parameters["duration_seconds"] = duration
        parameters["total_watch_seconds"] = totalSeconds
        parameters["progress_percent"] = min(100, max(0, position / duration * 100))
        parameters.merge(extra) { _, new in new }
        sink(name, parameters)
    }
}
