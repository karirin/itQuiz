import SwiftUI
import RiveRuntime

// RiveRuntime にも Color があるため、このファイルでは SwiftUI の Color を使う。
private typealias Color = SwiftUI.Color

// MARK: - モーションの種類と選び方

/// LoginBonusLime.riv に入っているログインボーナス用のモーション。
enum LoginBonusLimeMotionID: String, CaseIterable {
    case pop, stretch, flap, bow, squish
    case coinCatch = "catch"
    case stomp, twirl, triple, groove, charge, crown

    /// 通常日にランダムで選ぶ動き。
    static let daily: [LoginBonusLimeMotionID] = [.pop, .stretch, .flap, .bow, .squish]
    static let lastDailyKey = "loginBonus.lastDailyLimeMotion"

    /// 節目の動き。大きい節目を優先する（100 → 50 → 30 → 20 → 10 → 5）。
    static func milestone(for day: Int) -> LoginBonusLimeMotionID? {
        guard day > 0 else { return nil }
        if day % 100 == 0 { return .crown }
        if day % 50 == 0 { return .charge }
        if day % 30 == 0 { return .groove }
        if day % 20 == 0 { return .triple }
        if day % 10 == 0 { return .twirl }
        if day % 5 == 0 { return .stomp }
        return nil
    }

    /// 節目ならその動き、通常日なら前回と違う動きをランダムに選ぶ。
    static func forLogin<R: RandomNumberGenerator>(day: Int, previousDaily: LoginBonusLimeMotionID?,
                                                   using generator: inout R) -> LoginBonusLimeMotionID {
        if let milestone = milestone(for: day) { return milestone }
        let candidates = daily.filter { $0 != previousDaily }
        return candidates.randomElement(using: &generator) ?? .pop
    }

    /// 端末に前回の通常日の動きを記録しながら選ぶ。
    static func forLogin(day: Int, defaults: UserDefaults = .standard) -> LoginBonusLimeMotionID {
        var generator = SystemRandomNumberGenerator()
        let previous = defaults.string(forKey: lastDailyKey).flatMap(LoginBonusLimeMotionID.init(rawValue:))
        let chosen = forLogin(day: day, previousDaily: previous, using: &generator)
        if daily.contains(chosen) { defaults.set(chosen.rawValue, forKey: lastDailyKey) }
        return chosen
    }
}

/// 演出のきっかけ（Rive の動きと同じ時刻に、紙吹雪やスタンプを出す）。
struct LoginBonusLimeCue {
    enum Effect {
        case stamp, stampnow, claim, coinbonk, dust, sparkle, stomp, burst, trail, cannons, wink, note, shimmy, pop
        case charge, shock, firework, rain, glint, crownland, rays, raysboost, goldburst
    }

    let t: Double
    let effect: Effect
    var count = 0
    var size = 1.0
    var side = 0.0
    var until = 0.0
    var duration = 0.0
    var gold = false
    let center: CGPoint
    let feet: CGPoint
    var crown: CGPoint? = nil
    var points: [CGPoint] = []
}

struct LoginBonusLimeMotion {
    let id: LoginBonusLimeMotionID
    let riveName: String
    let duration: Double
    /// 待機中のライムの中心（アートボード座標）。
    let rest: CGPoint
    let cues: [LoginBonusLimeCue]

    static func motion(_ id: LoginBonusLimeMotionID) -> LoginBonusLimeMotion {
        all.first { $0.id == id } ?? all[0]
    }

    /// 今日のスタンプを押す時刻。
    var stampTime: Double? { cues.first { $0.effect == .stamp || $0.effect == .stampnow }?.t }
    /// 画面を揺らす時刻と強さ。
    var shakes: [(time: Double, amount: CGFloat)] {
        cues.compactMap { cue in
            switch cue.effect {
            case .stomp: return (cue.t, 5)
            case .shock: return (cue.t, 7)
            default: return nil
            }
        }
    }
}

// MARK: - Rive の再生

/// 待機（Idle）の上に、名前付きのモーションを重ねて再生する。
/// SDK の concurrency API は名前付き LinearAnimation を公開していないため、LimeOnboardingView と同じく legacy API を使う。
@MainActor
final class LoginBonusLayeredRiveModel: RiveViewModel {
    var action: RiveLinearAnimationInstance?

