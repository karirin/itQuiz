#if DEBUG || BASICS_COURSE
import SwiftUI
import CoreHaptics
import RiveRuntime

@MainActor
final class BasicsTreasureSession: ObservableObject, Identifiable {
    let chest: BasicsTreasure
    let still: UIImage?
    let animation: RiveViewModel?
    private let hapticURL: URL
    private var engine: CHHapticEngine?
    private var player: CHHapticPatternPlayer?
    private var respond: ((Bool) -> Void)?
    @Published private(set) var opened = false
    @Published private(set) var failed = false

    init(chest: BasicsTreasure, folder: URL, respond: @escaping (Bool) -> Void) {
        self.chest = chest
        self.respond = respond
        let resource = "chest-" + chest.kind.rawValue
        let artwork = "chest-" + (chest.variant?.rawValue ?? chest.kind.rawValue)
        still = UIImage(contentsOfFile: folder.appendingPathComponent(artwork + ".png").path)
        hapticURL = folder.appendingPathComponent(resource + ".ahap")
        do {
            guard let bundle = Bundle(url: folder) else { animation = nil; return }
            let animationName = chest.variant == nil ? resource : "chest-variants-" + chest.kind.rawValue
            let source = try RiveModel(fileName: animationName, in: bundle, loadCdn: false)
            try source.setArtboard("Treasure")
            try source.setStateMachine("Treasure")
            let model = RiveViewModel(source, stateMachineName: "Treasure", fit: .contain, artboardName: "Treasure")
            if let variant = chest.variant {
                model.setInput("Skin", value: variant.skinInput)
            }
            animation = model
        } catch {
            animation = nil
        }
    }

    func prepare() {
        guard !opened, engine == nil, CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            let engine = try CHHapticEngine()
            engine.playsHapticsOnly = true
            engine.isAutoShutdownEnabled = true
            player = try engine.makePlayer(with: CHHapticPattern(contentsOf: hapticURL))
            self.engine = engine
        } catch { player = nil }
    }

    func open(animated: Bool) {
        guard !opened, respond != nil else { return }
        guard AuthManager.shared.currentUserId == chest.reward.userID,
              ProgressionRewardOutbox.enqueue(chest.reward) else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            failed = true
            return
        }
        AudioManager.shared.playLevelUpSound()
        opened = true
        failed = false
        respond?(true)
        respond = nil
        LearningSyncCoordinator.shared.flush()
        if animated {
            if let input = chest.itemInput { animation?.setInput("Item", value: Float(input)) }
            animation?.triggerInput("Open")
            if let engine, let player {
                do {
                    try engine.start()
                    try player.start(atTime: CHHapticTimeImmediate)
                    return
                } catch { stopFeedback() }
            }
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func stopFeedback() {
        try? player?.stop(atTime: CHHapticTimeImmediate)
        engine?.stop(completionHandler: nil)
        player = nil
        engine = nil
    }

    func finish() {
        animation?.pause()
        stopFeedback()
        respond?(false)
        respond = nil
    }
}

private struct TreasureIntroArtwork: View {
    let still: UIImage
    let chest: BasicsTreasure
    @State private var raised = false

    // Align the map artwork with the closed chest on each 600 × 540 artboard.
    private var restingOffset: CGFloat {
        if chest.variant != nil { return 42 }
        switch chest.kind {
        case .lagoon, .bot: return 32
        case .lime, .bloom, .royal: return 34
        case .sky: return 36
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let width = min(proxy.size.width, proxy.size.height * 600 / 540)
            Image(uiImage: still)
                .resizable().scaledToFit()
                .frame(width: width)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2 + width * restingOffset / 600)
                .offset(y: raised ? -width / 60 : 0)
                .task {
                    // Two round trips end at rest before the crossfade.
                    for step in 0..<4 {
                        withAnimation(.easeInOut(duration: 0.6)) { raised = step.isMultiple(of: 2) }
                        do { try await Task.sleep(nanoseconds: 600_000_000) }
                        catch { return }
                    }
                }
        }
    }
}

struct BasicsTreasureScreen: View {
    @ObservedObject var session: BasicsTreasureSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var revealed = false

    @State private var ready = false
    @State private var pendingOpen = false
    @State private var showingRive = false

