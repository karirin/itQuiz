import SwiftUI
import UIKit

struct GachaFiveReward: Identifiable {
    let id = UUID()
    let item: GachaManager.Item
    let isNew: Bool

    static func make(items: [GachaManager.Item], ownedNames: Set<String>) -> [Self] {
        var seen = ownedNames
        return items.map { item in
            let isNew = seen.insert(item.name).inserted
            return Self(item: item, isNew: isNew)
        }
    }
}

/// 保存が成功してから演出へ進む。５体の途中で閉じても全結果は付与済み。
struct GachaFiveDrawView: View {
    let manager: GachaManager
    @Environment(\.dismiss) private var dismiss
    @State private var rewards: [GachaFiveReward] = []
    @State private var phase: Phase = .saving
    @State private var didStart = false

    private enum Phase { case saving, animation, result, failed }

    var body: some View {
        ZStack {
            GachaTheme.background.ignoresSafeArea()
            switch phase {
            case .saving:
                ProgressView("５連召喚を準備中…")
                    .tint(GachaTheme.goldLight)
                    .foregroundColor(GachaTheme.text)
            case .animation:
                GachaFiveAnimationView(rewards: rewards) { phase = .result }
            case .result:
                GachaFiveResultView(rewards: rewards, onClose: { dismiss() }, onRetry: retry)
            case .failed:
                VStack(spacing: 24) {
                    Text(manager.isAvailable ? "５連召喚を確定できませんでした" : "開催期間が終了しました")
                        .font(.headline)
                    Text(manager.isAvailable ? "残高と通信状態を確認して再度お試しください。" : "ガチャ一覧に戻って、開催中のガチャをご確認ください。")
                        .multilineTextAlignment(.center)
                    Button("戻る") { dismiss() }
                        .buttonStyle(.borderedProminent)
                        .tint(GachaTheme.gold)
                }
                .foregroundColor(GachaTheme.text)
                .padding(24)
            }
        }
        .interactiveDismissDisabled()
        .interactiveSwipeBackEnabled(phase == .result || phase == .failed, onBack: { dismiss() })
        .onAppear(perform: start)
    }

    private func retry() {
        rewards = []
        phase = .saving
        draw()
    }

    private func start() {
        guard !didStart else { return }
        didStart = true
        draw()
    }

    /// 残高不足や通信失敗は commitGachaResults が false を返し、失敗画面に進む。
    private func draw() {
        guard manager.isAvailable else { phase = .failed; return }
        let auth = AuthManager.shared
        let items = manager.drawFive()
        guard items.count == 5 else { phase = .failed; return }
        let pendingRewards = GachaFiveReward.make(items: items, ownedNames: Set(auth.avatars.map(\.name)))
        let avatars = items.map { Avatar(name: $0.name, attack: $0.attack, health: $0.health, usedFlag: 0, count: 1) }
        auth.commitGachaResults(avatars: avatars, coinCost: manager.gachaCost * 5, limitedEvent: manager.limitedEvent) { success in
            guard success else { phase = .failed; return }
            rewards = pendingRewards
            auth.fetchAvatars {}
            auth.recordGachaUsed(count: 5)
            AudioManager.shared.playSound()
            phase = .animation
        }
    }
}

// MARK: - ５連召喚アニメーション

/// ５連召喚の演出。
/// 1. チャージ：五つの光球が渦を巻いて召喚陣へ集まり、光の筋が吸い込まれ、画面が震える
///    （最高レア度がウルトラレア以上なら途中で召喚陣の色が変わる＝確定演出）
/// 2. 解放：白いフラッシュ・衝撃波・火花、背後で後光が回り始める
/// 3. 開封：１体ずつ光の爆発。ウルトラレア以上は「溜め」→色付きフラッシュ→揺れ→レア度バナー
/// Reduce Motion のときは揺れ・フラッシュ・粒子を出さず、順番に表示するだけにする。
struct GachaFiveAnimationView: View {
    let rewards: [GachaFiveReward]
    let onComplete: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var chargeStart: Date?
    @State private var teaseDate: Date?
    @State private var burstDate: Date?
    @State private var holdIndex: Int?
    @State private var holdDate: Date?
    @State private var revealDates: [Date?] = []
    @State private var revealed = 0
    @State private var finished = false