    override func createRiveView() -> RiveView {
        let view = super.createRiveView()
        view.setPreferredFramesPerSecond(preferredFramesPerSecond: 60)
        return view
    }

    nonisolated override func player(didAdvanceby seconds: Double, riveModel: RiveModel?) {
        // RiveView の CADisplayLink はメインスレッドでこの delegate を呼ぶ。
        MainActor.assumeIsolated {
            _ = action?.advance(by: seconds)
        }
    }
}

@MainActor
final class LoginBonusLimePlayer: ObservableObject {
    let model: LoginBonusLayeredRiveModel?
    private var clearTask: Task<Void, Never>?

    init() {
        do {
            let source = try RiveModel(fileName: "LoginBonusLime", loadCdn: false)
            try source.setArtboard("Lime")
            try source.setAnimation("Idle")
            let loaded = LoginBonusLayeredRiveModel(source, animationName: "Idle", fit: .contain, autoPlay: false)
            loaded.setPreferredFramesPerSecond(preferredFramesPerSecond: 60)
            model = loaded
        } catch {
            model = nil
        }
    }

    func play(_ motion: LoginBonusLimeMotion) {
        clearTask?.cancel()
        guard let model, let animation = try? model.riveModel?.artboard.animation(fromName: motion.riveName) else { return }
        animation.setTime(0)
        model.action = animation
        model.autoPlay = true
        model.play(animationName: "Idle", loop: .loop)
        clearTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64((motion.duration + 0.1) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            // 最後のフレームの値（王冠など）は残したまま、待機の動きだけに戻す。
            self?.model?.action = nil
        }
    }

    /// 動きを最後まで進めて止める（演出を飛ばす・視差効果を減らす設定のとき）。
    func showEnd(of motion: LoginBonusLimeMotion, keepIdle: Bool) {
        clearTask?.cancel()
        guard let model, let animation = try? model.riveModel?.artboard.animation(fromName: motion.riveName) else { return }
        animation.setTime(Float(motion.duration))
        _ = animation.advance(by: 0)
        model.action = nil
        if keepIdle {
            model.autoPlay = true
            model.play(animationName: "Idle", loop: .loop)
        } else {
            model.riveModel?.animation?.setTime(0)
            _ = model.riveModel?.animation?.advance(by: 0)
            model.pause()
        }
    }

    func stop() {
        clearTask?.cancel()
        model?.action = nil
        model?.pause()
    }
}

// MARK: - 紙吹雪・星などの演出

/// Rive のモーションと同じ時刻に、キューに沿ってパーティクルを出す。
/// Canvas の描画ごとに update を呼び、状態はこのクラスの中だけで持つ（SwiftUI の状態は変えない）。
final class LoginBonusEffects {
    private enum Kind { case rect, star, dot, twinkle, puff, ring, flash, note, seek, coin }

    private struct Particle {
        var kind: Kind
        var x: CGFloat, y: CGFloat
        var vx: CGFloat = 0, vy: CGFloat = 0, g: CGFloat = 0, drag: CGFloat = 0
        var rot: CGFloat = 0, vr: CGFloat = 0
        var life: Double = 1, age: Double = 0, delay: Double = 0
        var size: CGFloat = 8
        var color: Color = LoginBonusEffects.ink
        var sway: CGFloat = 0, swayF: CGFloat = 3, phase: CGFloat = .random(in: 0...6)
        var r0: CGFloat = 0, r1: CGFloat = 0, width: CGFloat = 2, flat: CGFloat = 0.3
        var glyph = "♪", shrink = false, charge = false
        var from = CGPoint.zero, to = CGPoint.zero, path = false
    }

    private static let ink = Color(hex: "3B3226")
    private static let confetti = ["FFC93C", "F26B4F", "6BB8E8", "F4A0B6", "6CC2A6", "FFF8E9"].map { Color(hex: $0) }
    private static let gold = ["FFC93C", "F5B323", "FFE08A", "FFF3C4", "E9A21B", "F26B4F"].map { Color(hex: $0) }

    private var particles: [Particle] = []
    private var motion: LoginBonusLimeMotion?
    private var startedAt: Date?
    private var lastUpdate: Date?
    private var elapsed: Double = 0
    private var fired = Set<Int>()
    private var chargeUntil: Double?
    private var glint: (cue: LoginBonusLimeCue, next: Double)?
    private var rays: (start: Double, until: Double, boost: Double, rot: Double)?
    /// アートボード（600×600）→ 画面座標の変換。
    var limeFrame: CGRect = .zero
    var screenSize: CGSize = .zero
    var stampFrame: CGRect = .zero
    var hasRays: Bool { rays != nil }