    private var animated: Bool { !reduceMotion && session.animation != nil }
    private var variantMotion: Bool { !reduceMotion && session.animation == nil && session.chest.variant != nil }
    private var preparing: Bool { animated && !ready }

    private func requestOpen() {
        if preparing {
            pendingOpen = true
        } else {
            session.open(animated: animated || variantMotion)
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("レッスン \(session.chest.lessonNumber)のごほうび")
                    .font(.subheadline.bold()).foregroundStyle(.secondary)
                Spacer()
                Button {
                    generateHapticFeedback()
                    AudioManager.shared.playSound()
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill").font(.title2).frame(width: 44, height: 44)
                }.accessibilityLabel("閉じる")
            }
            Spacer(minLength: 0)
            Text(session.chest.title).font(.title.bold())
            ZStack {
                if animated, let model = session.animation {
                    if !ready, let still = session.still {
                        TreasureIntroArtwork(still: still, chest: session.chest)
                            .opacity(showingRive ? 0 : 1)
                    }
                    model.view()
                        .allowsHitTesting(false)
                        .opacity(showingRive ? 1 : 0)
                } else if session.opened {
                    Group {
                        if let item = session.chest.reward.items.first {
                            InventoryItemArtworkView(type: item.type, width: 110, height: 110)
                        } else {
                            Image("コイン").resizable().scaledToFit().frame(width: 110)
                        }
                    }
                    .transition(.scale(scale: 0.2).combined(with: .opacity))
                } else if let still = session.still {
                    Image(uiImage: still).resizable().scaledToFit()
                        .transition(.scale(scale: 1.25).combined(with: .opacity))
                }
            }
            .animation(variantMotion ? .spring(response: 0.45, dampingFraction: 0.72) : nil, value: session.opened)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .aspectRatio(600.0/540.0, contentMode: .fit)
            .frame(maxWidth: 420)
            .accessibilityHidden(true)
            .contentShape(Rectangle())
            .onTapGesture { requestOpen() }
            Text(session.failed ? "受け取れませんでした。もう一度お試しください。" : revealed ? session.chest.label : " ")
                .font(.title3.bold()).multilineTextAlignment(.center)
            Spacer(minLength: 0)
            Button {
                if session.opened {
                    generateHapticFeedback()
                    AudioManager.shared.playSound()
                    dismiss()
                } else {
                    requestOpen()
                }
            } label: {
                Text(session.opened ? "受け取り完了" : pendingOpen ? "開封中" : "宝箱を開ける")
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent).tint(.teal)
            .disabled(pendingOpen || (session.opened && !revealed))
        }
        .padding(.horizontal, 22).padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RadialGradient(colors: [SwiftUI.Color.yellow.opacity(0.19), .clear], center: .center, startRadius: 0, endRadius: 240).ignoresSafeArea())
        .questDestination(QuestDestination(.basicsTreasure))
        .onAppear { session.prepare() }
        .task(id: phase == .active && preparing) {
            guard phase == .active, preparing else { return }
            // The Rive exports have a roughly 2.4 s intro including the black tail.
            do {
                if !showingRive {
                    try await Task.sleep(nanoseconds: 2_650_000_000)
                    withAnimation(.easeInOut(duration: 0.2)) { showingRive = true }
                }
                try await Task.sleep(nanoseconds: 200_000_000)
            } catch { return }
            ready = true
        }
        .onChange(of: preparing) { waiting in
            guard !waiting, pendingOpen else { return }
            pendingOpen = false
            session.open(animated: animated || variantMotion)
        }
        .task(id: session.opened) {
            guard session.opened else { return }
            if animated {
                try? await Task.sleep(nanoseconds: session.chest.kind == .bot ? 1_140_000_000 : 930_000_000)
            }
            if variantMotion { try? await Task.sleep(nanoseconds: 450_000_000) }
            guard !Task.isCancelled else { return }
            revealed = true
        }
        .onChange(of: phase) { state in
            if state == .active {
                session.prepare()
                if animated { session.animation?.play() }
            } else {
                session.stopFeedback()
                session.animation?.pause()
            }
        }
        .onDisappear { session.finish() }
    }
}
#endif
