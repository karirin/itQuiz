import SwiftUI
import UIKit

private struct OtomoTabActiveKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// TabViewは非選択タブを保持するため、表示中のタブから明示的に演出を有効にする。
    var isOtomoTabActive: Bool {
        get { self[OtomoTabActiveKey.self] }
        set { self[OtomoTabActiveKey.self] = newValue }
    }
}

/// 全オトモの待機モーション。元から閉じた目などは呼吸とジャンプだけを使う。
struct HomeOtomoMotion {
    let normalImageName: String
    let normalImage: UIImage

    static func profile(for avatarName: String) -> HomeOtomoMotion? {
        guard !avatarName.isEmpty else { return nil }
        let normalImageName = OtomoArtwork.imageName(for: avatarName)
        guard let normalImage = UIImage(named: normalImageName) else { return nil }
        return HomeOtomoMotion(normalImageName: normalImageName, normalImage: normalImage)
    }
}

/// ある瞬間のオトモの姿勢。絵の下端（足元）を基準に伸び縮み・傾きをかける。
struct HomeOtomoPose: Equatable {
    var scaleX: CGFloat = 1
    var scaleY: CGFloat = 1
    /// 足元から浮いている高さ。絵の大きさに対する割合。
    var lift: CGFloat = 0
    var tiltDegrees: Double = 0

    static let rest = HomeOtomoPose()
}

struct HomeOtomoHop: Equatable {
    enum Kind {
        /// 待機中にときどきする小さな跳ね
        case idle
        /// タップされたときの大きめのジャンプ。跳んでいる間は目を細める。
        case tap
    }

    let kind: Kind
    let start: Date

    var duration: TimeInterval { kind == .tap ? 0.62 : 0.5 }
    private var height: CGFloat { kind == .tap ? 0.16 : 0.05 }

    func progress(at date: Date) -> Double? {
        let p = date.timeIntervalSince(start) / duration
        return (0...1).contains(p) ? p : nil
    }

    /// 溜め（つぶれる）→ 跳ぶ（伸びる）→ 着地（つぶれる）の順に動かす。
    func pose(at date: Date) -> HomeOtomoPose? {
        guard let p = progress(at: date) else { return nil }
        var pose = HomeOtomoPose()
        let squash: CGFloat = kind == .tap ? 0.09 : 0.06
        switch p {
        case ..<0.2:
            let s = CGFloat(sin(p / 0.2 * .pi))
            pose.scaleY = 1 - squash * s
            pose.scaleX = 1 + squash * 0.7 * s
        case ..<0.8:
            let q = (p - 0.2) / 0.6
            pose.lift = height * CGFloat(sin(q * .pi))
            pose.scaleY = 1 + squash * 0.6 * CGFloat(cos(q * .pi))
            pose.scaleX = 1 - squash * 0.4 * CGFloat(cos(q * .pi))
        default:
            let s = CGFloat(sin((p - 0.8) / 0.2 * .pi))
            pose.scaleY = 1 - squash * 0.8 * s
            pose.scaleX = 1 + squash * 0.6 * s
        }
        return pose
    }

    func blinkFrameIndex(at date: Date) -> Int {
        guard kind == .tap else { return 0 }
        return HomeOtomoBlink(start: start.addingTimeInterval(0.10)).frameIndex(at: date)
    }
}

extension HomeOtomoPose {
    /// 呼吸とゆらゆら。ずっと続く小さな動き。
    static func idle(at date: Date) -> HomeOtomoPose {
        let t = date.timeIntervalSinceReferenceDate
        let breath = CGFloat(sin(t * 2 * .pi / 2.8))
        return HomeOtomoPose(
            scaleX: 1 - 0.008 * breath,
            scaleY: 1 + 0.016 * breath,
            lift: 0,
            tiltDegrees: 1.4 * sin(t * 2 * .pi / 6.5)
        )
    }
}