    func start(_ motion: LoginBonusLimeMotion, at date: Date) {
        self.motion = motion
        startedAt = date
        lastUpdate = date
        elapsed = 0
        fired = []
        particles = []
        chargeUntil = nil
        glint = nil
        rays = nil
    }

    /// 演出を最後まで飛ばす（パーティクルは出さない）。
    func skip() {
        guard let motion else { return }
        fired = Set(motion.cues.indices)
        particles = []
        chargeUntil = nil
        glint = nil
        rays = nil
        elapsed = motion.duration
    }

    func stop() {
        motion = nil
        particles = []
        rays = nil
    }

    var isIdle: Bool { motion == nil || (elapsed > (motion?.duration ?? 0) + 3 && particles.isEmpty && rays == nil) }

    private func point(_ p: CGPoint) -> CGPoint {
        CGPoint(x: limeFrame.minX + p.x / 600 * limeFrame.width, y: limeFrame.minY + p.y / 600 * limeFrame.height)
    }
    private var scale: CGFloat { max(0.5, limeFrame.width / 400) }

    func update(now: Date) {
        guard let motion, let last = lastUpdate else { return }
        let dt = min(0.05, max(0, now.timeIntervalSince(last)))
        lastUpdate = now
        let previous = elapsed
        elapsed += dt
        for (index, cue) in motion.cues.enumerated() where !fired.contains(index) && cue.t <= elapsed && cue.t >= previous - 0.0001 {
            fired.insert(index)
            fire(cue)
        }
        if let until = chargeUntil {
            if elapsed >= until {
                chargeUntil = nil
                particles.removeAll { $0.charge }
            } else if let cue = motion.cues.first(where: { $0.effect == .charge }) {
                let c = point(cue.center)
                for _ in 0..<2 {
                    let a = CGFloat.random(in: 0...(2 * .pi)), r = CGFloat.random(in: 140...190) * scale
                    var p = Particle(kind: .seek, x: c.x, y: c.y)
                    p.from = CGPoint(x: c.x + cos(a) * r, y: c.y + 20 * scale + sin(a) * r * 0.8)
                    p.to = CGPoint(x: c.x, y: c.y + 30 * scale)
                    p.life = .random(in: 0.45...0.65)
                    p.size = .random(in: 3...5.5) * scale
                    p.color = [Self.gold[0], Self.gold[3], Self.confetti[3]].randomElement()!
                    p.charge = true
                    p.path = true
                    particles.append(p)
                }
            }
        }
        if var g = glint {
            if elapsed > g.cue.until {
                glint = nil
            } else if elapsed >= g.next {
                let index = min(g.cue.points.count - 1, max(0, Int((elapsed - g.cue.t) / 0.2)))
                let c = point(g.cue.points.isEmpty ? (g.cue.crown ?? g.cue.center) : g.cue.points[index])
                twinkle(c.x + .random(in: -44...44) * scale, c.y + .random(in: -34...18) * scale, .random(in: 8...13))
                g.next += 0.22
                glint = g
            }
        }
        if var r = rays {
            r.rot += dt * (0.22 + r.boost * 0.25)
            if r.boost > 0.6 { r.boost = max(0.6, r.boost - dt * 0.12) }
            rays = elapsed > r.until + 0.9 ? nil : r
        }
        for i in particles.indices {
            particles[i].age += dt
            let a = particles[i].age - particles[i].delay
            guard a >= 0 else { continue }
            if particles[i].drag > 0 {
                let f = CGFloat(exp(-Double(particles[i].drag) * dt))
                particles[i].vx *= f
                particles[i].vy *= f
            }
            particles[i].vy += particles[i].g * dt
            particles[i].x += particles[i].vx * dt
            particles[i].y += particles[i].vy * dt
            particles[i].rot += particles[i].vr * dt
            if particles[i].path {
                let k = CGFloat(min(1, a / particles[i].life)), e = k * k
                particles[i].x = particles[i].from.x + (particles[i].to.x - particles[i].from.x) * e
                particles[i].y = particles[i].from.y + (particles[i].to.y - particles[i].from.y) * e
            }
        }
        particles.removeAll { $0.age - $0.delay >= $0.life || $0.y > screenSize.height + 40 }
    }

