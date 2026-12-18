import SwiftUI
import RiveRuntime

/// 会話・キャラクターだけを共通化し、フォームや実際の遷移は呼び出し側に残す。
struct LimeOnboardingView<Details: View, Actions: View>: View {
    let scene: LimeOnboardingScene
    var hour = 20
    var onAdvance: (() -> Void)? = nil
    var onBackgroundTap: (() -> Void)? = nil
    @ViewBuilder let details: () -> Details
    @ViewBuilder let actions: () -> Actions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var player = LimeAnimationPlayer()
    @State private var revealedCount = 0
    @State private var bursts: [Date] = []
    @State private var knockStartedAt: Date?
    @State private var firedCues = Set<Int>()

    private var message: String { scene.message(hour: hour) }
    private var playbackID: String { "\(scene.rawValue)-\(message)-\(reduceMotion)-\(scenePhase)" }

    var body: some View {
        GeometryReader { geometry in
            let isCompactName = scene == .name && geometry.size.height < 450
            let preferredLimeSize: CGFloat = scene == .name
                ? (isCompactName ? 64 : min(270, max(100, geometry.size.height * 0.28)))
                : min(330, max(160, geometry.size.height * 0.36))
            let limeSize = min(preferredLimeSize, max(0, min(460, geometry.size.width) - 48))
            ZStack {
                LinearGradient(colors: [Color(hex: "F0FAF7"), Color(hex: "EEF4FF")], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                    .onTapGesture { onBackgroundTap?() }
                if !reduceMotion, scenePhase == .active, !bursts.isEmpty {
                    LimeCelebrationConfetti(bursts: bursts)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(spacing: 20) {
                            VStack(spacing: 10) {
                                if !isCompactName {
                                    bubble
                                        .padding(.horizontal, 24)
                                        .frame(maxWidth: 460)
                                }
                                // アートボード全体を確保し、身を乗り出したときも胴体と影を切らない。
                                mascot
                                    .frame(width: limeSize, height: limeSize)
                                    .overlay {
                                        if let knockStartedAt, !reduceMotion, scenePhase == .active {
                                            LimeKnockRipples(startedAt: knockStartedAt)
                                                .allowsHitTesting(false).accessibilityHidden(true)
                                        }
                                    }
                                    .frame(maxWidth: .infinity)
                            }
                            .frame(maxWidth: .infinity)
                            if scene != .name {
                                details()
                                    .padding(.horizontal, 24)
                                    .frame(maxWidth: 460)
                            }
                        }
                        .padding(.top, isCompactName ? 4 : 28).padding(.bottom, isCompactName ? 4 : 16)
                        .frame(maxWidth: .infinity, minHeight: scene == .name ? 0 : max(0, geometry.size.height - 130))
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { onBackgroundTap?(); onAdvance?() }
                    .scrollIndicators(.hidden)
                    .scrollDismissesKeyboard(.interactively)
                    VStack(spacing: 8) {
                        if scene == .name { details().padding(.bottom, 8) }
                        actions()
                    }
                        .frame(maxWidth: 460).padding(.horizontal, 24)
                        .padding(.top, 8).padding(.bottom, 16)
                }
            }
        }
        .preferredColorScheme(.light)
        .task(id: playbackID) { await presentSpeech() }
        .onDisappear { player.stop(); bursts = []; knockStartedAt = nil }
        .accessibilityAddTraits(.isModal)
    }

    private var bubble: some View {
        speechText(count: message.count).hidden()
            .overlay { speechText(count: revealedCount) }
            .padding(24)
            .background(.white, in: RoundedRectangle(cornerRadius: 28))
            .overlay(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 3).fill(.white).frame(width: 22, height: 22)
                    .rotationEffect(.degrees(45)).offset(y: 10).accessibilityHidden(true)
            }
            .shadow(color: Color(hex: "23866D").opacity(0.07), radius: 18, y: 8)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(message)
            .accessibilityHint(onAdvance == nil ? "" : "画面または下の次へをタップすると次に進みます")
            .accessibilityIdentifier("onboarding.dialogue.\(scene.rawValue)")
    }

