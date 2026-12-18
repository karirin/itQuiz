import SwiftUI

enum LeagueArenaAtmosphere: String {
    case bronze = "LeagueArenaBronze"
    case silver = "LeagueArenaSilver"
    case gold = "LeagueArenaGold"
    case platinum = "LeagueArenaPlatinum"
    case master = "LeagueArenaMaster"

    // The back edge of the playable floor at the center of each painting.
    var floorInArtwork: CGFloat {
        switch self {
        case .bronze, .silver: return 0.515
        case .gold: return 0.505
        case .platinum: return 0.492
        case .master: return 0.545
        }
    }

    // Leave room in front of the back edge for the opponent's feet at about 42%.
    static let floorInViewport: CGFloat = 0.35

    func slices(in size: CGSize) -> [(clip: CGRect, artwork: CGRect)] {
        let floorY = size.height * Self.floorInViewport
        let skyHeight = floorY / floorInArtwork
        let groundHeight = (size.height - floorY) / (1 - floorInArtwork)
        return [
            (CGRect(x: 0, y: 0, width: size.width, height: floorY),
             CGRect(x: 0, y: 0, width: size.width, height: skyHeight)),
            (CGRect(x: 0, y: floorY, width: size.width, height: size.height - floorY),
             CGRect(x: 0, y: size.height - groundHeight, width: size.width, height: groundHeight))
        ]
    }

    func draw(in context: GraphicsContext, size: CGSize, time: TimeInterval,
              artwork: GraphicsContext.ResolvedImage) {
        guard size.width > 0, size.height > 0 else { return }
        for slice in slices(in: size) {
            var clipped = context
            clipped.clip(to: Path(slice.clip))
            drawEffects(in: clipped, bounds: slice.artwork, time: time, artwork: artwork)
        }
    }

    private func drawEffects(in context: GraphicsContext, bounds: CGRect, time: TimeInterval,
                             artwork: GraphicsContext.ResolvedImage) {
        switch self {
        case .bronze: drawSunlight(in: context, bounds: bounds, time: time)
        case .silver: drawWind(in: context, bounds: bounds, time: time, artwork: artwork)
        case .gold: drawFire(in: context, bounds: bounds, time: time, artwork: artwork)
        case .platinum: drawWaterfalls(in: context, bounds: bounds, time: time)
        case .master: drawEclipse(in: context, bounds: bounds, time: time, artwork: artwork)
        }
    }

    private func drawSunlight(in context: GraphicsContext, bounds: CGRect, time: TimeInterval) {
        let sway = sin(time * 0.63) * 0.022
        let light = Color(red: 1, green: 0.94, blue: 0.63)
        let shaft = bounds.arenaRegion(x: 0.65 + sway, y: 0.1, width: 0.20, height: 0.23)
        drawGlow(in: context, region: shaft, color: light, intensity: 0.16 + 0.08 * sin(time * 0.88), rotation: 0.47)
        let ground = bounds.arenaRegion(x: 0.67 - sway, y: 0.45, width: 0.30, height: 0.12)
        drawGlow(in: context, region: ground, color: light, intensity: 0.12 + 0.05 * sin(time * 0.88 - 0.8))
    }

    private func drawWind(in context: GraphicsContext, bounds: CGRect, time: TimeInterval,
                          artwork: GraphicsContext.ResolvedImage) {
        let clouds = bounds.arenaRegion(x: 0.07, y: -0.025, width: 0.79, height: 0.19)
        let drift = CGAffineTransform(translationX: bounds.width * 0.018 * sin(time * 0.48),
                                      y: bounds.height * 0.003 * sin(time * 0.48 + 0.7))
        drawTexture(in: context, artwork: artwork, bounds: bounds, region: clouds, transform: drift)

        let poleHeight = bounds.arenaPoint(x: 0, y: 0.20).y
        for x in [-0.06, 0.78] {
            let flag = bounds.arenaRegion(x: x, y: 0.20, width: 0.29, height: 0.26)
            let shear = 0.11 * sin(time * 2.35 + x * 2) + 0.035 * sin(time * 3.5 + x)
            let flutter = CGAffineTransform(a: 1, b: 0, c: shear, d: 1, tx: -poleHeight * shear, ty: 0)
            drawTexture(in: context, artwork: artwork, bounds: bounds, region: flag, transform: flutter)
        }
    }

