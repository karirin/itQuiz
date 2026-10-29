import SwiftUI

/// 画像内の岸辺〜広場に季節の粒子を描く。固定シードで再描画・時間帯変更時の飛びを防ぐ。
enum HomeBackgroundParticles {
    private enum Kind {
        case seed, petal, leaf, snow, ember

        var count: Int {
            switch self {
            case .snow: return 30
            case .petal: return 20
            case .seed, .leaf: return 18
            case .ember: return 14
            }
        }
    }

    static func draw(in context: GraphicsContext, size: CGSize, time: Double,
                     theme: HomeBackgroundTheme, nightOpacity: Double) {
        let kind: Kind
        switch theme {
        case .standard, .summer: kind = .seed
        case .spring: kind = .petal
        case .autumn, .halloween: kind = .leaf
        case .winter, .newYear, .christmas: kind = .snow
        case .summerFestival: kind = .ember
        }
        for index in 0..<kind.count {
            let seed = Double(index)
            let duration = (kind == .snow ? 10.0 : 8.0) + Double(index % 5) * 0.9
            let travel = (time / duration + seed * 0.381).truncatingRemainder(dividingBy: 1)
            // 空だけに置くとヘッダーに隠れるため、上部の岸辺から足元までを使う。
            let baseX = 0.04 + (seed * 0.618).truncatingRemainder(dividingBy: 1) * 0.92
            let sway = sin(time * 0.8 + seed * 2.1) * (kind == .snow ? 0.018 : 0.045)
            let y = kind == .ember ? 0.49 - travel * 0.15 : 0.27 + travel * 0.26
            var particle = context
            particle.opacity = min(1, travel * 7, (1 - travel) * 7) * (kind == .seed ? 0.8 : 0.9)
            particle.translateBy(x: size.width * (baseX + sway), y: size.height * y)
            particle.rotate(by: .radians(time * 0.9 + seed * 2.4))
            // 奥の粒子は小さく、手前はやや大きく。UIやオトモよりも後ろに描かれる。
            let depth = 0.7 + travel * 0.5
            let tumble = kind == .petal || kind == .leaf ? 0.5 + abs(sin(time + seed)) * 0.5 : 1
            particle.scaleBy(x: depth * tumble, y: depth)
            drawParticle(kind, index: index, nightOpacity: nightOpacity, in: particle)
        }
    }

    private static func drawParticle(_ kind: Kind, index: Int, nightOpacity: Double,
                                     in context: GraphicsContext) {
        switch kind {
        case .snow:
            let radius = 1.3 + Double(index % 3) * 0.55
            let flake = Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2))
            context.fill(flake, with: .color(.white))
            // 昼の白い雲や雪景色の上でも見える淡い青の縁。
            context.stroke(flake, with: .color(Color(red: 0.55, green: 0.72, blue: 0.9).opacity(0.6)), lineWidth: 0.6)
        case .petal:
            var petal = Path()
            petal.move(to: CGPoint(x: -3.5, y: 0))
            petal.addQuadCurve(to: CGPoint(x: 3.5, y: 0), control: CGPoint(x: 0.5, y: -4.8))
            petal.addQuadCurve(to: CGPoint(x: -3.5, y: 0), control: CGPoint(x: -0.5, y: 3.4))
            let color = index.isMultiple(of: 2)
                ? Color(red: 1, green: 0.7, blue: 0.8) : Color(red: 1, green: 0.86, blue: 0.9)
            context.fill(petal, with: .color(color))
            context.stroke(petal, with: .color(Color(red: 0.8, green: 0.35, blue: 0.5).opacity(0.45)), lineWidth: 0.5)
        case .leaf:
            var leaf = Path()
            leaf.move(to: CGPoint(x: -4.5, y: 0))
            leaf.addQuadCurve(to: CGPoint(x: 4.5, y: 0), control: CGPoint(x: 0, y: -4))
            leaf.addQuadCurve(to: CGPoint(x: -4.5, y: 0), control: CGPoint(x: 0, y: 4))
            let color = index.isMultiple(of: 2)
                ? Color(red: 1, green: 0.59, blue: 0.13) : Color(red: 0.87, green: 0.29, blue: 0.1)
            context.fill(leaf, with: .color(color))
            var vein = Path()
            vein.move(to: CGPoint(x: -4, y: 0))
            vein.addLine(to: CGPoint(x: 4, y: 0))
            context.stroke(vein, with: .color(Color(red: 0.5, green: 0.22, blue: 0.08).opacity(0.5)), lineWidth: 0.6)
        case .seed:
            let green = Color(red: 0.6 + 0.4 * nightOpacity,
                              green: 0.8 + 0.15 * nightOpacity, blue: 0.28 + 0.42 * nightOpacity)
            let cream = Color(red: 1, green: 0.95, blue: 0.7)
            let color = index.isMultiple(of: 3) ? green : cream
            context.fill(Path(ellipseIn: CGRect(x: -3, y: -1.1, width: 6, height: 2.2)), with: .color(color))
        case .ember:
            var glow = context
            glow.opacity *= 0.18
            glow.fill(Path(ellipseIn: CGRect(x: -4, y: -4, width: 8, height: 8)),
                      with: .color(Color(red: 1, green: 0.66, blue: 0.15)))
            context.fill(Path(ellipseIn: CGRect(x: -1.4, y: -2.2, width: 2.8, height: 4.4)),
                         with: .color(Color(red: 1, green: 0.85, blue: 0.4)))
        }
    }
}