    // MARK: 発生

    private func fire(_ cue: LoginBonusLimeCue) {
        let s = scale
        switch cue.effect {
        case .stamp, .stampnow, .raysboost:
            if cue.effect == .raysboost, var r = rays { r.boost = 1; rays = r }
        case .sparkle:
            let c = point(cue.center)
            for i in 0..<cue.count {
                let a = CGFloat.random(in: (-0.95 * .pi)...(-0.05 * .pi)), r = CGFloat.random(in: 88...128) * s
                twinkle(c.x + cos(a) * r, c.y + sin(a) * r * 0.85, .random(in: 9...15), delay: Double(i) * 0.05)
            }
        case .dust:
            dust(at: point(cue.feet), size: cue.size)
        case .stomp:
            let f = point(cue.feet)
            ring(f, from: 24, to: 130, life: 0.42, width: 3)
            dust(at: f, size: 1.15)
        case .burst:
            let f = point(cue.feet)
            for i in 0..<cue.count {
                let side: CGFloat = i % 2 == 0 ? -1 : 1
                let angle = side > 0 ? CGFloat.random(in: -1.35 ... -0.45) : CGFloat.random(in: -2.7 ... -1.8)
                confetti(f.x + side * .random(in: 85...120) * s, f.y - 14 * s, angle: angle, speed: .random(in: 260...460) * s, palette: Self.confetti)
            }
        case .trail:
            let c = point(cue.center)
            for _ in 0..<2 {
                var p = Particle(kind: .star, x: c.x + .random(in: -30...30) * s, y: c.y + .random(in: -30...30) * s)
                p.vx = .random(in: -30...30); p.vy = .random(in: -40...10); p.life = 0.6
                p.size = .random(in: 7...11) * s; p.color = [Self.gold[0], Self.gold[3], Self.confetti[3]].randomElement()!
                p.vr = .random(in: -4...4); p.shrink = true
                particles.append(p)
            }
            twinkle(c.x + .random(in: -40...40) * s, c.y + .random(in: -40...20) * s, 11, life: 0.45)
        case .cannons:
            let y = limeFrame.minY + 545 / 600 * limeFrame.height
            for side in [CGFloat(-1), 1] {
                let x = side < 0 ? CGFloat(18) : screenSize.width - 18
                for _ in 0..<(cue.count / 2) {
                    let angle = side < 0 ? CGFloat.random(in: -1.45 ... -0.95) : CGFloat.random(in: -2.2 ... -1.7)
                    confetti(x, y, angle: angle, speed: .random(in: 430...660), palette: Self.confetti,
                             delay: .random(in: 0...0.12), life: .random(in: 1.8...2.4))
                }
            }
        case .wink:
            let c = point(cue.center)
            let side: CGFloat = motion?.id == .twirl ? 1 : -1
            twinkle(c.x + side * 66 * s, c.y - 46 * s, 22, life: 0.65)
            twinkle(c.x + side * 88 * s, c.y - 70 * s, 10, life: 0.5, delay: 0.08, color: Self.gold[3])
        case .note:
            let c = point(cue.center)
            var p = Particle(kind: .note, x: c.x + CGFloat(cue.side) * 92 * s, y: c.y - 24 * s)
            p.vx = CGFloat(cue.side) * 24; p.vy = -78; p.life = 0.95; p.size = 26; p.sway = 10; p.swayF = 6
            p.glyph = Bool.random() ? "♪" : "♫"
            particles.append(p)
            twinkle(c.x - CGFloat(cue.side) * 80 * s, c.y - 60 * s, 10, life: 0.45, delay: 0.06)
        case .shimmy:
            let c = point(cue.center)
            for i in 0..<7 {
                let a = CGFloat.random(in: 0...(2 * .pi))
                twinkle(c.x + cos(a) * .random(in: 70...105) * s, c.y + sin(a) * .random(in: 55...85) * s,
                        .random(in: 7...12), life: 0.4, delay: Double(i) * 0.06)
            }
        case .pop:
            let c = point(cue.center)
            for i in 0..<cue.count {
                let side: CGFloat = i % 2 == 0 ? -1 : 1
                let angle = side > 0 ? CGFloat.random(in: -1.4 ... -0.35) : CGFloat.random(in: -2.8 ... -1.75)
                confetti(c.x + side * .random(in: 70...105) * s, c.y - CGFloat.random(in: 20...70) * s, angle: angle,
                         speed: .random(in: 220...430) * s, palette: Self.confetti, gravity: 520)
            }
        case .charge:
            chargeUntil = cue.until
        case .shock:
            let f = point(cue.feet)
            ring(f, from: 30, to: 190, life: 0.5, width: 3.5)
            ring(f, from: 20, to: 130, life: 0.42, width: 2, delay: 0.08)
            dust(at: f, size: 1.4)
        case .firework, .goldburst:
            let c = point(cue.center)
            let palette = cue.effect == .goldburst ? Self.gold : Self.confetti
            var flash = Particle(kind: .flash, x: c.x, y: c.y)
            flash.size = (cue.effect == .goldburst ? 160 : 120) * s
            flash.life = 0.24
            particles.append(flash)
            for _ in 0..<cue.count {
                let a = CGFloat.random(in: 0...(2 * .pi)), speed = CGFloat.random(in: 170...470) * s
                let x = c.x + cos(a) * 108 * s, y = c.y + sin(a) * 96 * s
                if Int.random(in: 0..<5) == 0 {
                    var p = Particle(kind: .twinkle, x: x, y: y)
                    p.vx = cos(a) * speed * 0.8; p.vy = sin(a) * speed * 0.8; p.drag = 2.2
                    p.life = .random(in: 0.7...1.1); p.size = .random(in: 8...14); p.color = palette.randomElement()!
                    particles.append(p)
                } else {
                    confetti(x, y, angle: a, speed: speed, palette: palette, gravity: 280, drag: 1.6,
                             life: .random(in: 1.3...1.9), kind: [Kind.rect, .rect, .star, .dot].randomElement()!)
                }
            }
        case .rain:
            let palette = cue.gold ? Self.gold : Self.confetti
            for _ in 0..<cue.count {
                var p = Particle(kind: Int.random(in: 0..<5) == 0 ? .star : .rect, x: .random(in: 8...(screenSize.width - 8)), y: -16)
                p.vx = .random(in: -20...20); p.vy = .random(in: 95...170); p.delay = .random(in: 0...cue.duration)
                p.life = 5.5; p.size = .random(in: 6...10); p.color = palette.randomElement()!
                p.rot = .random(in: 0...6.28); p.vr = .random(in: -5...5); p.sway = .random(in: 12...26); p.swayF = .random(in: 1.5...3.2)
                particles.append(p)
            }
        case .glint:
            glint = (cue, cue.t)
        case .crownland:
            let c = point(cue.crown ?? cue.center)
            ring(CGPoint(x: c.x, y: c.y + 10 * s), from: 14, to: 70, life: 0.35, width: 2.5, flat: 0.45)
            for i in 0..<8 {
                let a = -CGFloat.pi / 2 + (CGFloat(i) - 3.5) * 0.36
                twinkle(c.x + cos(a) * 52 * s, c.y + sin(a) * 40 * s, .random(in: 9...13), life: 0.5, delay: 0.03 * Double(i))
            }
            twinkle(c.x + 34 * s, c.y - 26 * s, 20, life: 0.7, delay: 0.05, color: Self.gold[3])
        case .rays:
            rays = (cue.t, cue.until, 0, 0)
        case .claim:
            let head = point(cue.center)
            for i in 0..<5 {
                let offset = CGFloat(i - 2)
                let target = CGPoint(x: head.x + offset * 13 * s, y: head.y - (110 + abs(offset) * 5) * s)
                var p = Particle(kind: .coin, x: target.x, y: target.y - 115 * s)
                p.from = CGPoint(x: target.x + offset * 8 * s, y: target.y - 115 * s)
                p.to = target
                p.path = true
                p.delay = 0.1 + Double(abs(offset)) * 0.03
                p.life = 0.53 - p.delay
                p.size = 9 * s
                particles.append(p)
            }
        case .coinbonk:
            let c = point(cue.center)
            let y = c.y - 108 * s
            twinkle(c.x, y - 22 * s, 20, life: 0.55, color: Self.gold[3])
            for i in 0..<5 {
                var p = Particle(kind: .coin, x: c.x + CGFloat(i - 2) * 12 * s, y: y)
                p.vx = CGFloat(i - 2) * .random(in: 50...80); p.vy = -CGFloat.random(in: 160...240); p.g = 900
                p.life = 0.7; p.size = .random(in: 7...9) * s
                particles.append(p)
            }
        }
    }

