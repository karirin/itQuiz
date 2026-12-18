import SwiftUI
import AVKit
import Combine

private func learningVideoDebugLog(_ message: @autoclosure () -> String) {
#if DEBUG
    if ProcessInfo.processInfo.arguments.contains("-LearningVideoPreview") {
        NSLog("LEARNING_VIDEO_QA %@", message())
    }
#endif
}

/// Keep just one public short ready while its topic is visible. Preroll loads
/// the opening frames without playing audio or advancing the saved position.
@MainActor
final class LearningShortPreparation {
    static let shared = LearningShortPreparation()
    private var player = AVPlayer()
    private var videoID: String?
    private var url: URL?
    private var observation: NSKeyValueObservation?

    func prepare(_ item: LearningVideoItem) {
        guard item.isShort, item.isFree else { cancel(); return }
        let url = LearningVideoDelivery.url(for: item.id)
        if videoID == item.id, self.url == url, player.currentItem?.status != .failed { return }
        cancel()
        videoID = item.id
        self.url = url
        let asset = AVPlayerItem(url: url)
        asset.preferredForwardBufferDuration = 1
        player.isMuted = true
        player.replaceCurrentItem(with: asset)
        observation = player.observe(\.status, options: [.initial, .new]) { [weak self] _, _ in
            DispatchQueue.main.async {
                guard let self, self.player.currentItem === asset,
                      self.player.status == .readyToPlay, self.player.rate == 0 else { return }
                self.player.preroll(atRate: 1)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self, weak asset] in
            guard let self, let asset, self.player.currentItem === asset else { return }
            self.cancel()
        }
    }

    func take(for item: LearningVideoItem, url: URL) -> AVPlayer? {
        guard item.isShort, item.isFree, videoID == item.id, self.url == url,
              let asset = player.currentItem, asset.status != .failed else { return nil }
        // Keep the item on its original player: AVPlayerItem cannot safely move
        // between players, even immediately after replaceCurrentItem(nil).
        observation = nil
        player.cancelPendingPrerolls()
        let preparedPlayer = player
        player = AVPlayer()
        videoID = nil
        self.url = nil
        return preparedPlayer
    }

    func cancel() {
        observation = nil
        player.cancelPendingPrerolls()
        player.replaceCurrentItem(with: nil)
        videoID = nil
        url = nil
    }
}

@MainActor
final class LearningVideoPlayback: ObservableObject {
    let player: AVPlayer
    @Published private(set) var item: LearningVideoItem?
    @Published private(set) var error: String?
    @Published private(set) var isBuffering = true
    @Published private(set) var hasEnded = false
    var isPresentingNativeFullscreen = false
    @Published private(set) var elapsedSeconds: Double = 0
    @Published private(set) var isPlaying = false
    @Published private(set) var playbackRate: Float = 1
    @Published private(set) var presentationSize: CGSize = .zero
    static let playbackRates: [Float] = [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2]
    @Published private(set) var showsPremiumGate = false
    @Published private(set) var isFreePreview = false
    @Published private(set) var previewTransitionProgress: Double = 0
    private var accessTask: Task<Void, Never>?
    private var openID = UUID()
    private let analytics = LearningVideoPlaybackAnalytics()
    private let entrySource: String
    private let progress: LearningVideoProgressStore
    private let shortPreparation: LearningShortPreparation
    private var preparedInitialID: String?
    private var statusObservation: NSKeyValueObservation?
    private var presentationSizeObservation: NSKeyValueObservation?
    private var playbackObservation: NSKeyValueObservation?
    private var notifications: [NSObjectProtocol] = []
    private var periodicObserver: Any?
    private var previewTransitionObserver: Any?
    private var lastSavedSecond = -1
    private var wantsPlayback = false
    private var sceneIsActive = true
    private var isRestoringPosition = false
    private var hasPresentedSurface = false
    private var hasIssuedPlayRequest = false