/// 呼吸・まばたき・ときどき跳ねる。タップするとジャンプする。
struct HomeAnimatedOtomoView: View {
    let avatarName: String
    let motion: HomeOtomoMotion
    let size: CGFloat
    var showsShadow = true
    /// ホームのステージでは透明な下余白を補正し、足先を影に合わせて大きく見せる。
    var groundsArtwork = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isOtomoTabActive) private var isTabActive
    @State private var blink: HomeOtomoBlink?
    @State private var blinkFrames: HomeOtomoBlinkFrames?
    @State private var hop: HomeOtomoHop?
    @State private var isVisible = false
    @State private var reactionTask: Task<Void, Never>?

    private var isMotionActive: Bool {
        isVisible && isTabActive && scenePhase == .active
    }

    private struct IdleTaskID: Equatable {
        let avatarName: String
        let isActive: Bool
        let reduceMotion: Bool
    }

    var body: some View {
        // 視差効果を減らす設定では体は動かさず、まばたきだけにする。
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isMotionActive || (reduceMotion && blink == nil))) { context in
            let date = context.date
            let pose = reduceMotion ? .rest : (hop?.pose(at: date) ?? .idle(at: date))
            let frameIndex = max(blink?.frameIndex(at: date) ?? 0, hop?.blinkFrameIndex(at: date) ?? 0)

            ZStack(alignment: .bottom) {
                if showsShadow {
                    HomeStageShadow(size: size)
                        .scaleEffect(1 - pose.lift * 1.6)
                        .opacity(1 - Double(pose.lift) * 2)
                }

                artworkImage(frameIndex: frameIndex)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: size, height: size)
                    // ネッキー用の足元補正。他のオトモは元画像の配置を保つ。
                    .scaleEffect(groundsArtwork ? 1.2 : 1, anchor: UnitPoint(x: 0.5, y: 0.87))
                    .offset(y: groundsArtwork ? size * 0.105 : 0)
                    .scaleEffect(x: pose.scaleX, y: pose.scaleY, anchor: .bottom)
                    .rotationEffect(.degrees(pose.tiltDegrees), anchor: .bottom)
                    .offset(y: -pose.lift * size)
            }
            // 親の暗黙アニメーションでフレーム間をクロスフェードさせない。
            .transaction { $0.animation = nil }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard isMotionActive, hop?.kind != .tap else { return }
            generateHapticFeedback()
            reactionTask?.cancel()
            reactionTask = Task { @MainActor in
                if reduceMotion {
                    await blinkOnce()
                } else {
                    await performHop(.tap)
                }
            }
        }
        .onAppear { isVisible = true }
        .onDisappear {
            isVisible = false
            stopReaction()
        }
        .onChange(of: isMotionActive) { active in
            if !active { stopReaction() }
        }
        .onChange(of: avatarName) { _ in stopReaction() }
        .task(id: motion.normalImageName) {
            blinkFrames = nil
            let imageName = motion.normalImageName
            let renderTask = Task.detached(priority: .utility) {
                HomeOtomoBlinkFrames.load(imageName: imageName)
            }
            let frames = await withTaskCancellationHandler {
                await renderTask.value
            } onCancel: {
                renderTask.cancel()
            }
            guard !Task.isCancelled else { return }
            blinkFrames = frames
        }
        .task(id: IdleTaskID(avatarName: avatarName, isActive: isMotionActive, reduceMotion: reduceMotion)) {
            guard isMotionActive else { return }
            await runIdleLoop()
        }
    }

    private func artworkImage(frameIndex: Int) -> Image {
        guard let frames = blinkFrames, frames.imageName == motion.normalImageName else {
            return Image(uiImage: motion.normalImage)
        }
        return Image(uiImage: frames.images[frameIndex])
    }

    @MainActor
    private func runIdleLoop() async {
        var cycle = 0
        while !Task.isCancelled {
            do {
                try await Task.sleep(nanoseconds: UInt64(Double.random(in: 2.2...4.6) * 1_000_000_000))
                cycle += 1
                // 4回に1回くらい、まばたきの代わりにぴょんと跳ねる。
                if !reduceMotion, hop == nil, cycle % 4 == 0 {
                    await performHop(.idle)
                    continue
                }
                guard hop?.kind != .tap else { continue }
                await blinkOnce()
                if Bool.random(probability: 0.25) {
                    try await Task.sleep(nanoseconds: 260_000_000)
                    await blinkOnce()
                }
            } catch {
                return
            }
        }
    }

    @MainActor
    private func blinkOnce() async {
        guard !Task.isCancelled, blinkFrames?.imageName == motion.normalImageName, blink == nil else { return }
        let next = HomeOtomoBlink(start: Date())
        blink = next
        try? await Task.sleep(nanoseconds: UInt64(HomeOtomoBlink.duration * 1_000_000_000))
        if blink == next { blink = nil }
    }

    @MainActor
    private func performHop(_ kind: HomeOtomoHop.Kind) async {
        guard !Task.isCancelled else { return }
        let next = HomeOtomoHop(kind: kind, start: Date())
        hop = next
        try? await Task.sleep(nanoseconds: UInt64(next.duration * 1_000_000_000))
        if hop == next { hop = nil }
    }

    private func stopReaction() {
        reactionTask?.cancel()
        reactionTask = nil
        hop = nil
        blink = nil
    }
}

private extension Bool {
    static func random(probability: Double) -> Bool {
        Double.random(in: 0..<1) < probability
    }
}