    private static let chargeDuration: Double = 1.7
    private static let holdDuration: Double = 0.5
    private static let bannerDuration: Double = 1.3

    private var tiers: [Int] { rewards.map { $0.item.rarity.fiveDrawTier } }
    private var topTier: Int { tiers.max() ?? 0 }

    var body: some View {
        ZStack {
            GachaTheme.background.ignoresSafeArea()
            TimelineView(.animation(minimumInterval: nil, paused: finished || reduceMotion)) { context in
                scene(now: context.date)
            }
        }
        .task { await runSequence() }
    }

    // MARK: Layout

    private func scene(now: Date) -> some View {
        let charge = chargeProgress(now: now)
        let flash = flashState(now: now)
        return VStack(spacing: 16) {
            header
            Spacer(minLength: 0)
            GeometryReader { geometry in
                let width = min(geometry.size.width, geometry.size.height, 480)
                stage(now: now, charge: charge, width: width, size: geometry.size)
            }
            .frame(minHeight: 260, maxHeight: 440)
            .offset(shakeOffset(now: now, charge: charge))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("５連召喚、５体中\(revealed)体が出現")
            Text(caption)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(GachaTheme.goldLight)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 16)
        .overlay(
            flash.color
                .opacity(flash.opacity)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        )
    }

    private var header: some View {
        HStack {
            Text("５連召喚")
                .font(GachaFont.display(28, relativeTo: .title))
            Spacer()
            Button("スキップ", action: finish)
                .font(.system(size: 14, weight: .bold))
                .padding(12)
        }
        .foregroundColor(GachaTheme.goldLight)
        .padding(.horizontal, 24)
    }

    private var caption: String {
        if burstDate == nil {
            if teaseDate != nil {
                return topTier >= 4 ? "虹色の光があふれ出す…！！" : "……！？ 強い光を感じる！"
            }
            return "五つの光が集まる…"
        }
        if holdIndex != nil { return "……！" }
        return revealed == 0 ? "召喚！" : "おともが出現！ \(revealed) / 5"
    }

    private func stage(now: Date, charge: Double, width: CGFloat, size: CGSize) -> some View {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let sinceBurst = elapsed(burstDate, now)
        let circleColor = teaseDate != nil ? tierColor(topTier, now: now) : GachaTheme.gold
        let time = reduceMotion ? 0 : now.timeIntervalSinceReferenceDate
        let raysAngle = (time * 12).truncatingRemainder(dividingBy: 360)

        // 大きな装飾がステージより大きくても座標系がずれないよう、固定サイズの土台に重ねる。
        return Color.clear
            .frame(width: size.width, height: size.height)
            .overlay(backdrop(charge: charge, width: width, color: circleColor, sinceBurst: sinceBurst, raysAngle: raysAngle))
            .overlay(effectsLayer(center: center, now: now, charge: charge, width: width, size: size))
            .overlay(orbsLayer(center: center, now: now, charge: charge, width: width, size: size))
            .overlay(rarityBanner(now: now, width: width))
    }

    /// にじみ・後光・召喚陣。ステージより大きくなるので土台の中心に重ねるだけにする。
    private func backdrop(charge: Double, width: CGFloat, color: Color, sinceBurst: Double?, raysAngle: Double) -> some View {
        ZStack {
            // 背後のにじみ（チャージが進むほど強く）
            Circle()
                .fill(RadialGradient(colors: [color.opacity(0.08 + 0.32 * charge), color.opacity(0)],
                                     center: .center, startRadius: 0, endRadius: width * 0.7))
                .frame(width: width * 1.4, height: width * 1.4)

            // 解放後の後光
            if let t = sinceBurst {
                FiveDrawLightRays(count: 16, spread: 0.45)
                    .fill(RadialGradient(colors: [color.opacity(0.4), color.opacity(0)],
                                         center: .center, startRadius: width * 0.05, endRadius: width * 0.75))
                    .frame(width: width * 1.5, height: width * 1.5)
                    .rotationEffect(.degrees(raysAngle))
                    .scaleEffect(CGFloat(0.6 + 0.4 * easeOutCubic(min(1, t / 0.6))))
                    .opacity(min(1, t / 0.4))
            }

            GachaSummoningCircle(size: width * 0.9, color: color)
                .scaleEffect(CGFloat(0.55 + 0.45 * easeOutBack(charge)))
                .shadow(color: color.opacity(0.9), radius: CGFloat(4 + 18 * charge))
        }
        .allowsHitTesting(false)
    }