    init(progress: LearningVideoProgressStore, entrySource: String = "unknown",
         shortPreparation: LearningShortPreparation? = nil, initialItem: LearningVideoItem? = nil) {
        self.progress = progress
        self.entrySource = entrySource
        let preparation = shortPreparation ?? .shared
        self.shortPreparation = preparation
        let prepared = initialItem.flatMap { preparation.take(for: $0, url: LearningVideoDelivery.url(for: $0.id)) }
        player = prepared ?? AVPlayer()
        preparedInitialID = prepared == nil ? nil : initialItem?.id
        player.isMuted = false
        player.automaticallyWaitsToMinimizeStalling = true
        playbackObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            let status = player.timeControlStatus
            let observedItem = player.currentItem
            DispatchQueue.main.async {
                guard self?.player.currentItem === observedItem else { return }
                if let self, status == .paused, observedItem != nil,
                   self.player.currentItem === observedItem, self.wantsPlayback,
                   self.item?.isShort != true,
                   self.hasPresentedSurface, self.hasIssuedPlayRequest, self.sceneIsActive,
                   player.timeControlStatus == .paused, !self.isRestoringPosition {
                    self.wantsPlayback = false
                }
                if self?.showsPremiumGate == true, player.timeControlStatus == .playing {
                    player.pause()
                    return
                }
                if status == .playing, player.timeControlStatus == .playing, self?.sceneIsActive == true {
                    self?.wantsPlayback = true
                    // Once started, restore AVPlayer's normal protection against stalls.
                    observedItem?.preferredForwardBufferDuration = 0
                }
                self?.sampleAnalytics()
                self?.isPlaying = status == .playing
                self?.isBuffering = player.currentItem?.status == .unknown
                    || status == .waitingToPlayAtSpecifiedRate
            }
        }
        periodicObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 1, preferredTimescale: 600),
                                                          queue: .main) { [weak self] time in
            Task { @MainActor in
                guard let self, time.seconds.isFinite else { return }
                self.sampleAnalytics()
                if self.isFreePreview, !self.showsPremiumGate, let item = self.item,
                   let preview = item.freePreview,
                   self.player.currentTime().seconds >= preview.seconds - 0.05 {
                    self.progress.record(item, seconds: preview.seconds, duration: item.clip.seconds)
                    self.showPremiumGate()
                }
                self.elapsedSeconds = time.seconds
                let second = Int(time.seconds)
                if second > 0, second % 5 == 0, second != self.lastSavedSecond {
                    self.lastSavedSecond = second
                    self.save()
                }
            }
        }
    }

    func open(_ item: LearningVideoItem, source: String = "selection") {
        beginOpen(item, source: source, fromBeginning: false)
    }

    func replayFreePart() {
        guard let item else { return }
        beginOpen(item, source: "free_preview_replay", fromBeginning: true)
    }

    private func beginOpen(_ item: LearningVideoItem, source: String, fromBeginning: Bool) {
        learningVideoDebugLog("open \(item.id) short=\(item.isShort)")
        hasIssuedPlayRequest = false
        save()
        accessTask?.cancel()
        openID = UUID()
        let attemptID = openID
        let preparedShort = preparedInitialID == item.id ? player.currentItem : nil
        preparedInitialID = nil
        shortPreparation.cancel()
        analytics.finish(reason: "switch")
        player.pause()
        isPlaying = false
        if preparedShort == nil { player.replaceCurrentItem(with: nil) }
        clearItemObservers()
        self.item = item
        presentationSize = .zero
        error = nil
        hasEnded = false
        isBuffering = true
        lastSavedSecond = -1
        elapsedSeconds = 0
        wantsPlayback = true
        isRestoringPosition = false
        showsPremiumGate = false
        isFreePreview = false
        previewTransitionProgress = 0
        player.volume = 1
        accessTask = Task { [weak self] in
            guard let self else { return }
            do {
                let url: URL
                var preview = false
#if DEBUG
                let endFixtureURL = LearningVideoEndQAFixture.enabled
                    ? try LearningVideoEndQAFixture.videoURL() : nil
#else
                let endFixtureURL: URL? = nil
#endif
                if let endFixtureURL {
                    url = endFixtureURL
                } else if item.isFree {
                    url = LearningVideoDelivery.url(for: item.id)
                } else {
                    let state = AppState.shared
#if DEBUG
                    let isolated = ProcessInfo.processInfo.arguments.contains("-LearningVideoPreview")
#else
                    let isolated = false
#endif
                    if !isolated && !state.hasResolvedSubscriptionState { await state.refreshSubscriptionState() }
                    try Task.checkCancellation()
                    if !isolated && !state.hasResolvedSubscriptionState { throw LearningVideoError.membershipUnconfirmed }
                    if state.isSubscribed && !isolated {
                        url = try await LearningVideoAccess.fullVideoURL(for: item)
                    } else if let free = item.freePreview {
                        url = LearningVideoDelivery.url(for: free.file)
                        preview = true
                    } else {
                        guard self.openID == attemptID else { return }
                        self.isBuffering = false
                        self.showPremiumGate()
                        return
                    }
                }
                try Task.checkCancellation()
                guard self.openID == attemptID else { return }
                self.isFreePreview = preview
                self.configure(item, url: url, source: source, fromBeginning: fromBeginning,
                               preparedShort: endFixtureURL == nil ? preparedShort : nil)
            } catch {
                guard !Task.isCancelled, self.openID == attemptID else { return }
                self.error = error is LearningVideoError ? error.localizedDescription : LearningVideoError.unavailable.localizedDescription
                self.isBuffering = false
            }
        }
    }

    private func configure(_ item: LearningVideoItem, url: URL, source: String, fromBeginning: Bool,
                           preparedShort: AVPlayerItem?) {
        // Spoken lessons should remain audible with the silent switch on.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        let asset = preparedShort ?? AVPlayerItem(url: url)
        asset.preferredForwardBufferDuration = item.isShort ? 1 : 0
        if player.currentItem !== asset { player.replaceCurrentItem(with: asset) }
        if isFreePreview {
            previewTransitionObserver = player.addPeriodicTimeObserver(
                forInterval: CMTime(seconds: 0.1, preferredTimescale: 600), queue: .main
            ) { [weak self, weak asset] time in
                Task { @MainActor in
                    guard let self, let asset, self.player.currentItem === asset,
                          asset.status == .readyToPlay else { return }
                    self.updatePreviewTransition(position: time.seconds)
                }
            }
        }
        presentationSizeObservation = asset.observe(\.presentationSize, options: [.initial, .new]) { [weak self] asset, _ in
            DispatchQueue.main.async {
                guard let self, self.player.currentItem === asset else { return }
                self.presentationSize = asset.presentationSize
            }
        }
        let saved = fromBeginning ? 0 : progress.progress(for: item).resumePosition(duration: item.clip.seconds)
        let resume = isFreePreview ? min(saved, max(0, (item.freePreview?.seconds ?? 0) - 0.1)) : saved
        if isFreePreview, !fromBeginning, let free = item.freePreview, saved >= free.seconds - 0.5 {
            isBuffering = false
            showPremiumGate()
        }
        analytics.open(item, entrySource: entrySource, source: source, resume: resume)
        statusObservation = asset.observe(\.status, options: [.initial, .new]) { [weak self] asset, _ in
            DispatchQueue.main.async {
                guard let self, self.player.currentItem === asset else { return }
                switch asset.status {
                case .readyToPlay:
                    self.isBuffering = false
                    if resume > 0 {
                        self.isRestoringPosition = true
                        self.player.seek(to: CMTime(seconds: resume, preferredTimescale: 600),
                                         toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
                            DispatchQueue.main.async {
                                guard let self, self.player.currentItem === asset else { return }
                                self.isRestoringPosition = false
                                if finished { self.startIfRequested() }
                            }
                        }
                    } else { self.startIfRequested() }
                case .failed:
                    self.analytics.fail(stage: "load")
                    self.error = LearningVideoError.unavailable.localizedDescription
                    self.isBuffering = false
                default: break
                }
            }
        }
        notifications.append(NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime,
                                                                     object: asset, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.player.currentItem === asset else { return }
                if self.isFreePreview {
                    self.progress.record(item, seconds: item.freePreview?.seconds ?? self.duration,
                                         duration: item.clip.seconds)
                    self.showPremiumGate()
                    return
                }
                self.progress.record(item, seconds: item.clip.seconds, duration: self.duration, ended: true)
                self.analytics.complete()
                self.hasEnded = true
            }
        })
        notifications.append(NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime,
                                                                     object: asset, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard self?.player.currentItem === asset else { return }
                self?.analytics.fail(stage: "playback")
                self?.error = LearningVideoError.unavailable.localizedDescription
                self?.isBuffering = false
            }
        })
        notifications.append(NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification,
                                                                     object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.pause() }
        })
    }

    var duration: Double {
        let duration = player.currentItem?.duration.seconds ?? .nan
        return duration.isFinite && duration > 0 ? duration
            : (isFreePreview ? item?.freePreview?.seconds : item?.clip.seconds) ?? 1
    }

    func save() {
        guard let item, !hasEnded else { return }
        guard player.currentItem != nil else { return }
        progress.record(item, seconds: player.currentTime().seconds, duration: item.clip.seconds)
    }

    private func showPremiumGate() {
        wantsPlayback = false
        player.pause()
        analytics.suspend(reason: "premium_gate")
        if !showsPremiumGate, let item {
            LearningVideoAnalytics.log("learning_video_premium_gate", ["video_id": item.id, "topic_id": item.topicID])
        }
        showsPremiumGate = true
        if isFreePreview { previewTransitionProgress = 1 }
    }

    private func updatePreviewTransition(position: Double) {
        guard isFreePreview, let preview = item?.freePreview else { return }
        let end = min(duration, preview.seconds)
        previewTransitionProgress = showsPremiumGate ? 1
            : LearningVideoPreviewTransition.progress(position: position, duration: end)
        // Only soften the very end of the audio; do not start the full lesson.
        let audioFade = LearningVideoPreviewTransition.progress(
            position: position, duration: end, fadeDuration: 0.35)
        player.volume = Float(1 - audioFade)
    }

    private func sampleAnalytics() {
        guard item != nil else { return }
        analytics.sample(isPlaying: player.timeControlStatus == .playing,
                         position: player.currentTime().seconds, duration: duration)
    }

    func pause() {
        analytics.suspend(reason: "pause_or_background")
        wantsPlayback = false; player.pause(); save()
    }

    /// Readiness, the initial seek and presentation may finish in any order.
    /// Only fulfill the current request; an explicit pause always cancels it.
    func startIfRequested() {
        guard wantsPlayback, sceneIsActive, !isRestoringPosition, !hasEnded, !showsPremiumGate,
              player.currentItem?.status == .readyToPlay else { return }
        hasIssuedPlayRequest = true
        player.playImmediately(atRate: playbackRate)
    }

    func presentationDidComplete() {
        hasPresentedSurface = true
        startIfRequested()
    }

    func preserveNativePause() {
        if player.currentItem?.status == .readyToPlay,
           player.timeControlStatus == .paused, !isRestoringPosition {
            wantsPlayback = false
        }
    }

    func updateScenePhase(_ phase: ScenePhase) {
        learningVideoDebugLog("scene phase=\(phase) wantsPlayback=\(wantsPlayback)")
        sceneIsActive = phase == .active
        switch phase {
        case .active:
            startIfRequested()
        case .inactive:
            // Temporary inactivity must not discard a just-selected video's
            // start request. Backgrounding and manual pause still cancel it.
            analytics.suspend(reason: "inactive")
            player.pause()
            save()
        case .background:
            shortPreparation.cancel()
            pause()
        @unknown default:
            pause()
        }
    }

    func togglePlayback() {
        guard !showsPremiumGate else { return }
        if player.rate > 0 { pause() }
        else if hasEnded, let item { open(item, source: "replay") }
        else { wantsPlayback = true; startIfRequested() }
    }
    func setPlaybackRate(_ rate: Float) {
        guard Self.playbackRates.contains(rate) else { return }
        playbackRate = rate
        if player.rate > 0 { player.rate = rate }
    }

    func skip(by seconds: Double) {
        seek(to: player.currentTime().seconds + seconds)
    }

    func seek(to seconds: Double) {
        guard seconds.isFinite else { return }
        guard !showsPremiumGate else { return }
        hasEnded = false
        elapsedSeconds = min(max(0, seconds), duration)
        updatePreviewTransition(position: elapsedSeconds)
        player.seek(to: CMTime(seconds: elapsedSeconds, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero)
    }
    func stop() {
        learningVideoDebugLog("stop \(item?.id ?? "none") nativeFullscreen=\(isPresentingNativeFullscreen)")
        analytics.finish(reason: "close")
        pause()
        accessTask?.cancel()
        accessTask = nil
        shortPreparation.cancel()
        openID = UUID()
        clearItemObservers()
        player.replaceCurrentItem(with: nil)
        item = nil
        showsPremiumGate = false
        isFreePreview = false
        previewTransitionProgress = 0
        player.volume = 1
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        AppAudioSessionCoordinator.configure()
    }

    private func clearItemObservers() {
        if let previewTransitionObserver { player.removeTimeObserver(previewTransitionObserver) }
        previewTransitionObserver = nil
        presentationSizeObservation = nil
        statusObservation = nil
        notifications.forEach(NotificationCenter.default.removeObserver)
        notifications.removeAll()
    }

    deinit {
        if let previewTransitionObserver { player.removeTimeObserver(previewTransitionObserver) }
        if let periodicObserver { player.removeTimeObserver(periodicObserver) }
        notifications.forEach(NotificationCenter.default.removeObserver)
    }
}