    private func twinkle(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, life: Double = 0.55, delay: Double = 0, color: Color = LoginBonusEffects.gold[0]) {
        var p = Particle(kind: .twinkle, x: x, y: y)
        p.size = size; p.life = life; p.delay = delay; p.color = color
        particles.append(p)
    }

    private func dust(at f: CGPoint, size: Double) {
        let k = CGFloat(size) * scale
        for side in [CGFloat(-1), 1] {
            for j in 0..<3 {
                var p = Particle(kind: .puff, x: f.x + side * .random(in: 18...40) * k, y: f.y - CGFloat.random(in: 0...6))
                p.vx = side * .random(in: 50...140) * k; p.vy = -CGFloat.random(in: 8...30); p.drag = 5
                p.life = .random(in: 0.4...0.55); p.size = .random(in: 6...11) * k; p.delay = Double(j) * 0.03
                particles.append(p)
            }
        }
    }

    private func ring(_ c: CGPoint, from r0: CGFloat, to r1: CGFloat, life: Double, width: CGFloat, flat: CGFloat = 0.3, delay: Double = 0) {
        var p = Particle(kind: .ring, x: c.x, y: c.y)
        p.r0 = r0 * scale; p.r1 = r1 * scale; p.life = life; p.width = width; p.flat = flat; p.delay = delay
        particles.append(p)
    }