    private func effectsLayer(center: CGPoint, now: Date, charge: Double, width: CGFloat, size: CGSize) -> some View {
        Canvas { context, _ in
            drawEffects(&context, center: center, now: now, charge: charge, width: width)
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }

    private func orbsLayer(center: CGPoint, now: Date, charge: Double, width: CGFloat, size: CGSize) -> some View {
        ZStack {
            ForEach(Array(rewards.enumerated()), id: \.element.id) { index, reward in
                orb(index: index, reward: reward, size: width * 0.24, now: now)
                    .position(orbPosition(index: index, center: center, width: width, now: now))
                    .opacity(chargeStart == nil ? 0 : min(1, charge * 3))
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func orb(index: Int, reward: GachaFiveReward, size: CGFloat, now: Date) -> some View {
        let tier = tiers[index]
        let color = tierColor(tier, now: now)
        let revealT = elapsed(revealDate(index), now)
        let holding = holdIndex == index
        let time = reduceMotion ? 0 : now.timeIntervalSinceReferenceDate
        let baseColor = (revealT != nil || holding) ? color : GachaTheme.gold
        let raysAngle = (time * 40).truncatingRemainder(dividingBy: 360)
        let glow: CGFloat = revealT != nil ? CGFloat(18 + tier * 5) : (holding ? 24 : 6)

        let scale: CGFloat
        if let t = revealT {
            scale = 1.2 * CGFloat(popScale(t))
        } else if holding {
            let h = min(1, (elapsed(holdDate, now) ?? 0) / Self.holdDuration)
            scale = CGFloat(0.8 + 0.25 * h + 0.06 * sin(time * 40))
        } else {
            scale = CGFloat(0.72 + 0.05 * sin(time * 6 + Double(index)))
        }

        return ZStack {
            if let t = revealT, tier >= 2 {
                FiveDrawLightRays(count: tier >= 4 ? 14 : 10, spread: 0.4)
                    .fill(RadialGradient(colors: [color.opacity(0.85), color.opacity(0)],
                                         center: .center, startRadius: 0, endRadius: size * 1.1))
                    .frame(width: size * 2.2, height: size * 2.2)
                    .rotationEffect(.degrees(raysAngle))
                    .opacity(min(1, t / 0.2) * (tier >= 3 ? 0.9 : 0.55))
            }
            Circle()
                .fill(RadialGradient(colors: [.white, baseColor, baseColor.opacity(0)],
                                     center: .center, startRadius: 0, endRadius: size * 0.65))
                .blur(radius: revealT != nil ? 10 : 3)
            if let t = revealT {
                Image(otomo: reward.item.name)
                    .resizable()
                    .scaledToFit()
                    .padding(4)
                    .opacity(min(1, t / 0.12))
                if reward.isNew {
                    GachaTag(text: "NEW", size: 9)
                        .offset(y: size * 0.55)
                        .opacity(min(1, max(0, (t - 0.3) / 0.2)))
                }
            } else {
                Image(systemName: "sparkles")
                    .font(.system(size: 28))
                    .foregroundColor(.white)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: baseColor, radius: glow)
        .scaleEffect(scale)
    }

    @ViewBuilder
    private func rarityBanner(now: Date, width: CGFloat) -> some View {
        if let hit = bannerHit(now: now) {
            let color = tierColor(tiers[hit.index], now: now)
            let p = hit.elapsed / Self.bannerDuration
            let appear = easeOutBack(min(1, p / 0.25))
            let fade = p > 0.75 ? max(0, 1 - (p - 0.75) / 0.25) : 1
            Text(rewards[hit.index].item.rarity.displayString + "！")
                .font(GachaFont.display(34, relativeTo: .largeTitle))
                .foregroundColor(GachaTheme.goldHighlight)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .shadow(color: color, radius: 12)
                .shadow(color: Color.black.opacity(0.7), radius: 0, x: 0, y: 3)
                .padding(.vertical, 12)
                .frame(width: width * 1.1)
                .background(
                    LinearGradient(colors: [Color.black.opacity(0), Color.black.opacity(0.8), Color.black.opacity(0.8), Color.black.opacity(0)],
                                   startPoint: .leading, endPoint: .trailing)
                )
                .overlay(
                    VStack {
                        Rectangle().fill(color).frame(height: 2)
                        Spacer(minLength: 0)
                        Rectangle().fill(color).frame(height: 2)
                    }
                )
                .scaleEffect(CGFloat(2 - appear))
                .opacity(min(1, p / 0.1) * fade)
                .allowsHitTesting(false)
        }
    }

    // MARK: Effects (Canvas)

    private func drawEffects(_ context: inout GraphicsContext, center: CGPoint, now: Date, charge: Double, width: CGFloat) {
        guard !reduceMotion else { return }
        context.blendMode = .plusLighter
        let time = now.timeIntervalSinceReferenceDate
        let w = Double(width)
        let chargeColor = teaseDate != nil ? tierColor(topTier, now: now) : GachaTheme.goldLight

        // 1. チャージ：外から吸い込まれる光の筋
        if burstDate == nil, chargeStart != nil {
            streaks(&context, origin: center, count: 40, outer: w * 0.85, inner: w * 0.15,
                    length: w * (0.05 + 0.10 * charge), strength: charge, time: time, seed: 1, color: chargeColor)
        }

        // 2. 解放：中心からの衝撃波と火花
        if let t = elapsed(burstDate, now) {
            for (delay, lineWidth) in [(0.0, 14.0), (0.12, 6.0)] {
                let p = (t - delay) / 0.8
                if p > 0 && p < 1 {
                    ring(&context, center: center, radius: w * (0.08 + 0.75 * easeOutCubic(p)),
                         lineWidth: lineWidth * (1 - p), color: Color.white.opacity(1 - p))
                }
            }
            sparks(&context, origin: center, t: t, duration: 1.1, count: 48,
                   distance: w * 0.7, seed: 991, color: chargeColor)
        }

        // 3. 溜め：光球へ吸い込まれる筋
        if let index = holdIndex, let t = elapsed(holdDate, now) {
            let origin = orbPosition(index: index, center: center, width: width, now: now)
            streaks(&context, origin: origin, count: 24, outer: w * 0.4, inner: w * 0.08,
                    length: w * 0.06, strength: min(1, t / Self.holdDuration), time: time * 1.6,
                    seed: 57, color: tierColor(tiers[index], now: now))
        }

        // 4. 開封：各光球の衝撃波と火花
        for index in rewards.indices {
            guard let t = elapsed(revealDate(index), now), t < 1.5 else { continue }
            let tier = Double(tiers[index])
            let color = tierColor(tiers[index], now: now)
            let origin = orbPosition(index: index, center: center, width: width, now: now)
            let ringP = t / 0.6
            if ringP < 1 {
                ring(&context, center: origin, radius: w * (0.05 + (0.18 + 0.06 * tier) * easeOutCubic(ringP)),
                     lineWidth: (4 + 2 * tier) * (1 - ringP), color: color.opacity(1 - ringP))
            }
            sparks(&context, origin: origin, t: t, duration: 0.9 + 0.12 * tier, count: 14 + tiers[index] * 9,
                   distance: w * (0.16 + 0.07 * tier), seed: index * 31 + 7, color: color)
        }
    }

    private func streaks(_ context: inout GraphicsContext, origin: CGPoint, count: Int, outer: Double, inner: Double,
                         length: Double, strength: Double, time: Double, seed: Int, color: Color) {
        for k in 0..<count {
            let angle = noise(seed + k, 1) * 2 * Double.pi
            let phase = (time * (0.8 + noise(seed + k, 2) * 0.8) + noise(seed + k, 3)).truncatingRemainder(dividingBy: 1)
            let r = outer - (outer - inner) * phase
            var path = Path()
            path.move(to: polar(origin, angle: angle, radius: r + length))
            path.addLine(to: polar(origin, angle: angle, radius: r))
            context.stroke(path, with: .color(color.opacity(strength * phase * 0.9)),
                           style: StrokeStyle(lineWidth: CGFloat(1 + 1.5 * strength), lineCap: .round))
        }
    }

    private func sparks(_ context: inout GraphicsContext, origin: CGPoint, t: Double, duration: Double,
                        count: Int, distance: Double, seed: Int, color: Color) {
        let p = t / duration
        guard p > 0, p < 1 else { return }
        let travel = easeOutCubic(p)
        for k in 0..<count {
            let angle = noise(seed + k, 11) * 2 * Double.pi
            let speed = 0.45 + noise(seed + k, 12) * 0.55
            var position = polar(origin, angle: angle, radius: distance * speed * travel)
            position.y += CGFloat(18 * p * p) // 軽い重力
            let radius = CGFloat((1.5 + noise(seed + k, 13) * 3) * (1 - p))
            let halo = CGRect(x: position.x - radius * 2, y: position.y - radius * 2, width: radius * 4, height: radius * 4)
            let core = CGRect(x: position.x - radius, y: position.y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: halo), with: .color(color.opacity(0.55 * (1 - p))))
            context.fill(Path(ellipseIn: core), with: .color(Color.white.opacity(1 - p)))
        }
    }

    private func ring(_ context: inout GraphicsContext, center: CGPoint, radius: Double, lineWidth: Double, color: Color) {
        let r = CGFloat(radius)
        let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
        context.stroke(Path(ellipseIn: rect), with: .color(color), lineWidth: CGFloat(max(0, lineWidth)))
    }

    // MARK: Timeline values

    private func elapsed(_ date: Date?, _ now: Date) -> Double? {
        guard let date = date else { return nil }
        if reduceMotion { return 999 }
        return max(0, now.timeIntervalSince(date))
    }

    private func revealDate(_ index: Int) -> Date? {
        index < revealDates.count ? revealDates[index] : nil
    }

    private func chargeProgress(now: Date) -> Double {
        guard let t = elapsed(chargeStart, now) else { return 0 }
        return min(1, t / Self.chargeDuration)
    }

    private func orbPosition(index: Int, center: CGPoint, width: CGFloat, now: Date) -> CGPoint {
        let eased = easeOutCubic(chargeProgress(now: now))
        let swirl = (1 - eased) * 3 * Double.pi            // 1.5周の渦を巻いて集まる
        let drift = reduceMotion ? 0 : (elapsed(burstDate, now) ?? 0) * 0.12 // 解放後はゆっくり回る
        let count = Double(max(rewards.count, 1))
        let angle = Double(index) * 2 * Double.pi / count - Double.pi / 2 + swirl + drift
        return polar(center, angle: angle, radius: Double(width) * (0.62 - 0.32 * eased))
    }

    private func bannerHit(now: Date) -> (index: Int, elapsed: Double)? {
        for index in rewards.indices.reversed() where tiers[index] >= 3 {
            if let t = elapsed(revealDate(index), now), t < Self.bannerDuration {
                return (index, t)
            }
        }
        return nil
    }

    private func flashState(now: Date) -> (color: Color, opacity: Double) {
        guard !reduceMotion else { return (Color.white, 0) }
        var result: (color: Color, opacity: Double) = (Color.white, 0)
        if let t = elapsed(teaseDate, now), t < 0.3 {
            result = (tierColor(topTier, now: now), 0.45 * (1 - t / 0.3))
        }
        if let t = elapsed(burstDate, now), t < 0.55 {
            let opacity = 0.9 * (1 - t / 0.55)
            if opacity > result.opacity { result = (Color.white, opacity) }
        }
        for index in rewards.indices where tiers[index] >= 3 {
            if let t = elapsed(revealDate(index), now), t < 0.45 {
                let opacity = (tiers[index] >= 4 ? 0.75 : 0.55) * (1 - t / 0.45)
                if opacity > result.opacity { result = (tierColor(tiers[index], now: now), opacity) }
            }
        }
        return result
    }

    private func shakeOffset(now: Date, charge: Double) -> CGSize {
        guard !reduceMotion else { return .zero }
        var amplitude: Double = 0
        if burstDate == nil, charge > 0.5 {
            amplitude = (charge - 0.5) * 2 * (teaseDate != nil ? 5 : 2.5)
        }
        if let t = elapsed(burstDate, now), t < 0.45 {
            amplitude = max(amplitude, 10 * (1 - t / 0.45))
        }
        if holdIndex != nil { amplitude = max(amplitude, 2.5) }
        for index in rewards.indices where tiers[index] >= 3 {
            if let t = elapsed(revealDate(index), now), t < 0.5 {
                amplitude = max(amplitude, 12 * (1 - t / 0.5))
            }
        }
        let time = now.timeIntervalSinceReferenceDate
        return CGSize(width: CGFloat(sin(time * 73) * amplitude), height: CGFloat(cos(time * 57) * amplitude * 0.6))
    }

    /// レア度ごとの演出色（銀→青→紫→金→虹）。
    private func tierColor(_ tier: Int, now: Date) -> Color {
        switch tier {
        case 0: return Color(hex: "D3D9E2")
        case 1: return Color(hex: "4FB3FF")
        case 2: return Color(hex: "C77DFF")
        case 3: return Color(hex: "FFB627")
        default:
            let hue = reduceMotion ? 0.12 : (now.timeIntervalSinceReferenceDate * 0.4).truncatingRemainder(dividingBy: 1)
            return Color(hue: hue, saturation: 0.6, brightness: 1)
        }
    }

    // MARK: Sequence

    @MainActor
    private func runSequence() async {
        guard chargeStart == nil else { return }
        revealDates = Array(repeating: nil, count: rewards.count)
        chargeStart = Date()
        haptic(.light)

        if topTier >= 3 {
            guard await pause(reduceMotion ? 0.1 : Self.chargeDuration * 0.55) else { return }
            teaseDate = Date() // 確定演出：召喚陣の色が変わる
            haptic(.heavy)
            guard await pause(reduceMotion ? 0.05 : Self.chargeDuration * 0.45) else { return }
        } else {
            guard await pause(reduceMotion ? 0.15 : Self.chargeDuration) else { return }
        }

        burstDate = Date()
        haptic(.heavy)
        guard await pause(reduceMotion ? 0.1 : 0.7) else { return }

        for index in rewards.indices {
            let tier = tiers[index]
            if tier >= 3 && !reduceMotion {
                holdIndex = index
                holdDate = Date()
                guard await pause(Self.holdDuration) else { return }
            }
            holdIndex = nil
            revealDates[index] = Date()
            revealed = index + 1
            revealHaptic(tier)
            if index == rewards.count - 1 { break }
            let wait = tier >= 3 ? 1.1 : 0.55 + 0.05 * Double(tier)
            guard await pause(reduceMotion ? 0.12 : wait) else { return }
        }
        guard await pause(reduceMotion ? 0.2 : 1.3) else { return }
        finish()
    }

    @MainActor
    private func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        guard !reduceMotion else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    @MainActor
    private func revealHaptic(_ tier: Int) {
        guard !reduceMotion else { return }
        switch tier {
        case 0, 1: haptic(.light)
        case 2: haptic(.medium)
        default:
            haptic(.heavy)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    private func pause(_ seconds: Double) async -> Bool {
        do { try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }
        catch { return false }
        return !Task.isCancelled && !finished
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        onComplete()
    }
}

// MARK: - Helpers

private extension GachaRarity {
    /// ５連演出の強さ（0:ノーマル / 1:レア / 2:スーパーレア / 3:ウルトラレア / 4:レジェンド以上）。
    var fiveDrawTier: Int {
        switch self {
        case .normal:
            return 0
        case .rare, .Rrare, .mekaRare, .godRare, .guardianRare, .deepSeaRare:
            return 1
        case .superRare, .RsuperRare, .mekaSuperRare, .godSuperRare, .guardianSuperRare, .deepSeaSuperRare:
            return 2
        case .ultraRare, .RultraRare, .mekaUltraRare, .godUltraRare, .guardianUltraRare, .deepSeaUltraRare:
            return 3
        case .legendRare, .mekaLegendRare, .godLegendRare, .guardianLegendRare, .deepSeaLegendRare,
             .godMythicRare, .guardianUltimateRare, .deepSeaUltimateRare:
            return 4
        }
    }
}

/// 中心から放射状に伸びる光の帯。
private struct FiveDrawLightRays: Shape {
    var count: Int = 12
    /// 帯の太さ（1 で隙間なし）。
    var spread: Double = 0.5

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = Double(min(rect.width, rect.height)) / 2
        let step = 2 * Double.pi / Double(max(count, 1))
        var path = Path()
        for i in 0..<count {
            let start = Double(i) * step
            path.move(to: center)
            path.addLine(to: polar(center, angle: start, radius: radius))
            path.addLine(to: polar(center, angle: start + step * spread, radius: radius))
            path.closeSubpath()
        }
        return path
    }
}

private func polar(_ origin: CGPoint, angle: Double, radius: Double) -> CGPoint {
    CGPoint(x: origin.x + CGFloat(cos(angle) * radius), y: origin.y + CGFloat(sin(angle) * radius))
}

/// 決定的な疑似乱数（0..<1）。毎フレーム同じ粒子配置を再現するために使う。
private func noise(_ index: Int, _ salt: Int) -> Double {
    let x = sin(Double(index) * 12.9898 + Double(salt) * 78.233) * 43758.5453
    return x - floor(x)
}

private func easeOutCubic(_ p: Double) -> Double {
    let q = 1 - min(max(p, 0), 1)
    return 1 - q * q * q
}

private func easeOutBack(_ p: Double, overshoot s: Double = 1.70158) -> Double {
    let q = min(max(p, 0), 1) - 1
    return 1 + (s + 1) * q * q * q + s * q * q
}

/// 開封時のポップ（小さく出て大きく弾み、元のサイズに戻る）。
private func popScale(_ t: Double) -> Double {
    0.55 + 0.45 * easeOutBack(min(1, t / 0.45), overshoot: 2.6)
}

struct GachaFiveResultView: View {
    let rewards: [GachaFiveReward]
    let onClose: () -> Void
    var onRetry: (() -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("５連召喚 結果")
                    .font(GachaFont.display(28, relativeTo: .title))
                    .foregroundColor(GachaTheme.goldLight)
                Text("５体のおともを獲得しました")
                    .font(.subheadline)
                    .foregroundColor(GachaTheme.textMuted)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                    ForEach(Array(rewards.enumerated()), id: \.element.id) { index, reward in
                        card(reward)
                            .scaleEffect(appeared || reduceMotion ? 1 : 0.6)
                            .opacity(appeared || reduceMotion ? 1 : 0)
                            .animation(
                                reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.6).delay(Double(index) * 0.08),
                                value: appeared
                            )
                    }
                }
                if let onRetry {
                    Button(action: onRetry) {
                        HStack(spacing: 10) {
                            Image(systemName: "sparkles")
                            Text("もう一度５連召喚")
                                .font(GachaFont.display(20, relativeTo: .title3))
                            Image(systemName: "sparkles")
                        }
                        .foregroundColor(GachaTheme.goldButtonText)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 58)
                        .background(GachaGoldButtonBackground(isEnabled: true))
                    }
                    .buttonStyle(ScaleButtonStyle())
                }
                Button(action: onClose) {
                    Text("戻る")
                        .font(.headline)
                        .foregroundColor(onRetry == nil ? GachaTheme.goldButtonText : GachaTheme.goldLight)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 54)
                        .background {
                            if onRetry == nil {
                                GachaGoldButtonBackground(isEnabled: true)
                            } else {
                                RoundedRectangle(cornerRadius: 12).stroke(GachaTheme.gold, lineWidth: 1.5)
                            }
                        }
                }
                .buttonStyle(ScaleButtonStyle())
            }
            .frame(maxWidth: 560)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .background(GachaTheme.background.ignoresSafeArea())
        .onAppear { appeared = true }
    }

    private func card(_ reward: GachaFiveReward) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(reward.item.rarity.displayString)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(GachaTheme.goldLight)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if reward.isNew { GachaTag(text: "NEW", size: 9) }
            }
            Image(otomo: reward.item.name)
                .resizable()
                .scaledToFit()
                .frame(height: 112)
                .shadow(color: reward.item.rarity.gradientColors[0], radius: 12)
                .accessibilityHidden(true)
            Text(reward.item.name)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(GachaTheme.text)
                .lineLimit(2)
                .frame(minHeight: 34)
            Text("攻撃 \(reward.item.attack)  /  HP \(reward.item.health)")
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(GachaTheme.textMuted)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(GachaTheme.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(reward.item.rarity.gradientColors[0], lineWidth: reward.item.rarity.fiveDrawTier >= 3 ? 2 : 1))
        .shadow(color: reward.item.rarity.fiveDrawTier >= 3 ? reward.item.rarity.gradientColors[0] : .clear, radius: 10)
        .accessibilityElement(children: .combine)
    }
}
