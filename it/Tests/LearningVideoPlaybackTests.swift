import Foundation
import SwiftUI
import AVFoundation

// The script compiles the production playback model with a local video URL and
// a resolved free-account fixture. No account, network or analytics writes occur.
@MainActor final class AppState {
    static let shared = AppState()
    let hasResolvedSubscriptionState = true
    let isSubscribed = false
    func refreshSubscriptionState() async {}
}

enum LearningVideoAccess {
    static func fullVideoURL(for item: LearningVideoItem) async throws -> URL {
        throw LearningVideoError.membershipUnconfirmed
    }
}

enum LearningVideoDelivery {
    static var manifestURL: URL { URL(fileURLWithPath: CommandLine.arguments[1]) }
    static func manifestURL(for exam: LearningVideoExam) -> URL { manifestURL }
    static func url(for file: String) -> URL {
        URL(fileURLWithPath: CommandLine.arguments[1])
    }
}

@main enum LearningVideoPlaybackTests {
    @MainActor static func waitUntil(_ message: String, _ predicate: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(15)
        while !predicate(), Date() < deadline {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        precondition(predicate(), message)
    }

    @MainActor static func expectPaused(_ playback: LearningVideoPlayback, _ message: String) async throws {
        try await Task.sleep(nanoseconds: 250_000_000)
        precondition(playback.player.rate == 0, message)
    }

    @MainActor static func main() async throws {
        precondition(LearningVideoPreviewTransition.progress(position: 5, duration: 10) == 0)
        precondition(LearningVideoPreviewTransition.progress(position: 8, duration: 10) == 0)
        precondition(LearningVideoPreviewTransition.progress(position: 9, duration: 10) == 0.5)
        precondition(LearningVideoPreviewTransition.progress(position: 10, duration: 10) == 1)
        precondition(LearningVideoPreviewTransition.progress(position: 20, duration: 10) == 1)
        precondition(LearningVideoPreviewTransition.progress(position: 0.5, duration: 1) == 0.5)
        precondition(LearningVideoPreviewTransition.progress(position: .nan, duration: 10) == 0)
        precondition(LearningVideoPreviewTransition.progress(position: 5, duration: .infinity) == 0)
        precondition(LearningVideoPreviewTransition.progress(position: 9, duration: 10, fadeDuration: 0.35) == 0)
        precondition(LearningVideoPreviewTransition.progress(position: 10, duration: 10, fadeDuration: 0.35) == 1)
        print("PASS: preview fade is bounded, smooth and handles short or invalid durations")
        let suite = "learning-video-autoplay-tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let progress = LearningVideoProgressStore(accountID: "autoplay-test", defaults: defaults)
        let clip = LearningVideoClip(file: "autoplay.mp4", title: nil, seconds: 85, access: "free")
        let item = LearningVideoItem(topicID: "autoplay", topicTitle: "Autoplay", clip: clip, isShort: false)
        let preparation = LearningShortPreparation()
        let playback = LearningVideoPlayback(progress: progress, shortPreparation: preparation)
        playback.player.isMuted = true
        defer { playback.stop() }

        let short = LearningVideoItem(topicID: "short", topicTitle: "Short", clip: clip, isShort: true)
        let localURL = LearningVideoDelivery.url(for: short.id)
        preparation.prepare(short)
        try await Task.sleep(nanoseconds: 500_000_000)
        let prepared = preparation.take(for: short, url: localURL)
        precondition(prepared != nil, "A public short must be prepared before selection")
        precondition(prepared!.currentTime().seconds == 0, "Preparation must never advance playback")
        precondition(preparation.take(for: short, url: localURL) == nil, "Prepared items must have only one owner")
        preparation.prepare(short)
        precondition(preparation.take(for: short, url: URL(fileURLWithPath: "/different.mp4")) == nil,
                     "Preparation must match the exact delivery URL")
        let lockedShort = LearningVideoItem(topicID: "locked-short", topicTitle: "Locked",
            clip: LearningVideoClip(file: "locked-short.mp4", title: nil, seconds: 85, access: "premium"), isShort: true)
        preparation.prepare(lockedShort)
        precondition(preparation.take(for: short, url: localURL) == nil,
                     "Changing topic must discard the previous preparation")
        precondition(preparation.take(for: lockedShort, url: localURL) == nil,
                     "Premium shorts must never use public preparation")
        print("PASS: preparation is silent, bounded to one short and restricted to the exact public URL")

        preparation.prepare(short)
        let shortPlayback = LearningVideoPlayback(progress: progress, shortPreparation: preparation, initialItem: short)
        shortPlayback.player.isMuted = true
        defer { shortPlayback.stop() }
        precondition(shortPlayback.player.currentItem != nil,
                     "The prepared player must retain its original item instead of transferring it")
        precondition(preparation.take(for: short, url: localURL) == nil)
        shortPlayback.open(short)
        shortPlayback.presentationDidComplete()
        try await waitUntil("Prepared short must automatically start without another tap") {
            shortPlayback.player.timeControlStatus == .playing && shortPlayback.player.currentTime().seconds > 0.1
        }
        precondition(shortPlayback.player.currentItem?.preferredForwardBufferDuration == 0,
                     "Normal buffering must be restored after startup")
        precondition(shortPlayback.player.automaticallyWaitsToMinimizeStalling)
        shortPlayback.pause()
        shortPlayback.presentationDidComplete()
        try await expectPaused(shortPlayback, "Short preparation must not override an explicit pause")
        shortPlayback.open(lockedShort)
        try await waitUntil("The next premium short must keep its gate") { shortPlayback.showsPremiumGate }
        precondition(shortPlayback.player.currentItem == nil)
        shortPlayback.open(short)
        try await waitUntil("Switching back to a free short must autoplay") { shortPlayback.isPlaying }
        shortPlayback.stop()
        print("PASS: shorts autoplay, restore normal buffering, preserve pause and respect premium access")

        playback.updateScenePhase(.inactive)
        playback.open(item)
        try await waitUntil("Local video did not become ready") { playback.player.currentItem?.status == .readyToPlay }
        try await expectPaused(playback, "Inactive scenes must not play")
        playback.updateScenePhase(.active)
        try await waitUntil("Selection must automatically start after becoming active") {
            playback.player.timeControlStatus == .playing && playback.player.currentTime().seconds > 0.1
        }
        print("PASS: selection automatically starts when the scene becomes active")

        playback.presentationDidComplete()
        try await waitUntil("Playback observation did not become active") { playback.isPlaying }
        playback.player.pause() // AVKit's native pause button operates on AVPlayer.
        try await waitUntil("Native pause did not settle") { !playback.isPlaying }
        playback.presentationDidComplete()
        playback.updateScenePhase(.inactive)
        playback.updateScenePhase(.active)
        try await expectPaused(playback, "Native pause must survive presentation and scene changes")
        print("PASS: native player pause is preserved")

        playback.togglePlayback()
        try await waitUntil("Play did not resume after native pause") { playback.isPlaying }
        playback.isPresentingNativeFullscreen = true
        playback.player.pause()
        try await waitUntil("Fullscreen pause did not settle") { !playback.isPlaying }
        playback.updateScenePhase(.inactive)
        playback.updateScenePhase(.active)
        try await expectPaused(playback, "Native fullscreen pause must survive scene changes")
        playback.preserveNativePause()
        playback.isPresentingNativeFullscreen = false
        playback.presentationDidComplete()
        try await expectPaused(playback, "Closing fullscreen must preserve pause")
        print("PASS: native fullscreen pause is preserved")

        playback.togglePlayback()
        try await waitUntil("Play did not resume after fullscreen pause") { playback.isPlaying }
        playback.pause()
        playback.startIfRequested()
        playback.updateScenePhase(.inactive)
        playback.updateScenePhase(.active)
        try await expectPaused(playback, "Manual pause must survive presentation and foreground callbacks")
        print("PASS: explicit pause is preserved")

        playback.togglePlayback()
        try await waitUntil("Explicit play must resume") { playback.player.timeControlStatus == .playing }
        playback.updateScenePhase(.background)
        playback.updateScenePhase(.active)
        playback.startIfRequested()
        try await expectPaused(playback, "Backgrounding must cancel the current play request")
        print("PASS: backgrounding does not cause an unsolicited restart")

        progress.record(item, seconds: 1, duration: clip.seconds)
        playback.open(item)
        playback.updateScenePhase(.inactive)
        playback.startIfRequested()
        playback.updateScenePhase(.active)
        try await waitUntil("Resume must seek before automatic playback") {
            playback.player.timeControlStatus == .playing && playback.player.currentTime().seconds >= 1
        }
        print("PASS: resume restores the saved position before playback")

        playback.pause()
        playback.setPlaybackRate(1.5)
        try await expectPaused(playback, "Changing speed while paused must not start playback")
        precondition(playback.playbackRate == 1.5)
        playback.setPlaybackRate(9)
        precondition(playback.playbackRate == 1.5, "Unsupported playback rates must be ignored")
        playback.togglePlayback()
        try await waitUntil("Selected speed must be used when resuming") { playback.player.rate == 1.5 }
        playback.pause()
        playback.seek(to: 1)
        try await waitUntil("Seek must update the real playback position") { abs(playback.player.currentTime().seconds - 1) < 0.1 }
        playback.skip(by: -30)
        try await waitUntil("Rewind must stop at the beginning") { playback.player.currentTime().seconds < 0.1 }
        playback.skip(by: 10)
        let forward10 = min(10, playback.duration)
        try await waitUntil("10-second skip must move the player") { abs(playback.player.currentTime().seconds - forward10) < 0.1 }
        playback.seek(to: 1)
        try await waitUntil("Seek before 10-second rewind must finish") { abs(playback.player.currentTime().seconds - 1) < 0.1 }
        playback.skip(by: -10)
        try await waitUntil("10-second rewind must clamp to zero") { playback.player.currentTime().seconds < 0.1 }
        playback.skip(by: 30)
        let forward30 = min(30, playback.duration)
        try await waitUntil("30-second skip must clamp to the duration") { abs(playback.player.currentTime().seconds - forward30) < 0.1 }
        playback.seek(to: -10)
        try await waitUntil("Negative seek must clamp to zero") { playback.player.currentTime().seconds < 0.1 }
        try await expectPaused(playback, "Seeking while paused must not start playback")
        print("PASS: speed, seeking and skip boundaries preserve manual pause")

        playback.open(item)
        playback.pause()
        try await waitUntil("Paused video did not become ready") { playback.player.currentItem?.status == .readyToPlay }
        playback.startIfRequested()
        try await expectPaused(playback, "Pause during loading must not be lost")
        print("PASS: pausing during loading prevents automatic playback")

        let locked = LearningVideoItem(topicID: "locked", topicTitle: "Locked",
            clip: LearningVideoClip(file: "locked.mp4", title: nil, seconds: 85, access: "premium"), isShort: false)
        playback.open(locked)
        try await waitUntil("Premium gate must appear for a locked video") { playback.showsPremiumGate }
        playback.updateScenePhase(.active)
        playback.startIfRequested()
        playback.togglePlayback()
        try await expectPaused(playback, "Autoplay must never bypass the premium gate")
        precondition(playback.player.currentItem == nil)
        print("PASS: premium gate cannot be bypassed by autoplay")

        playback.open(item)
        try await waitUntil("Full lesson did not start") { playback.player.timeControlStatus == .playing }
        let finishedAsset = playback.player.currentItem
        playback.seek(to: playback.duration - 0.25)
        try await waitUntil("Natural ending did not publish completion") { playback.hasEnded }
        precondition(playback.player.currentItem === finishedAsset,
                     "A completed lesson must keep the same player item on screen")
        precondition(progress.progress(for: item).completed && !playback.showsPremiumGate)
        playback.open(item, source: "replay")
        try await waitUntil("Replay must dismiss end suggestions and restart") {
            !playback.hasEnded && playback.player.timeControlStatus == .playing
                && playback.player.currentTime().seconds < 2
        }
        let next = LearningVideoItem(topicID: "next", topicTitle: "Next lesson",
            clip: LearningVideoClip(file: "next.mp4", title: nil, seconds: 85, access: "free"), isShort: false)
        playback.open(next, source: "end_next")
        try await waitUntil("Selected suggestion did not start") {
            playback.item?.id == next.id && playback.player.timeControlStatus == .playing
        }
        precondition(!playback.hasEnded && progress.progress(for: item).completed)
        print("PASS: completion retains the player, replay restarts and suggestions switch lessons")

        playback.open(short)
        try await waitUntil("Short did not start") { playback.player.timeControlStatus == .playing }
        playback.seek(to: playback.duration - 0.25)
        try await waitUntil("Short ending must publish completion") { playback.hasEnded }
        precondition(progress.progress(for: short).completed && !playback.showsPremiumGate)
        playback.open(short, source: "replay")
        try await waitUntil("Short replay must dismiss suggestions and restart") {
            !playback.hasEnded && playback.player.timeControlStatus == .playing
                && playback.player.currentTime().seconds < 2
        }
        playback.open(lockedShort, source: "end_next")
        try await waitUntil("A premium short selected at the end must keep its gate") { playback.showsPremiumGate }
        precondition(!playback.hasEnded && playback.player.currentItem == nil)
        print("PASS: short completion, replay and suggested premium short preserve completion and access gates")

        let preview = LearningVideoItem(topicID: "preview", topicTitle: "Preview",
            clip: LearningVideoClip(file: "preview-main.mp4", title: nil, seconds: 85, access: "premium",
                preview: LearningVideoPreview(file: "preview-free.mp4", seconds: 1)), isShort: false)
        playback.open(preview)
        try await waitUntil("Free preview did not stop at its existing gate") { playback.showsPremiumGate }
        precondition(!playback.hasEnded && !progress.progress(for: preview).completed,
                     "A free preview must not unlock end suggestions or complete the main lesson")
        precondition(playback.previewTransitionProgress == 1)
        playback.replayFreePart()
        try await waitUntil("Free replay must clear the fade and restore audio") {
            playback.isPlaying && !playback.showsPremiumGate
                && playback.previewTransitionProgress < 0.5 && playback.player.volume == 1
        }
        playback.open(item)
        try await waitUntil("Switching to a free lesson must remove the preview fade") { playback.isPlaying && !playback.isFreePreview }
        precondition(playback.previewTransitionProgress == 0 && playback.player.volume == 1)
        print("PASS: a free preview ends at the premium gate without completing the lesson")

        let fadingPreview = LearningVideoItem(topicID: "dns", topicTitle: "DNSのしくみ",
            clip: LearningVideoClip(file: "fade-main.mp4", title: nil, seconds: 85, access: "premium",
                preview: LearningVideoPreview(file: "fade-free.mp4", seconds: 5)), isShort: false)
        playback.open(fadingPreview)
        try await waitUntil("Fade fixture must play") {
            playback.isFreePreview && playback.player.currentItem?.status == .readyToPlay && playback.isPlaying
        }
        playback.pause()
        playback.seek(to: 4)
        try await waitUntil("Seeking into the fade must partially obscure the video") {
            playback.previewTransitionProgress > 0.4 && playback.previewTransitionProgress < 0.6
        }
        precondition(!playback.showsPremiumGate && playback.player.volume == 1)
        try await expectPaused(playback, "Preview fading must preserve manual pause")
        playback.seek(to: 1)
        try await waitUntil("Seeking back must remove the fade") { playback.previewTransitionProgress == 0 }
        playback.setPlaybackRate(2)
        playback.togglePlayback()
        try await waitUntil("Natural preview ending must keep the gate at faster speed") { playback.showsPremiumGate }
        precondition(playback.previewTransitionProgress == 1 && !progress.progress(for: fadingPreview).completed)
        precondition(fadingPreview.premiumContinuation == "この先では、DNSサーバへの問い合わせの流れを詳しく解説します。")
        print("PASS: preview fade follows seeking and pause, resets on replay and preserves access at 2x")
    }
}