    private func confetti(_ x: CGFloat, _ y: CGFloat, angle: CGFloat, speed: CGFloat, palette: [Color], gravity: CGFloat = 640,
                          drag: CGFloat = 1.1, delay: Double = 0, life: Double? = nil, kind: Kind? = nil) {
        let k = kind ?? (Int.random(in: 0..<100) < 28 ? .star : .rect)
        var p = Particle(kind: k, x: x, y: y)
        p.vx = cos(angle) * speed; p.vy = sin(angle) * speed; p.g = gravity; p.drag = drag
        p.rot = .random(in: 0...6.28); p.vr = .random(in: -9...9); p.life = life ?? .random(in: 1.4...2.0)
        p.size = k == .star ? .random(in: 7...11) : k == .dot ? .random(in: 3...5) : .random(in: 6...9)
        p.color = palette.randomElement()!; p.sway = .random(in: 10...30); p.swayF = .random(in: 2...5); p.delay = delay
        particles.append(p)
    }

    // MARK: 描画

    func drawRays(in context: GraphicsContext) {
        guard let r = rays, let motion else { return }
        let fadeIn = min(1, (elapsed - r.start) / 0.7)
        let fadeOut = elapsed > r.until ? max(0, 1 - (elapsed - r.until) / 0.9) : 1
        let strength = fadeIn * fadeOut
        guard strength > 0 else { return }
        let c = point(motion.rest)
        let radius = 250 * scale * (1 + r.boost * 0.18)
        var ctx = context
        ctx.opacity = strength * (0.55 + r.boost * 0.25)
        ctx.translateBy(x: c.x, y: c.y)
        ctx.fill(Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)),
                 with: .radialGradient(Gradient(colors: [Color(hex: "FFF1BF"), Color(hex: "FFF1BF").opacity(0)]),
                                       center: .zero, startRadius: 10, endRadius: radius))
        ctx.rotate(by: .radians(r.rot))
        for _ in 0..<16 {
            ctx.rotate(by: .radians(.pi / 8))
            var wedge = Path()
            wedge.move(to: .zero)
            wedge.addArc(center: .zero, radius: radius, startAngle: .radians(-0.09), endAngle: .radians(0.09), clockwise: false)
            wedge.closeSubpath()
            ctx.fill(wedge, with: .linearGradient(Gradient(colors: [Color(hex: "FFD66E").opacity(0.75), Color(hex: "FFD66E").opacity(0)]),
                                                  startPoint: .zero, endPoint: CGPoint(x: radius, y: 0)))
        }
    }

    func draw(in context: GraphicsContext) {
        for p in particles {
            let a = p.age - p.delay
            guard a >= 0 else { continue }
            let k = a / p.life
            var ctx = context
            ctx.opacity = k > 0.75 ? (1 - k) / 0.25 : 1
            let x = p.x + (p.sway > 0 ? sin(CGFloat(a) * p.swayF + p.phase) * p.sway : 0)
            ctx.translateBy(x: x, y: p.y)
            switch p.kind {
            case .rect:
                ctx.rotate(by: .radians(p.rot))
                let flip = cos(CGFloat(a) * 7 + p.phase)
                ctx.scaleBy(x: 1, y: abs(flip) < 0.15 ? 0.15 : flip)
                let rect = CGRect(x: -p.size / 2, y: -p.size * 0.7, width: p.size, height: p.size * 1.4)
                ctx.fill(Path(rect), with: .color(p.color))
                ctx.stroke(Path(rect), with: .color(Self.ink), lineWidth: 1)
            case .star:
                ctx.rotate(by: .radians(p.rot))
                let path = Self.star(radius: p.shrink ? p.size * (1 - CGFloat(k) * 0.7) : p.size)
                ctx.fill(path, with: .color(p.color))
                ctx.stroke(path, with: .color(Self.ink), style: StrokeStyle(lineWidth: 1.4, lineJoin: .round))
            case .dot, .seek:
                if p.kind == .seek { ctx.opacity = min(1, k * 3) }
                let r = p.kind == .seek ? p.size * (1 - CGFloat(k) * 0.5) : p.size
                let circle = Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
                ctx.fill(circle, with: .color(p.color))
                ctx.stroke(circle, with: .color(Self.ink), lineWidth: 1)
            case .coin:
                let squash = max(0.25, abs(cos(CGFloat(a) * 9 + p.phase)))
                let oval = Path(ellipseIn: CGRect(x: -p.size, y: -p.size * squash, width: p.size * 2, height: p.size * 2 * squash))
                ctx.fill(oval, with: .color(Self.gold[0]))
                ctx.stroke(oval, with: .color(Self.ink), lineWidth: 1.6)
            case .twinkle:
                let size = p.size * sin(.pi * min(1, CGFloat(k) * 1.15))
                guard size > 0.2 else { continue }
                ctx.opacity = 1
                let path = Self.twinklePath(radius: size)
                ctx.fill(path, with: .color(p.color))
                ctx.stroke(path, with: .color(Self.ink), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            case .puff:
                ctx.opacity = (1 - k) * 0.95
                let r = p.size * (1 + CGFloat(k) * 0.8)
                let circle = Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
                ctx.fill(circle, with: .color(Color(hex: "FFFAF0")))
                ctx.stroke(circle, with: .color(Color(hex: "8B7556")), lineWidth: 1.5)
            case .ring:
                ctx.opacity = 1 - k
                let r = p.r0 + (p.r1 - p.r0) * (1 - pow(1 - CGFloat(k), 3))
                ctx.stroke(Path(ellipseIn: CGRect(x: -r, y: -r * p.flat, width: r * 2, height: r * 2 * p.flat)),
                           with: .color(Self.ink), lineWidth: p.width)
            case .flash:
                ctx.opacity = 1 - k
                let r = p.size * (0.7 + CGFloat(k) * 0.5)
                ctx.fill(Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)),
                         with: .radialGradient(Gradient(colors: [Color(hex: "FFFAE1").opacity(0.95), Color(hex: "FFF0BE").opacity(0)]),
                                               center: .zero, startRadius: 0, endRadius: r))
            case .note:
                ctx.draw(Text(p.glyph).font(.system(size: p.size, weight: .black, design: .rounded)).foregroundColor(Self.ink), at: .zero)
            }
        }
    }

    private static func star(radius r: CGFloat) -> Path {
        var path = Path()
        for i in 0..<10 {
            let a = -CGFloat.pi / 2 + CGFloat(i) * .pi / 5, rr = i % 2 == 0 ? r : r * 0.45
            let point = CGPoint(x: cos(a) * rr, y: sin(a) * rr)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }

    private static func twinklePath(radius r: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: -r))
        path.addQuadCurve(to: CGPoint(x: r, y: 0), control: CGPoint(x: r * 0.16, y: -r * 0.16))
        path.addQuadCurve(to: CGPoint(x: 0, y: r), control: CGPoint(x: r * 0.16, y: r * 0.16))
        path.addQuadCurve(to: CGPoint(x: -r, y: 0), control: CGPoint(x: -r * 0.16, y: r * 0.16))
        path.addQuadCurve(to: CGPoint(x: 0, y: -r), control: CGPoint(x: -r * 0.16, y: -r * 0.16))
        path.closeSubpath()
        return path
    }
}