/// Match the aspect-fit rendering surface and keep controls clear of display cutouts.
enum LearningVideoControlsLayout {
    static func bounds(in size: CGSize, presentationSize: CGSize,
                       safeLeft: CGFloat, safeRight: CGFloat, safeBottom: CGFloat) -> CGRect {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return .zero }
        let aspect = presentationSize.width.isFinite && presentationSize.height.isFinite
            && presentationSize.width > 0 && presentationSize.height > 0
            ? presentationSize : CGSize(width: 16, height: 9)
        let video = AVMakeRect(aspectRatio: aspect, insideRect: CGRect(origin: .zero, size: size))
        let left = max(video.minX, safeLeft)
        let right = min(video.maxX, size.width - safeRight)
        let bottom = min(video.maxY, size.height - safeBottom)
        return CGRect(x: left, y: video.minY, width: max(0, right - left),
                      height: max(0, bottom - video.minY))
    }
}

struct LearningNativeVideoPlayer: UIViewControllerRepresentable {
    let playback: LearningVideoPlayback
    func makeCoordinator() -> Coordinator { Coordinator(playback) }
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = playback.player
        controller.delegate = context.coordinator
        controller.videoGravity = .resizeAspect // Never crop the lesson's text.
        controller.allowsPictureInPicturePlayback = false
        controller.loadViewIfNeeded()
        // AVKit moves this surface to its own fullscreen controller. Add a view,
        // not a child controller whose parent would become invalid in that move.
        let coordinator = context.coordinator
        let overlay = LearningVideoNativePremiumOverlay(playback: playback, showPlan: { [weak coordinator, weak controller] in
            guard let controller else { return }
            coordinator?.presentPlan(from: controller)
        }, closeFullscreen: { [weak coordinator, weak controller] in
            guard let controller else { return }
            coordinator?.closeFullscreen(from: controller)
        })
        overlay.translatesAutoresizingMaskIntoConstraints = false
        if let surface = controller.contentOverlayView {
            surface.isUserInteractionEnabled = true
            surface.addSubview(overlay)
            NSLayoutConstraint.activate([
                overlay.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
                overlay.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
                overlay.topAnchor.constraint(equalTo: surface.topAnchor),
                overlay.bottomAnchor.constraint(equalTo: surface.bottomAnchor)
            ])
        }
        context.coordinator.overlay = overlay
        context.coordinator.bindGate(to: controller, overlay: overlay)
        return controller
    }
    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== playback.player { controller.player = playback.player }
    }
    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: Coordinator) {
        controller.player = nil
    }

    final class Coordinator: NSObject, AVPlayerViewControllerDelegate {
        let playback: LearningVideoPlayback
        var overlay: LearningVideoNativePremiumOverlay?
        private var gateObservation: AnyCancellable?
        private var planPresented = false
        init(_ playback: LearningVideoPlayback) { self.playback = playback }
        @MainActor func bindGate(to controller: AVPlayerViewController, overlay: LearningVideoNativePremiumOverlay) {
            gateObservation = playback.$showsPremiumGate.receive(on: RunLoop.main).sink { [weak self, weak controller, weak overlay] showing in
                controller?.showsPlaybackControls = !showing
                overlay?.setFullscreenCloseVisible(showing && self?.playback.isPresentingNativeFullscreen == true)
            }
        }
        @MainActor private func visiblePresenter(from controller: UIViewController) -> UIViewController {
            var presenter = controller.view.window?.rootViewController ?? controller
            while let presented = presenter.presentedViewController { presenter = presented }
            return presenter
        }
        @MainActor func closeFullscreen(from controller: UIViewController) {
            guard playback.isPresentingNativeFullscreen else { return }
            visiblePresenter(from: controller).dismiss(animated: true) { [weak self] in
                self?.playback.isPresentingNativeFullscreen = false
                LearningVideoOrientation.setLandscapeAllowed(false)
            }
        }
        @MainActor func presentPlan(from controller: UIViewController) {
            guard !planPresented else { return }
            planPresented = true
            playback.pause()
            let plan = LearningVideoPlanHost(rootView:
                PreView(audioManager: .shared, source: .learningVideo).environmentObject(AppState.shared))
            plan.didClose = { [weak self] in
                guard let self else { return }
                self.planPresented = false
                if AppState.shared.isSubscribed, let item = self.playback.item {
                    self.playback.open(item, source: "premium_unlocked")
                }
            }
            visiblePresenter(from: controller).present(plan, animated: true)
        }
        func playerViewController(_ playerViewController: AVPlayerViewController,
                                  willBeginFullScreenPresentationWithAnimationCoordinator coordinator: UIViewControllerTransitionCoordinator) {
            MainActor.assumeIsolated {
                playback.isPresentingNativeFullscreen = true
                learningVideoDebugLog("native fullscreen begin")
                LearningVideoOrientation.setLandscapeAllowed(true)
            }
            coordinator.animate(alongsideTransition: nil) { transition in
                let cancelled = transition.isCancelled
                DispatchQueue.main.async {
                    if !cancelled { LearningVideoOrientation.enterLandscapeFullscreen() }
                }
            }
        }
        func playerViewController(_ playerViewController: AVPlayerViewController,
                                  willEndFullScreenPresentationWithAnimationCoordinator coordinator: UIViewControllerTransitionCoordinator) {
            MainActor.assumeIsolated { playback.preserveNativePause() }
            coordinator.animate(alongsideTransition: nil) { [weak self] _ in
                DispatchQueue.main.async {
                    self?.playback.isPresentingNativeFullscreen = false
                    LearningVideoOrientation.setLandscapeAllowed(false)
                }
            }
        }
    }


}

