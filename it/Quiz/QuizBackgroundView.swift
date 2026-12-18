import SwiftUI

/// 背景の画像と演出だけを更新し、問題文・選択肢・タイマーのレイアウトから切り離す。
struct QuizBackgroundView: View {
    let imageName: String
    var isMotionEnabled = true
    var sourceGroundPosition: CGFloat? = nil
    var targetGroundY: CGFloat? = nil

    var body: some View {
        GeometryReader { geometry in
            let framing = PracticeBattleBackgroundFraming(size: geometry.size,
                                                         sourceGroundPosition: sourceGroundPosition,
                                                         targetGroundY: targetGroundY)
            artwork
                .overlay {
                    QuizBackgroundAtmosphere(imageName: imageName, isMotionEnabled: isMotionEnabled)
                }
                .frame(width: framing.artwork.width, height: framing.artwork.height)
                .offset(x: framing.artwork.minX, y: framing.artwork.minY)
        }
            .clipped()
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var artwork: some View {
        if let arena = LeagueArenaAtmosphere(rawValue: imageName) {
            Canvas { context, size in
                let image = context.resolve(Image(imageName))
                for slice in arena.slices(in: size) {
                    var clipped = context
                    clipped.clip(to: Path(slice.clip))
                    clipped.draw(image, in: slice.artwork)
                }
            }
        } else {
            R2Artwork(imageName)
        }
    }
}

struct PracticeBattleBackground: ViewModifier {
    let imageName: String
    let sourceGroundPosition: CGFloat?
    var isMotionEnabled = true

    func body(content: Content) -> some View {
        content.backgroundPreferenceValue(PracticeBattleGroundAnchor.self) { anchor in
            GeometryReader { background in
                QuizBackgroundView(
                    imageName: imageName, isMotionEnabled: isMotionEnabled,
                    sourceGroundPosition: sourceGroundPosition,
                    targetGroundY: anchor.map {
                        background[$0].maxY - QuizBattleLayoutMetrics.groundedStageBottomInset
                            - QuizBattleLayoutMetrics.spriteBottomInset
                    }
                )
            }
            .ignoresSafeArea()
        }
    }
}

private enum QuizBackgroundMotionStyle {
    case meadow, forest, cave, sand, night, digital, sacred, gardenDay, gardenNight, indoor

    static func resolve(_ imageName: String) -> Self {
        switch imageName {
        case "ReviewGardenNightBackground", "ReviewGardenDuskBackground": return .gardenNight
        case "ReviewGardenMorningBackground", "ReviewGardenDayBackground": return .gardenDay
        case "intermediateBackground", "timeIntermediateBackground", "infoStrategyBackground",
             "DungeonStorybookLavenderCaveBackground": return .cave
        case "advancedBackground", "appliedStrategyBackground", "appliedTechnologyBackground",
             "appliedBasicBackground", "sekkeiBackground", "DungeonStorybookTerracottaDepthBackground": return .sand
        case "networkBackground", "securityBackground", "databaseBackground", "DungeonClockworkRuinsBackground": return .digital
        case "godBackground", "DungeonSkyDefenseBackground": return .sacred
        case "timeAdvancedBackground", "itManagementBattleBackground", "infoManagementBackground",
             "appliedManagementBackground", "ESsecurityBackground", "DungeonSkyTrialBackground": return .night
        case "itTechnologyBattleBackground", "infoBasicBackground", "kikakuBackground",
             "kaihatuBackground", "unyouHoshuBackground", "DungeonStorybookForestBackground": return .forest
        case "sgThreatsBackground", "sgManagementBackground", "dbBasicBackground": return .forest
        case "scTechnologyBackground", "scAttacksBackground", "scManagementBackground": return .night
        case "scRelatedBackground", "nwBasicBackground", "nwDesignBackground", "nwSecurityBackground": return .sacred
        case "dbSQLBackground", "dbDesignBackground", "dbOperationsBackground": return .indoor
        case "incorrectAnswerBackground": return .indoor
        default: return .meadow
        }
    }
}

/// 停止条件を外れたらTimelineView自体を取り除く。画像は静止したまま、周辺の空気だけを動かす。
private struct QuizBackgroundAtmosphere: View {
    let imageName: String
    let isMotionEnabled: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isVisible = false
    @State private var isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled

    private var isAnimating: Bool {
        isMotionEnabled && isVisible && scenePhase == .active && !reduceMotion && !isLowPowerMode
    }