    private static let fireSources = [
        CGPoint(x: 0.09, y: 0.407), CGPoint(x: 0.52, y: 0.429), CGPoint(x: 0.94, y: 0.408)
    ]

    private func drawFire(in context: GraphicsContext, bounds: CGRect, time: TimeInterval,
                          artwork: GraphicsContext.ResolvedImage) {
        let amber = Color(red: 1, green: 0.54, blue: 0.12)
        for (index, source) in Self.fireSources.enumerated() {
            let phase = time * 3.9 + Double(index) * 1.7
            let flicker = 0.65 * sin(phase) + 0.35 * sin(phase * 1.73)
            let flame = bounds.arenaRegion(x: source.x - 0.07, y: source.y - 0.13, width: 0.14, height: 0.13)
            let base = bounds.arenaPoint(x: source.x, y: source.y).y
            let stretch = 1 + flicker * 0.17
            let lift = CGAffineTransform(a: 1, b: 0, c: 0, d: stretch,
                                         tx: bounds.width * 0.008 * sin(phase), ty: base * (1 - stretch))
            drawTexture(in: context, artwork: artwork, bounds: bounds, region: flame, transform: lift)
            drawGlow(in: context, region: flame.insetBy(dx: -flame.width * 0.35, dy: -flame.height * 0.25),
                     color: amber, intensity: 0.19 + 0.10 * flicker)

            for ember in 0..<4 {
                let seed = Double(ember) * 0.27 + Double(index) * 0.15
                let progress = (time / (3.6 + seed) + seed).truncatingRemainder(dividingBy: 1)
                let point = bounds.arenaPoint(x: source.x + 0.05 * sin(progress * 3.5 + seed * 8) * progress,
                                              y: source.y - 0.045 - progress * 0.19)
                let radius = 0.8 + Double(ember % 3) * 0.35
                let color = Color(red: 1, green: 0.75, blue: 0.28).opacity(sin(progress * .pi) * 0.85)
                context.fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius,
                                                    width: 2 * radius, height: 2 * radius)), with: .color(color))
            }
        }

        let forge = bounds.arenaRegion(x: 0.65, y: 0.28, width: 0.35, height: 0.20)
        drawGlow(in: context, region: forge, color: amber, intensity: 0.24 + 0.11 * sin(time * 2.4))
    }

    private static let waterfallRegions = [
        CGRect(x: 0.464, y: 0.216, width: 0.028, height: 0.094),
        CGRect(x: 0.589, y: 0.279, width: 0.048, height: 0.093),
        CGRect(x: 0.729, y: 0.152, width: 0.030, height: 0.178),
        CGRect(x: 0.773, y: 0.159, width: 0.081, height: 0.202)
    ]

    private func drawWaterfalls(in context: GraphicsContext, bounds: CGRect, time: TimeInterval) {
        for (index, source) in Self.waterfallRegions.enumerated() {
            let fall = bounds.arenaRegion(x: source.minX, y: source.minY, width: source.width, height: source.height)
            for stream in 0..<5 {
                let seed = Double(index * 5 + stream) * 0.237
                let progress = (time / (1.3 + seed.truncatingRemainder(dividingBy: 0.55)) + seed)
                    .truncatingRemainder(dividingBy: 1)
                let x = fall.minX + fall.width * (Double(stream) + 0.5) / 5
                let y = fall.minY + fall.height * progress
                let length = fall.height * 0.15
                let top = CGPoint(x: x, y: max(fall.minY, y - length))
                let bottom = CGPoint(x: x, y: min(fall.maxY, y + length))
                let stroke = Path { path in
                    path.move(to: top)
                    path.addLine(to: bottom)
                }
                let light = Color.white.opacity(sin(progress * .pi) * 0.55)
                context.stroke(stroke, with: .linearGradient(Gradient(colors: [.clear, light, .clear]),
                                                              startPoint: top, endPoint: bottom), lineWidth: 1.5)
            }
        }

        drawCrystalShine(in: context, bounds: bounds, time: time,
                         tip: CGPoint(x: 0.927, y: 0.048), left: CGPoint(x: 0.883, y: 0.070),
                         right: CGPoint(x: 0.950, y: 0.063))
        drawCrystalShine(in: context, bounds: bounds, time: time + 2.1,
                         tip: CGPoint(x: 0.923, y: 0.337), left: CGPoint(x: 0.884, y: 0.377),
                         right: CGPoint(x: 0.982, y: 0.403))
    }

    private func drawCrystalShine(in context: GraphicsContext, bounds: CGRect, time: TimeInterval,
                                  tip: CGPoint, left: CGPoint, right: CGPoint) {
        let facet = Path { path in
            path.move(to: bounds.arenaPoint(x: tip.x, y: tip.y))
            path.addLine(to: bounds.arenaPoint(x: left.x, y: left.y))
            path.addLine(to: bounds.arenaPoint(x: right.x, y: right.y))
            path.closeSubpath()
        }
        let rect = facet.boundingRect
        let progress = (time / 5.1).truncatingRemainder(dividingBy: 1)
        let x = rect.minX + rect.width * (progress * 1.5 - 0.25)
        let band = rect.width * 0.16
        context.fill(facet, with: .linearGradient(Gradient(colors: [.clear, .white.opacity(0.56), .clear]),
                                                  startPoint: CGPoint(x: x - band, y: rect.midY - band * 0.45),
                                                  endPoint: CGPoint(x: x + band, y: rect.midY + band * 0.45)))
    }

    private func drawEclipse(in context: GraphicsContext, bounds: CGRect, time: TimeInterval,
                             artwork: GraphicsContext.ResolvedImage) {
        let nebulaRegions = [
            bounds.arenaRegion(x: -0.06, y: 0.07, width: 0.32, height: 0.12),
            bounds.arenaRegion(x: 0.72, y: 0.004, width: 0.30, height: 0.09)
        ]
        for (index, nebula) in nebulaRegions.enumerated() {
            let phase = Double(index) * 1.3
            let drift = CGAffineTransform(translationX: bounds.width * 0.032 * sin(time * 0.38 + phase),
                                          y: bounds.height * 0.010 * sin(time * 0.31 + phase))
            drawTexture(in: context, artwork: artwork, bounds: bounds, region: nebula, transform: drift)
        }

        let center = bounds.arenaPoint(x: 0.50, y: 0.184)
        let pulse = (sin(time * 1.20) + 1) / 2
        let radius = bounds.width * (0.30 + pulse * 0.022)
        let halo = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                         width: radius * 2, height: radius * 2))
        let amber = Color(red: 1, green: 0.58, blue: 0.16)
        let gradient = Gradient(stops: [
            .init(color: .clear, location: 0.65),
            .init(color: amber.opacity(0.26 + pulse * 0.31), location: 0.76 - pulse * 0.05),
            .init(color: amber.opacity(0.09 + pulse * 0.09), location: 0.88),
            .init(color: .clear, location: 1)
        ])
        var light = context
        light.blendMode = .screen
        light.fill(halo, with: .radialGradient(gradient, center: center, startRadius: 0, endRadius: radius))
    }

    private func drawTexture(in context: GraphicsContext, artwork: GraphicsContext.ResolvedImage, bounds: CGRect,
                             region: CGRect, transform: CGAffineTransform) {
        var patch = context
        patch.clip(to: Path(region))
        patch.clipToLayer { mask in
            drawGlow(in: mask, region: region, color: .white, intensity: 1, edge: 0.54)
        }
        patch.concatenate(transform)
        patch.draw(artwork, in: bounds)
    }

    private func drawGlow(in context: GraphicsContext, region: CGRect, color: Color, intensity: Double,
                          rotation: Double = 0, edge: Double = 0) {
        var glow = context
        glow.translateBy(x: region.midX, y: region.midY)
        glow.rotate(by: .radians(rotation))
        glow.scaleBy(x: region.width / 2, y: region.height / 2)
        let gradient = Gradient(stops: [
            .init(color: color.opacity(intensity), location: edge),
            .init(color: .clear, location: 1)
        ])
        let ellipse = Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2))
        glow.fill(ellipse, with: .radialGradient(gradient, center: .zero, startRadius: 0, endRadius: 1))
    }
}

private extension CGRect {
    func arenaPoint(x: CGFloat, y: CGFloat) -> CGPoint {
        CGPoint(x: minX + x * width, y: minY + y * height)
    }

    func arenaRegion(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) -> CGRect {
        CGRect(origin: arenaPoint(x: x, y: y), size: CGSize(width: width * self.width, height: height * self.height))
    }
}