/// A passive rendering surface lets the enclosing vertical pager own the pan.
private struct LearningVideoLayer: UIViewRepresentable {
    let player: AVPlayer
    final class Surface: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var videoLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isUserInteractionEnabled = false
        view.videoLayer.videoGravity = .resizeAspect
        view.videoLayer.player = player
        return view
    }
    func updateUIView(_ view: Surface, context: Context) { view.videoLayer.player = player }
    static func dismantleUIView(_ view: Surface, coordinator: ()) { view.videoLayer.player = nil }
}

/// AppDelegate uses this only while the main lesson cover is visible.
enum LearningVideoOrientation {
    static var allowsLandscape = false
    static var supported: UIInterfaceOrientationMask {
        learningVideoDebugLog("orientation query landscape=\(allowsLandscape)")
        if UIDevice.current.userInterfaceIdiom == .pad { return .all }
        return allowsLandscape ? .allButUpsideDown : .portrait
    }

    static func enterLandscapeFullscreen() {
        setLandscapeAllowed(true)
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        scene?.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { error in
            learningVideoDebugLog("landscape request: \(error.localizedDescription)")
        }
    }

    static func returnToPortrait() {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        scene?.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
    }

    static func setLandscapeAllowed(_ allowed: Bool) {
        learningVideoDebugLog("orientation set landscape=\(allowed)")
        allowsLandscape = allowed
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) else { return }
        var visited = Set<ObjectIdentifier>()
        func refreshOrientation(_ controller: UIViewController) {
            guard visited.insert(ObjectIdentifier(controller)).inserted else { return }
            controller.setNeedsUpdateOfSupportedInterfaceOrientations()
            controller.children.forEach(refreshOrientation)
            if let presented = controller.presentedViewController { refreshOrientation(presented) }
        }
        scene.windows.compactMap(\.rootViewController).forEach(refreshOrientation)
        if !allowed, UIDevice.current.userInterfaceIdiom == .phone {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
        }
    }
}

