import SwiftUI
import UIKit

/// 全季節・全時間帯の環境演出。画像とホームのレイアウトは更新しない。
struct HomeBackgroundMotionView: View {
    let theme: HomeBackgroundTheme
    let blend: HomeBackgroundBlend
    let isMotionEnabled: Bool

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isOtomoTabActive) private var isTabActive
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isVisible = false
    @State private var isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled

    private struct Star {
        // 元画像全体に対する座標。広場に合わせたトリミング後も画像と位置が揃う。
        let x: Double
        let y: Double
        let period: Double
        let phase: Double
        let radius: Double
    }

    private static let stars: [Star] = [
        .init(x: 0.32, y: 0.070, period: 3.8, phase: 0.2, radius: 1.2),
        .init(x: 0.45, y: 0.139, period: 4.6, phase: 2.1, radius: 1.4),
        .init(x: 0.64, y: 0.090, period: 4.4, phase: 4.0, radius: 1.2),
        .init(x: 0.49, y: 0.238, period: 3.2, phase: 1.4, radius: 1.4),
        .init(x: 0.63, y: 0.225, period: 4.0, phase: 3.2, radius: 1.2),
        .init(x: 0.80, y: 0.200, period: 3.6, phase: 5.0, radius: 1.2),
        .init(x: 0.22, y: 0.246, period: 3.4, phase: 0.7, radius: 1.3),
        .init(x: 0.87, y: 0.258, period: 4.2, phase: 2.7, radius: 1.4)
    ]

    private var isAnimating: Bool {
        isMotionEnabled && isVisible && isTabActive && scenePhase == .active
            && !reduceMotion && !isLowPowerMode
    }

    var body: some View {
        Color.clear.overlay {
            // 条件を外れたらTimelineView自体を取り除き、定期更新を残さない。
            // 停止中は元画像だけを見せる。
            if isAnimating {
                TimelineView(.animation(minimumInterval: 1.0 / 24)) { timeline in
                    Canvas { context, size in
                        let time = timeline.date.timeIntervalSinceReferenceDate
                        for star in Self.stars where blend.nightOpacity > 0 {
                            let wave = (sin(time * 2 * .pi / star.period + star.phase) + 1) / 2
                            let brightness = wave * wave
                            let point = CGPoint(x: size.width * star.x, y: size.height * star.y)
                            let radius = star.radius
                            var light = context
                            light.opacity = brightness * 0.9 * blend.nightOpacity
                            // 大きなぼかしや影は使わず、小さな円と細い光芒だけを描く。
                            light.fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius,
                                                             width: radius * 2, height: radius * 2)),
                                       with: .color(Color(red: 0.86, green: 0.93, blue: 1)))
                            var rays = Path()
                            rays.move(to: CGPoint(x: point.x - radius * 2.8, y: point.y))
                            rays.addLine(to: CGPoint(x: point.x + radius * 2.8, y: point.y))
                            rays.move(to: CGPoint(x: point.x, y: point.y - radius * 3.6))
                            rays.addLine(to: CGPoint(x: point.x, y: point.y + radius * 3.6))
                            light.opacity *= 0.45
                            light.stroke(rays, with: .color(.white), lineWidth: 0.5)
                        }
                        drawWater(in: context, size: size, time: time)
                        HomeBackgroundParticles.draw(in: context, size: size, time: time,
                                                     theme: theme, nightOpacity: blend.nightOpacity)
                        if lightOpacity > 0 {
                            drawDriftingLights(in: context, size: size, time: time)
                        }
                    }
                }
            }
        }
        .onAppear {
            isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
            isVisible = true
        }
        .onDisappear { isVisible = false }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var lightOpacity: Double {
        switch theme {
        case .winter, .newYear: return 0
        case .summerFestival: return 0.5 + 0.5 * blend.nightOpacity
        case .christmas: return 0.35 + 0.65 * blend.nightOpacity
        default: return blend.nightOpacity
        }
    }

    private func drawWater(in context: GraphicsContext, size: CGSize, time: Double) {
        // 昼は湖面に広がる波、夜は月光の道。絵の切り替えに合わせて連続的に変える。
        for index in 0..<16 {
            let seed = Double(index)
            let travel = (time / 4.8 + seed / 16).truncatingRemainder(dividingBy: 1)
            let y = size.height * (0.367 + travel * 0.067)
            let spread = 0.065 * (1 - blend.nightOpacity)
            let center = 0.61 + 0.076 * blend.nightOpacity
            let x = size.width * (center + sin(seed * 2.4) * spread + sin(time * 1.2 + seed) * 0.016)
            let halfWidth = size.width * (0.009 + travel * 0.023)
            var ripple = Path()
            ripple.move(to: CGPoint(x: x - halfWidth, y: y))
            ripple.addQuadCurve(to: CGPoint(x: x + halfWidth, y: y),
                                control: CGPoint(x: x, y: y + sin(time * 1.8 + seed) * 1.8))
            var light = context
            light.opacity = sin(travel * .pi) * (0.22 + 0.3 * (sin(time * 2 + seed) + 1) / 2)
            light.stroke(ripple, with: .color(Color(red: 0.75, green: 0.9, blue: 1)),
                         style: StrokeStyle(lineWidth: 0.8 + travel * 0.8, lineCap: .round))
        }
    }

    private func drawDriftingLights(in context: GraphicsContext, size: CGSize, time: Double) {
        // ヘッダーに隠れる空だけでなく、オトモの左右にも動きが見えるようにする。
        // 光は岸辺からゆっくり上昇し、両端で消えてから次の周期へ戻る。
        let isSummer = theme == .summer
        let count = isSummer ? 10 : 12
        let sway = isSummer ? 0.038 : 0.026
        let bob = isSummer ? 0.009 : 0.004
        for index in 0..<count {
            let seed = Double(index)
            let duration = 6.0 + Double(index % 4) * 0.7
            let travel = (time / duration + seed * 0.381).truncatingRemainder(dividingBy: 1)
            let leftSide = index.isMultiple(of: 2)
            let baseX = leftSide ? 0.10 + Double(index % 3) * 0.07 : 0.78 + Double(index % 3) * 0.055
            let point = CGPoint(
                x: size.width * (baseX + sin(time * 0.85 + seed * 1.9) * sway),
                y: size.height * (0.49 - travel * 0.105 + sin(time * (isSummer ? 1.1 : 0.7) + seed) * bob)
            )
            let radius = 1.4 + Double(index % 3) * 0.35
            let brightness = pow(sin(travel * .pi), 0.7)
            var light = context
            light.opacity = brightness * 0.12 * lightOpacity
            light.fill(Path(ellipseIn: CGRect(x: point.x - radius * 3, y: point.y - radius * 3,
                                             width: radius * 6, height: radius * 6)),
                       with: .color(Color(red: 1, green: 0.7, blue: 0.25)))
            light.opacity = brightness * 0.85 * lightOpacity
            light.fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius,
                                             width: radius * 2, height: radius * 2)),
                       with: .color(Color(red: 1, green: 0.9, blue: 0.55)))
        }
    }
}