    private func speechText(count: Int) -> some View {
        var content = AttributedString(message)
        content.foregroundColor = Color(hex: scene == .welcome ? "23866D" : "253F49")
        if scene == .introduction {
            for keyword in ["ゲーム感覚", "ITパスポート", "基本情報技術者試験"] {
                if let range = content.range(of: keyword) { content[range].foregroundColor = Color(hex: "23866D") }
            }
        }
        let boundary = content.characters.index(content.startIndex, offsetBy: min(count, message.count))
        content[boundary..<content.endIndex].foregroundColor = .clear
        return Text(content)
            .font(.system(scene == .welcome ? .title3 : .body, design: .rounded, weight: .semibold))
            .lineSpacing(7).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var mascot: some View {
        if let model = player.model {
            model.view().clipped().allowsHitTesting(false).accessibilityHidden(true)
        } else {
            Image("ライム").resizable().scaledToFit().padding(24).accessibilityHidden(true)
        }
    }

    @MainActor private func presentSpeech() async {
        player.stop()
        bursts = []
        knockStartedAt = nil
        guard scenePhase == .active else { return }
        revealedCount = 0
        firedCues = []
        player.onCelebration = { bursts.append(Date()) }
        player.onKnock = { knockStartedAt = Date() }
        if reduceMotion {
            revealedCount = message.count
            player.showStill()
            return
        }
        player.start(rest: scene == .perfect ? "Proud idle" : nil)
        fireCues(prefix: "")
        do {
            try await Task.sleep(nanoseconds: 350_000_000)
            for character in message {
                try Task.checkCancellation()
                revealedCount += 1
                fireCues(prefix: String(message.prefix(revealedCount)))
                let delay: UInt64 = character == "\n" ? 300_000_000 : (character == "、" ? 120_000_000 : 35_000_000)
                try await Task.sleep(nanoseconds: delay)
            }
        } catch { /* 次の会話・バックグラウンド移行時は文字送りを終了する。 */ }
    }

    @MainActor private func fireCues(prefix: String) {
        for (index, cue) in scene.cues.enumerated() where !firedCues.contains(index) {
            guard cue.keyword.map({ prefix.contains($0) }) ?? true else { continue }
            firedCues.insert(index)
            player.enqueue(cue.animation)
        }
    }
}

struct LimeOnboardingButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Color(hex: "23866D"), in: RoundedRectangle(cornerRadius: 18))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// ホームの案内でも、最初の挨拶と同じライムを使う。
struct OpeningLessonSpeech: View {
    @StateObject private var player = LimeAnimationPlayer()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var revealed = 0
    private let message = "ここをタップして、身近なサイバー攻撃について学ぼう！"

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let model = player.model {
                    model.view().frame(width: 76, height: 76)
                } else {
                    Image("ライム").resizable().scaledToFit()
                }
            }
            .frame(width: 54, height: 54)
            .accessibilityHidden(true)
            // 未表示の文字も配置し、改行位置と吹き出しの高さを固定する。
            Text(speech).font(.headline).fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(message)
        }
        .padding(14).background(.white, in: RoundedRectangle(cornerRadius: 20))
        .allowsHitTesting(false)
        .task(id: scenePhase == .active && !reduceMotion) {
            player.stop()
            if reduceMotion {
                revealed = message.count
                player.showStill()
                return
            }
            guard scenePhase == .active else { return }
            player.start(rest: nil)
            guard revealed < message.count else { return }
            player.enqueue("Look down")
            do {
                try await Task.sleep(nanoseconds: 180_000_000)
                for character in message.dropFirst(revealed) {
                    try Task.checkCancellation()
                    revealed += 1
                    try await Task.sleep(nanoseconds: character == "、" ? 150_000_000 : 42_000_000)
                }
                player.enqueue("Invitation hop")
            } catch { return }
        }
        .onDisappear { player.stop() }
    }

    private var speech: AttributedString {
        var text = AttributedString(message)
        let end = text.characters.index(text.startIndex, offsetBy: revealed)
        text[end..<text.endIndex].foregroundColor = .clear
        return text
    }
}

/// 既存のRiveファイルの名前付きアニメーションを、ブラウザと同じIdle→rest→actionの順に重ねる。
/// SDKのconcurrency APIは名前付きLinearAnimationを公開していないため、この部品内だけlegacy APIを使用。
@MainActor
private final class LimeLayeredRiveModel: RiveViewModel {
    var action: RiveLinearAnimationInstance?
    var rest: RiveLinearAnimationInstance?

    override func createRiveView() -> RiveView {
        let view = super.createRiveView()
        view.setPreferredFramesPerSecond(preferredFramesPerSecond: 30)
        return view
    }

    nonisolated override func player(didAdvanceby seconds: Double, riveModel: RiveModel?) {
        // RiveViewのCADisplayLinkはメインスレッドでこのdelegateを呼ぶ。
        MainActor.assumeIsolated {
            _ = rest?.advance(by: seconds)
            _ = action?.advance(by: seconds)
        }
    }
}

@MainActor
private final class LimeAnimationPlayer: ObservableObject {
    let model: LimeLayeredRiveModel?
    var onCelebration: (() -> Void)?
    var onKnock: (() -> Void)?
    private var queue: [String] = []
    private var runner: Task<Void, Never>?

    init() {
        do {
            let source = try RiveModel(fileName: "OnboardingLime", loadCdn: false)
            try source.setArtboard("Lime")
            try source.setAnimation("Idle")
            let loaded = LimeLayeredRiveModel(source, animationName: "Idle", fit: .cover, autoPlay: false)
            loaded.setPreferredFramesPerSecond(preferredFramesPerSecond: 30)
            model = loaded
        } catch { model = nil }
    }

    func start(rest: String?) {
        model?.autoPlay = true
        model?.rest = rest.flatMap { try? model?.riveModel?.artboard.animation(fromName: $0) }
        model?.play(animationName: "Idle", loop: .loop)
    }

    func showStill() {
        model?.autoPlay = false
        model?.rest = nil
        model?.action = nil
        model?.riveModel?.animation?.setTime(0)
        _ = model?.riveModel?.animation?.advance(by: 0)
        model?.pause()
    }

    func enqueue(_ name: String) {
        queue.append(name)
        guard runner == nil else { return }
        runner = Task { @MainActor [weak self] in
            guard let self else { return }
            while !queue.isEmpty, !Task.isCancelled {
                let name = queue.removeFirst()
                if let animation = try? model?.riveModel?.artboard.animation(fromName: name) {
                    animation.setTime(0)
                    model?.action = animation
                    if name == "Celebration hop" { onCelebration?() }
                    if name == "Knock without wink" { onKnock?() }
                    do {
                        try await Task.sleep(nanoseconds: UInt64(animation.effectiveDurationInSeconds() * 1_000_000_000))
                    } catch { return }
                    if name == "Departure hop" {
                        model?.rest = try? model?.riveModel?.artboard.animation(fromName: "Lead idle")
                    }
                }
                model?.action = nil
            }
            runner = nil
        }
    }

    func stop() {
        runner?.cancel(); runner = nil
        queue = []
        onCelebration = nil
        onKnock = nil
        model?.autoPlay = false
        model?.action = nil
        model?.pause()
    }
}