struct LearningVideoWatchRequest: Identifiable {
    let id = UUID()
    let items: [LearningVideoItem]
    let startID: String
    let isShort: Bool
    var entrySource: String = "unknown"
    var playSource: String = "selection"
    var catalog: LearningVideoCatalog? = nil
}

struct LearningVideoWatchView: View {
    let request: LearningVideoWatchRequest
    private let allowsPractice: Bool
    @ObservedObject private var viewingProgress: LearningVideoProgressStore
    @State private var showsLandscapeControls = true
    @State private var selection: String
    @StateObject private var playback: LearningVideoPlayback
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var appState = AppState.shared
    @State private var practiceSource: LearningVideoPracticeSource?

    init(request: LearningVideoWatchRequest, progress: LearningVideoProgressStore, allowsPractice: Bool = true) {
        self.request = request
        self.allowsPractice = allowsPractice
        _viewingProgress = ObservedObject(wrappedValue: progress)
        _selection = State(initialValue: request.startID)
        _playback = StateObject(wrappedValue: LearningVideoPlayback(progress: progress, entrySource: request.entrySource,
            initialItem: request.items.first(where: { $0.id == request.startID })))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if request.isShort {
                GeometryReader { geometry in
                    LearningShortsPager(items: request.items, selection: $selection, playback: playback,
                                        safeArea: geometry.safeAreaInsets)
                        .ignoresSafeArea()
                }
                .persistentSystemOverlays(.hidden)
                .overlay(alignment: .bottomTrailing) {
                    if let item = playback.item, playback.hasEnded && !playback.showsPremiumGate {
                        LearningVideoEndOverlay(item: item, suggestions: endSuggestions(for: item), select: { next, source in
                            selection = next.id
                            playback.open(next, source: source)
                        }, replay: {
                            playback.open(item, source: "replay")
                        }, practice: practiceAction(for: item))
                    }
                }
            } else if let item = playback.item ?? request.items.first(where: { $0.id == request.startID }) {
                GeometryReader { safeGeometry in
                    GeometryReader { geometry in
                        let landscape = geometry.size.width > geometry.size.height
                        ZStack(alignment: .bottom) {
                            VStack(spacing: 0) {
                                if !landscape {
                                    Text(item.topicTitle).font(.title2.bold())
                                        .padding(.top, 64)
                                }
                                playerSurface(item)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .accessibilityElement(children: .contain)
                                    .accessibilityIdentifier("videos.mainSurface")
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        if landscape { showsLandscapeControls.toggle() }
                                    }
                                if !landscape {
                                    LearningVideoPlaybackControls(playback: playback, landscape: false)
                                        .padding(.horizontal, 16).padding(.bottom, 24)
                                }
                            }
                            if landscape && (showsLandscapeControls || playback.showsPremiumGate) {
                                let controlsBounds = LearningVideoControlsLayout.bounds(
                                    in: geometry.size, presentationSize: playback.presentationSize,
                                    safeLeft: safeGeometry.safeAreaInsets.leading,
                                    safeRight: safeGeometry.safeAreaInsets.trailing,
                                    safeBottom: safeGeometry.safeAreaInsets.bottom)
                                LearningVideoPlaybackControls(playback: playback, landscape: true)
                                    .padding(.horizontal, 24)
                                    .padding(.bottom, 12)
                                    .padding(.top, 36)
                                    .background(LinearGradient(colors: [.clear, .black.opacity(playback.showsPremiumGate ? 0 : 0.9)],
                                                               startPoint: .top, endPoint: .bottom))
                                    .frame(width: controlsBounds.width, height: controlsBounds.height, alignment: .bottom)
                                    .position(x: controlsBounds.midX, y: controlsBounds.midY)
                            }
                            if playback.hasEnded && !playback.showsPremiumGate {
                                LearningVideoEndOverlay(item: item, suggestions: endSuggestions(for: item), select: { next, source in
                                    playback.open(next, source: source)
                                }, replay: {
                                    playback.open(item, source: "replay")
                                }, practice: practiceAction(for: item))
                            }
                        }
                        .onChange(of: landscape) { _ in showsLandscapeControls = true }
                    }
                    .ignoresSafeArea(edges: [.horizontal, .bottom])
                }
                .persistentSystemOverlays(.hidden)
            }
        }
        .overlay(alignment: .top) {
                HStack {
                    if request.isShort {
                        Text("\((request.items.firstIndex { $0.id == selection } ?? 0) + 1) / \(request.items.count)")
                            .font(.caption.bold()).padding(10).background(.black.opacity(0.65), in: Capsule())
                    }
                    Spacer()
                    Button {
                        playback.stop()
                        LearningVideoOrientation.setLandscapeAllowed(false)
                        dismiss()
                    } label: {
                        Image(systemName: "xmark").font(.headline)
                            .frame(width: 36, height: 36).background(.black.opacity(0.65), in: Circle())
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("動画を閉じる").accessibilityIdentifier("videos.close")
                }
                .padding(.horizontal, 16).padding(.top, 8)
        }
        .foregroundStyle(.white)
        .questScreen(request.isShort ? .shorts : .video)
        .statusBarHidden(true)
        .fullScreenCover(item: $practiceSource, onDismiss: {
            if playback.item != nil { LearningVideoOrientation.setLandscapeAllowed(!request.isShort) }
        }) { source in
            LearningVideoPracticePreview(source: source, onClose: { practiceSource = nil },
                onNextVideo: endSuggestions(for: source.item).isEmpty ? nil : {
                    practiceSource = nil
                    guard let next = endSuggestions(for: source.item).first?.item else { return }
                    selection = next.id
                    playback.open(next, source: "practice_next")
                }, onReturnToLibrary: {
                    practiceSource = nil
                    playback.stop()
                    LearningVideoOrientation.setLandscapeAllowed(false)
                    dismiss()
                })
                .foregroundStyle(Color.primary)
                .statusBarHidden(false)
        }
        .onAppear {
            LearningVideoOrientation.setLandscapeAllowed(!request.isShort)
            playback.updateScenePhase(scenePhase)
            if playback.item == nil { openSelection() }
        }
        .onChange(of: selection) { _ in
            if playback.item?.id != selection { openSelection() }
        }
        .onChange(of: appState.isSubscribed) { subscribed in
            if !subscribed, let item = playback.item, !item.isFree {
                playback.open(item, source: "membership_changed")
            }
        }
        .onChange(of: scenePhase) { playback.updateScenePhase($0) }
        .background(LearningVideoPresentationObserver(onAppear: {
            // AVKit can pause while attaching its controller during presentation.
            // Reapply the selection's intent after the presentation finishes.
            DispatchQueue.main.async { playback.presentationDidComplete() }
        }) {
            // AVKit marks its inline container as disappearing before completing
            // the native fullscreen handoff. Resolve the handoff on the next turn.
            DispatchQueue.main.async {
                learningVideoDebugLog("container dismissal nativeFullscreen=\(playback.isPresentingNativeFullscreen)")
                guard !playback.isPresentingNativeFullscreen else { return }
                // A practice cover temporarily hides this surface. Keep its ended
                // player so closing practice returns to the same end suggestions.
                guard practiceSource == nil else { return }
                playback.stop()
                LearningVideoOrientation.setLandscapeAllowed(false)
            }
        }.frame(width: 0, height: 0))
    }

    private func openSelection() {
        guard let item = request.items.first(where: { $0.id == selection }) else { return }
        playback.open(item, source: item.id == request.startID && playback.item == nil ? request.playSource : "short_navigation")
    }

    private func practiceAction(for item: LearningVideoItem) -> (() -> Void)? {
        guard allowsPractice else { return nil }
        let families = LearningVideoPracticeQuestions.families(for: item.topicID)
        guard !families.isEmpty else { return nil }
        return {
            LearningVideoOrientation.setLandscapeAllowed(false)
            practiceSource = LearningVideoPracticeSource(item: item, catalog: request.catalog, progress: viewingProgress,
                families: families, questions: LearningVideoPracticeQuestions.draw(from: families))
        }
    }

    private func playerSurface(_ item: LearningVideoItem) -> some View {
        LearningVideoSurface(item: item, playback: playback)
    }

    private func endSuggestions(for item: LearningVideoItem) -> [LearningVideoEndSuggestion] {
        guard let catalog = request.catalog else { return [] }
        return LearningVideoEndSuggestions.choices(after: item, in: catalog, records: viewingProgress.records)
    }
}