    var body: some View {
        let arena = LeagueArenaAtmosphere(rawValue: imageName)
        Color.clear.overlay {
            if isAnimating {
                TimelineView(.animation(minimumInterval: 1.0 / 24)) { timeline in
                    Canvas { context, size in
                        let time = timeline.date.timeIntervalSinceReferenceDate
                        if let arena {
                            arena.draw(in: context, size: size, time: time,
                                       artwork: context.resolve(Image(imageName)))
                            if arena == .bronze {
                                drawParticles(in: context, size: size, time: time, style: .forest)
                            }
                        } else {
                            let style = QuizBackgroundMotionStyle.resolve(imageName)
                            drawParticles(in: context, size: size, time: time, style: style)
                            drawWater(in: context, size: size, time: time)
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
    }

    private func drawParticles(in context: GraphicsContext, size: CGSize, time: Double,
                               style: QuizBackgroundMotionStyle) {
        let isLeaf = style == .meadow || style == .forest || style == .gardenDay
        let isRising = style == .night || style == .gardenNight || style == .sacred
        let count = style == .digital ? 24 : 18
        for index in 0..<count {
            let seed = Double(index)
            let duration = 9.0 + Double(index % 5) * 1.2
            let progress = (time / duration + seed * 0.381).truncatingRemainder(dividingBy: 1)
            // 左右の余白を主に使う。中央の問題文・モンスターへ視線を戻しやすくする。
            let lane = 0.035 + Double(index % 5) * 0.032
            let baseX = index.isMultiple(of: 2) ? lane : 1 - lane
            let sway = sin(time * 0.6 + seed * 2.1) * (style == .sand ? 0.065 : 0.018)
            let y = isRising ? 0.82 - progress * 0.72 : 0.08 + progress * 0.76
            let point = CGPoint(x: size.width * (baseX + sway), y: size.height * y)
            var particle = context
            let fade = min(1, progress * 6, (1 - progress) * 6)
            particle.opacity = fade * (style == .indoor ? 0.2 : 0.65)
            particle.translateBy(x: point.x, y: point.y)
            if isLeaf {
                particle.rotate(by: .radians(time * 0.7 + seed))
                let color = index.isMultiple(of: 3)
                    ? Color(red: 0.66, green: 0.84, blue: 0.32) : Color(red: 1, green: 0.95, blue: 0.7)
                particle.fill(Path(ellipseIn: CGRect(x: -3, y: -1, width: 6, height: 2)), with: .color(color))
            } else if style == .digital {
                let color = imageName == "securityBackground" ? Color.green : Color.cyan
                particle.fill(Path(roundedRect: CGRect(x: -0.8, y: -4, width: 1.6, height: 8), cornerRadius: 0.8),
                              with: .color(color))
            } else {
                let radius = 1.1 + Double(index % 3) * 0.35
                let color = style == .gardenNight || style == .night
                    ? Color(red: 0.7, green: 0.9, blue: 1) : Color(red: 1, green: 0.85, blue: 0.5)
                if isRising {
                    var halo = particle
                    halo.opacity *= 0.13
                    halo.fill(Path(ellipseIn: CGRect(x: -radius * 3, y: -radius * 3,
                                                    width: radius * 6, height: radius * 6)), with: .color(color))
                }
                particle.fill(Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)),
                              with: .color(color))
            }
        }
    }

    private func drawWater(in context: GraphicsContext, size: CGSize, time: Double) {
        let region: CGRect
        switch imageName {
        case "softHardBackground": region = CGRect(x: 0.22, y: 0.25, width: 0.53, height: 0.08)
        case "infoStrategyBackground": region = CGRect(x: 0.35, y: 0.32, width: 0.3, height: 0.035)
        case "infoManagementBackground": region = CGRect(x: 0.19, y: 0.33, width: 0.55, height: 0.07)
        default: return
        }
        for index in 0..<10 {
            let seed = Double(index)
            let progress = (time / 6 + seed / 10).truncatingRemainder(dividingBy: 1)
            let x = size.width * (region.midX + sin(time * 0.65 + seed * 2) * region.width * 0.35)
            let y = size.height * (region.minY + progress * region.height)
            let halfWidth = size.width * (0.006 + progress * 0.014)
            var ripple = Path()
            ripple.move(to: CGPoint(x: x - halfWidth, y: y))
            ripple.addLine(to: CGPoint(x: x + halfWidth, y: y))
            var light = context
            light.opacity = sin(progress * .pi) * 0.4
            light.stroke(ripple, with: .color(Color(red: 0.7, green: 0.9, blue: 1)),
                         style: StrokeStyle(lineWidth: 0.8, lineCap: .round))
        }
    }
}