/// Controls stay below the lesson in portrait and overlay it in landscape.
private struct LearningVideoPlaybackControls: View {
    @ObservedObject var playback: LearningVideoPlayback
    let landscape: Bool
    var isShort = false
    var showsTransport = true
    var nextShort: (() -> Void)? = nil
    @State private var scrubbing = false
    @State private var scrubPosition: Double = 0

    private var position: Double { scrubbing ? scrubPosition : playback.elapsedSeconds }
    private var canControl: Bool {
        playback.player.currentItem?.status == .readyToPlay && !playback.showsPremiumGate
    }

    var body: some View {
        Group {
            if isShort { shortControls }
            else if playback.showsPremiumGate {
                HStack { Spacer(); orientationButton }
            } else { mainControls }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
    }

    private var mainControls: some View {
        VStack(spacing: landscape ? 4 : 12) {
            VStack(spacing: 0) {
                Slider(value: Binding(get: { min(max(0, position), playback.duration) }, set: {
                    scrubPosition = $0
                    if !scrubbing { playback.seek(to: $0) }
                }), in: 0...max(1, playback.duration), onEditingChanged: { editing in
                    if editing {
                        scrubPosition = playback.elapsedSeconds
                        scrubbing = true
                    } else {
                        playback.seek(to: scrubPosition)
                        scrubbing = false
                    }
                })
                .tint(Color(red: 0.30, green: 0.79, blue: 0.70))
                .accessibilityLabel("再生位置")
                .accessibilityIdentifier("videos.mainPosition")
                HStack {
                    Text(time(position)).accessibilityIdentifier("videos.mainElapsed")
                    Spacer()
                    Text(time(playback.duration))
                }.font(.caption.monospacedDigit()).foregroundStyle(.white.opacity(0.7))
            }
            .disabled(!canControl).opacity(canControl ? 1 : 0.45)
            if landscape {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) {
                        speedButton
                        Spacer(minLength: 0)
                        transport
                        Spacer(minLength: 0)
                        orientationButton
                    }
                    stackedTransport
                }
            } else {
                stackedTransport
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
    }

    private var shortControls: some View {
        VStack(spacing: 0) {
            if showsTransport { transport }
            LearningShortSeekBar(value: Binding(get: { min(max(0, position), playback.duration) }, set: {
                scrubPosition = $0
                if !scrubbing { playback.seek(to: $0) }
            }), duration: max(1, playback.duration), showsThumb: showsTransport) { editing in
                if editing {
                    scrubPosition = playback.elapsedSeconds
                    scrubbing = true
                } else {
                    playback.seek(to: scrubPosition)
                    scrubbing = false
                }
            }
            .frame(height: 44)
            .disabled(!canControl).opacity(canControl ? 1 : 0.45)
            if showsTransport {
                ViewThatFits(in: .horizontal) {
                    shortFooter
                    VStack(alignment: .leading, spacing: 4) {
                        shortTime
                        HStack {
                            speedButton
                            Spacer(minLength: 4)
                            nextShortButton
                        }
                    }
                }
            }
        }
    }

    private var shortFooter: some View {
        HStack(spacing: 8) {
            shortTime
            Spacer(minLength: 0)
            speedButton
            nextShortButton
        }
    }

    private var shortTime: some View {
        HStack(spacing: 3) {
            Text("\(Int(max(0, position)))秒").accessibilityIdentifier("videos.shortElapsed")
            Text("/ \(time(playback.duration))")
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.white.opacity(0.85))
        .fixedSize()
    }

    @ViewBuilder private var nextShortButton: some View {
        if let nextShort {
            Button(action: nextShort) {
                Image(systemName: "chevron.down").frame(width: 44, height: 44)
            }
            .accessibilityLabel("次のショート")
            .accessibilityIdentifier("videos.nextShort")
        }
    }

    private var stackedTransport: some View {
        VStack(spacing: 12) {
            transport
            HStack {
                speedButton
                Spacer()
                orientationButton
            }
        }
    }

    private var transport: some View {
        HStack(spacing: isShort ? 8 : 12) {
            skipButton(-30)
            skipButton(-10)
            Button { playback.togglePlayback() } label: {
                Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 25, weight: .semibold))
                    .frame(width: isShort ? 48 : 60, height: isShort ? 48 : 60)
                    .background(.white.opacity(0.13), in: Circle())
            }
            .accessibilityLabel(playback.isPlaying ? "一時停止" : "再生")
            .accessibilityIdentifier(isShort ? "videos.shortPlayPause" : "videos.mainPlayPause")
            skipButton(10)
            skipButton(30)
        }.frame(maxWidth: landscape ? nil : .infinity)
            .disabled(!canControl).opacity(canControl ? 1 : 0.45)
    }

    private func skipButton(_ seconds: Int) -> some View {
        Button { playback.skip(by: Double(seconds)) } label: {
            Image(systemName: "\(seconds < 0 ? "gobackward" : "goforward").\(abs(seconds))")
                .font(.system(size: 26)).frame(width: 44, height: 48)
        }
        .accessibilityLabel("\(abs(seconds))秒\(seconds < 0 ? "戻る" : "進む")")
        .accessibilityIdentifier("videos.skip.\(seconds)")
    }

    private var speedButton: some View {
        Menu {
            ForEach(LearningVideoPlayback.playbackRates, id: \.self) { rate in
                Button {
                    playback.setPlaybackRate(rate)
                } label: {
                    if rate == playback.playbackRate {
                        Label("\(rate.formatted())倍", systemImage: "checkmark")
                    } else {
                        Text("\(rate.formatted())倍")
                    }
                }
                .accessibilityIdentifier("videos.rate.\(rate.formatted())")
            }
        } label: {
            Text(isShort ? "再生速度 \(playback.playbackRate.formatted())×" : "\(playback.playbackRate.formatted())×")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .fixedSize()
                .padding(.horizontal, isShort ? 12 : 0)
                .frame(minWidth: 60, minHeight: 44)
                .background(.white.opacity(0.10), in: Capsule())
        }
        .accessibilityLabel("再生速度")
        .accessibilityValue("\(playback.playbackRate.formatted())倍")
        .accessibilityIdentifier("videos.playbackRate")
        .disabled(!canControl).opacity(canControl ? 1 : 0.45)
    }

    private var orientationButton: some View {
        Button {
            if landscape { LearningVideoOrientation.returnToPortrait() }
            else { LearningVideoOrientation.enterLandscapeFullscreen() }
        } label: {
            Label(landscape ? "縦画面" : "横画面", systemImage: landscape
                  ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                .font(.subheadline.weight(.medium)).frame(minHeight: 44)
        }
        .accessibilityLabel(landscape ? "縦画面に戻す" : "横画面で全画面表示")
        .accessibilityIdentifier("videos.orientation")
    }

    private func time(_ seconds: Double) -> String {
        let value = seconds.isFinite ? max(0, Int(seconds)) : 0
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}

/// UISlider keeps a 44pt touch area while drawing only a thin track and small thumb.
/// Its tracking gesture is separate from the video's vertical navigation gesture.
private struct LearningShortSeekBar: UIViewRepresentable {
    @Binding var value: Double
    let duration: Double
    let showsThumb: Bool
    let editingChanged: (Bool) -> Void

    final class Slider: UISlider {
        static let visibleThumb = thumb(visible: true)
        static let hiddenThumb = thumb(visible: false)
        private static func thumb(visible: Bool) -> UIImage {
            UIGraphicsImageRenderer(size: CGSize(width: 12, height: 12)).image { _ in
                if visible {
                    UIColor.white.setFill()
                    UIBezierPath(ovalIn: CGRect(x: 2, y: 2, width: 8, height: 8)).fill()
                }
            }
        }
        override func trackRect(forBounds bounds: CGRect) -> CGRect {
            CGRect(x: bounds.minX, y: bounds.midY - 1.5, width: bounds.width, height: 3)
        }
    }

    final class Coordinator: NSObject {
        var parent: LearningShortSeekBar
        init(_ parent: LearningShortSeekBar) { self.parent = parent }
        @objc func began(_ slider: UISlider) { parent.editingChanged(true) }
        @objc func changed(_ slider: UISlider) { parent.value = Double(slider.value) }
        @objc func ended(_ slider: UISlider) {
            parent.value = Double(slider.value)
            parent.editingChanged(false)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> Slider {
        let slider = Slider()
        slider.minimumTrackTintColor = UIColor(red: 0.30, green: 0.79, blue: 0.70, alpha: 1)
        slider.maximumTrackTintColor = UIColor.white.withAlphaComponent(0.5)
        slider.accessibilityLabel = "ショートの再生位置"
        slider.accessibilityIdentifier = "videos.shortPosition"
        slider.addTarget(context.coordinator, action: #selector(Coordinator.began(_:)), for: .touchDown)
        slider.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        slider.addTarget(context.coordinator, action: #selector(Coordinator.ended(_:)),
                         for: [.touchUpInside, .touchUpOutside, .touchCancel])
        return slider
    }
    func updateUIView(_ slider: Slider, context: Context) {
        context.coordinator.parent = self
        slider.isEnabled = context.environment.isEnabled
        slider.maximumValue = Float(duration)
        if !slider.isTracking { slider.value = Float(min(max(0, value), duration)) }
        slider.setThumbImage(showsThumb ? Slider.visibleThumb : Slider.hiddenThumb, for: .normal)
    }
}

/// A bundled still fills unused space without decoding a second video stream.
private struct LearningShortBackdrop: View {
    let item: LearningVideoItem
    private var thumbnail: UIImage? {
        UIImage(named: "LearningVideoThumbnail_" + String(item.id.dropLast(4)))
    }
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color(red: 0.97, green: 0.96, blue: 0.92)
                if let thumbnail {
                    Image(uiImage: thumbnail).resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .blur(radius: 28, opaque: true)
                        .scaleEffect(1.12)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

struct LearningVideoSurface: View {
    let item: LearningVideoItem
    @ObservedObject var playback: LearningVideoPlayback

    var body: some View {
        ZStack {
            if item.isShort { LearningShortBackdrop(item: item) }
            else { Color.black }
            if playback.item?.id == item.id {
                LearningVideoLayer(player: playback.player)
                    .blur(radius: item.isShort ? 0 : 12 * playback.previewTransitionProgress)
                if !item.isShort {
                    LearningVideoPremiumBackdrop()
                        .opacity(playback.previewTransitionProgress)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                if playback.showsPremiumGate {
                    LearningVideoPremiumOverlay(playback: playback)
                        .transition(.opacity)
                } else if let error = playback.error {
                    VStack(spacing: 16) {
                        Text(error).multilineTextAlignment(.center)
                        Button("再試行") { playback.open(item, source: "retry") }
                            .buttonStyle(.borderedProminent).tint(.teal)
                            .accessibilityIdentifier("videos.retryPlayback")
                    }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.black.opacity(0.85))
                } else if playback.isBuffering {
                    ProgressView("動画を読み込み中").tint(.white)
                        .padding(20).background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
        .animation(.easeInOut(duration: 0.3), value: playback.showsPremiumGate)
    }
}

private struct LearningShortPage: View {
    let item: LearningVideoItem
    let index: Int
    let count: Int
    let next: () -> Void
    let previous: () -> Void
    let safeArea: EdgeInsets
    @ObservedObject var playback: LearningVideoPlayback
    @State private var showsControls = true
    @GestureState private var dragOffset: CGFloat = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            LearningVideoSurface(item: item, playback: playback)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(item.title)
                .accessibilityIdentifier("videos.shortSurface")
                .contentShape(Rectangle())
                .onTapGesture { showsControls.toggle() }
                .simultaneousGesture(DragGesture(minimumDistance: 25)
                    .updating($dragOffset) { value, offset, _ in
                        if abs(value.translation.height) > abs(value.translation.width) { offset = value.translation.height }
                    }
                    .onEnded { value in
                        guard abs(value.translation.height) > abs(value.translation.width),
                              abs(value.translation.height) > 60 else { return }
                        if value.translation.height < 0 { next() } else { previous() }
                    })
                .accessibilityAction(named: showsControls ? "再生操作を隠す" : "再生操作を表示") {
                    showsControls.toggle()
                }
            if playback.item?.id == item.id {
                LearningVideoPlaybackControls(playback: playback, landscape: false, isShort: true,
                                              showsTransport: showsControls,
                                              nextShort: index < count - 1 ? next : nil)
                    .padding(.horizontal, max(16, max(safeArea.leading, safeArea.trailing)))
                    .padding(.bottom, max(12, safeArea.bottom + 4))
                    .padding(.top, showsControls ? 28 : 0)
                    .background(LinearGradient(colors: [.clear, .black.opacity(showsControls ? 0.65 : 0.2)],
                                               startPoint: .top, endPoint: .bottom))
            }
        }
        .foregroundStyle(.white)
        .offset(y: dragOffset * 0.2)
        .onChange(of: item.id) { _ in showsControls = true }
    }
}

/// One active clip, with a vertical gesture independent of playback updates.
struct LearningShortsPager: View {
    let items: [LearningVideoItem]
    @Binding var selection: String
    @ObservedObject var playback: LearningVideoPlayback
    var safeArea: EdgeInsets = EdgeInsets()

    var body: some View {
        if let index = items.firstIndex(where: { $0.id == selection }) {
            LearningShortPage(item: items[index], index: index, count: items.count,
                              next: { move(1) }, previous: { move(-1) }, safeArea: safeArea, playback: playback)
                .contentShape(Rectangle())
                .accessibilityScrollAction { edge in
                    if edge == .bottom { move(1) }
                    if edge == .top { move(-1) }
                }
        }
    }

    private func move(_ delta: Int) {
        guard let index = items.firstIndex(where: { $0.id == selection }),
              items.indices.contains(index + delta) else { return }
        selection = items[index + delta].id
    }
}

/// SwiftUI onDisappear also runs when AVKit covers its parent for fullscreen.
/// UIKit's dismissal state distinguishes closing the lesson from covering it.
private struct LearningVideoPresentationObserver: UIViewControllerRepresentable {
    let onAppear: () -> Void
    let onDismiss: () -> Void
    final class Controller: UIViewController {
        var onAppear: () -> Void = {}
        var onDismiss: () -> Void = {}
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            onAppear()
        }
        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            var controller: UIViewController? = self
            while let current = controller {
                if current.isBeingDismissed {
                    onDismiss()
                    return
                }
                controller = current.parent
            }
        }
    }
    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller()
        controller.onAppear = onAppear
        controller.onDismiss = onDismiss
        controller.view.isUserInteractionEnabled = false
        return controller
    }
    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.onAppear = onAppear
        controller.onDismiss = onDismiss
    }
}
