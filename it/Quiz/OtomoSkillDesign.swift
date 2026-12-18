import SwiftUI

#if canImport(UIKit)
  import UIKit
#else
  import AppKit
#endif

struct OtomoSkillDesignEffect: View {
  let design: OtomoSkillPresentation
  let progress: Double
  let reduced: Bool
  var feedbackBackdrop = false
  var p: Double { reduced ? 0.42 : progress }
  var color: Color {
    switch design.style {
    case .kick: return Color(red: 1, green: 0.79, blue: 0.30)
    case .lightning: return Color(red: 1, green: 0.88, blue: 0.34)
    case .fire: return Color(red: 1, green: 0.39, blue: 0.14)
    case .leaves: return Color(red: 1, green: 0.72, blue: 0.30)
    case .ice: return Color(red: 0.37, green: 0.83, blue: 1)
    case .healing: return Color(red: 0.42, green: 1, blue: 0.74)
    case .shield: return Color(red: 0.28, green: 0.89, blue: 0.83)
    case .time: return Color(red: 0.85, green: 0.72, blue: 1)
    case .signature:
      return Color(hue: design.event.skill.details.visual.hue, saturation: 0.72, brightness: 1)
    }
  }
  private var drawing: OtomoEffectDrawing {
    OtomoEffectDrawing(
      visual: design.event.skill.details.visual, event: design.event, isEnemy: design.isEnemy)
  }
  private var symbol: String {
    let candidate: String
    switch design.style {
    case .healing: candidate = "cross.fill"
    case .shield: candidate = "shield.lefthalf.filled"
    default: candidate = drawing.symbol
    }
    #if canImport(UIKit)
      return UIImage(systemName: candidate) == nil ? "sparkle" : candidate
    #else
      return NSImage(systemSymbolName: candidate, accessibilityDescription: nil) == nil
        ? "sparkle" : candidate
    #endif
  }
  var visibility: Double { reduced ? 1 : OtomoSkillPresentation.opacity(progress: p) }
  var body: some View {
    ZStack {
      Canvas { ctx, size in
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        var light = ctx
        light.addFilter(.blur(radius: 10))
        light.fill(
          Path(ellipseIn: CGRect(x: c.x - 54, y: c.y - 46, width: 108, height: 92)),
          with: .color(color.opacity(0.22 * sin(.pi * p))))
        if reduced {
          ring(ctx, c, radius: 42, squash: 1, opacity: 0.65, width: 2)
          if design.style == .signature { signature(ctx, c) }
        } else {
          switch design.style {
          case .kick: kick(ctx, c)
          case .lightning: lightning(ctx, c)
          case .fire: fire(ctx, c)
          case .leaves: leaves(ctx, c)
          case .ice: ice(ctx, c)
          case .healing: healing(ctx, c)
          case .shield: shield(ctx, c)
          case .time: time(ctx, c)
          case .signature: signature(ctx, c)
          }
          if !design.isPreparation { particles(ctx, c) }
        }
      } symbols: {
        Image(systemName: symbol)
          .font(.system(size: 32, weight: .semibold))
          .foregroundStyle(.white, color)
          .tag(0)
      }
      .frame(width: 244, height: 194)
      .accessibilityHidden(true)
      if [.leaves, .ice, .shield, .healing, .time].contains(design.style) {
        Image(systemName: symbol)
          .font(.system(size: design.style == .shield ? 42 : 30, weight: .medium))
          .foregroundStyle(.white, color)
          .shadow(color: color.opacity(0.9), radius: 12)
          .scaleEffect(reduced ? 1 : 0.7 + 0.3 * min(1, p / 0.25))
          .offset(y: design.style == .healing ? -p * 22 : 0)
      }
      VStack(spacing: 4) {
        Text(design.feedback).font(.system(size: 23, weight: .heavy, design: .rounded))
          .monospacedDigit()
          .lineLimit(1).minimumScaleFactor(0.6)
          .foregroundStyle(.white).shadow(color: color, radius: 9)
          .background {
            if feedbackBackdrop {
              Capsule().fill(Color(red: 0.025, green: 0.045, blue: 0.07).opacity(0.94))
                .padding(.horizontal, -10).padding(.vertical, -1)
            }
          }
          .frame(width: 244)
        Text(design.event.skill.details.title).font(.system(size: 10, weight: .bold))
          .lineLimit(1).minimumScaleFactor(0.65)
          .foregroundStyle(color).padding(.horizontal, 11).padding(.vertical, 5)
          .background(Color(red: 0.025, green: 0.045, blue: 0.07).opacity(0.95), in: Capsule())
          .overlay { Capsule().strokeBorder(color.opacity(0.55), lineWidth: 0.7) }
      }.offset(y: (design.isEnemy ? 77.0 : -67.0) - (reduced ? 0 : 9 * p))
    }
    .frame(width: 244, height: 194)
    .opacity(visibility)
    .allowsHitTesting(false)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(design.event.skill.details.title)、\(design.feedback)")
    .accessibilityIdentifier("battle.otomo.activation")
  }
  private func signature(_ context: GraphicsContext, _ center: CGPoint) {
    var layer = context
    layer.translateBy(x: center.x - 78, y: center.y - 52)
    drawing.draw(
      in: layer, size: CGSize(width: 156, height: 102),
      progress: p, reducedMotion: reduced)
    if !design.isPreparation {
      ring(context, center, radius: 24 + 40 * p, opacity: (1 - p) * 0.45, width: 1)
    }
  }

  func ring(
    _ ctx: GraphicsContext, _ c: CGPoint, radius r: Double, squash: Double = 0.62,
    opacity: Double = 1, width: Double = 2
  ) {
    let path = Path(
      ellipseIn: CGRect(x: c.x - r, y: c.y - r * squash, width: 2 * r, height: 2 * r * squash))
    ctx.stroke(path, with: .color(color.opacity(opacity)), lineWidth: width)
  }
  func line(_ ctx: GraphicsContext, _ path: Path, width: Double = 2, opacity: Double = 1) {
    var glow = ctx
    glow.addFilter(.blur(radius: 5))
    glow.stroke(
      path, with: .color(color.opacity(opacity * 0.6)),
      style: StrokeStyle(lineWidth: width + 6, lineCap: .round, lineJoin: .round))
    ctx.stroke(
      path, with: .color(color.opacity(opacity)),
      style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    ctx.stroke(
      path, with: .color(.white.opacity(opacity * 0.85)),
      style: StrokeStyle(lineWidth: max(0.7, width * 0.22), lineCap: .round, lineJoin: .round))
  }
  func particles(_ ctx: GraphicsContext, _ c: CGPoint) {
    for i in 0..<18 {
      let t = max(0, (p - 0.17 - Double(i % 4) * 0.025) / 0.75)
      guard t > 0 else { continue }
      let a = Double(i) * 2.39996
      let d = 19 + (34 + Double(i % 5) * 11) * (1 - pow(1 - min(1, t), 3))
      let x = c.x + cos(a) * d
      let y = c.y + sin(a) * d * 0.72 + (design.style == .healing ? -22 * t : 16 * t * t)
      let r = (i % 3 == 0 ? 2.5 : 1.3) * (1 - t * 0.65)
      let a2 = max(0, 1 - t)
      ctx.fill(
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
        with: .color((i % 3 == 0 ? .white : color).opacity(a2)))
    }
  }
  func kick(_ ctx: GraphicsContext, _ c: CGPoint) {
    for i in 0..<3 {
      let t = max(0, min(1, (p - Double(i) * 0.10) * 1.8))
      guard t > 0 else { continue }
      var path = Path()
      path.move(to: CGPoint(x: c.x - 85, y: c.y + 28 - Double(i) * 10))
      path.addQuadCurve(
        to: CGPoint(x: c.x + 20 + t * 30, y: c.y - 22 + Double(i) * 14),
        control: CGPoint(x: c.x - 16, y: c.y - 58))
      line(
        ctx, path.trimmedPath(from: max(0, t - 0.55), to: t), width: 4 - Double(i),
        opacity: 1 - t * 0.6)
    }
    impact(ctx, c)
  }
  func impact(_ ctx: GraphicsContext, _ c: CGPoint) {
    let t = max(0, (p - 0.22) / 0.7)
    guard p > 0.22 else { return }
    ring(
      ctx, c, radius: 18 + 65 * t, squash: 0.8, opacity: max(0, 1 - t), width: 2.5 * (1 - t) + 0.5)
    for i in 0..<8 {
      let a = Double(i) * .pi / 4 + 0.22
      var path = Path()
      let a1 = 12 + 30 * t
      let a2 = 22 + 55 * t
      path.move(to: CGPoint(x: c.x + cos(a) * a1, y: c.y + sin(a) * a1))
      path.addLine(to: CGPoint(x: c.x + cos(a) * a2, y: c.y + sin(a) * a2))
      ctx.stroke(path, with: .color(color.opacity(max(0, 1 - t * 1.5))), lineWidth: 2)
    }
  }
  func lightning(_ ctx: GraphicsContext, _ c: CGPoint) {
    for i in 0..<2 {
      let t = max(0, min(1, (p - Double(i) * 0.15) * 2.3))
      guard t > 0 else { continue }
      let x = c.x + Double(i) * 25 - 12
      var path = Path()
      path.move(to: CGPoint(x: x + 18, y: c.y - 86))
      path.addLines([
        CGPoint(x: x - 8, y: c.y - 42), CGPoint(x: x + 10, y: c.y - 43),
        CGPoint(x: x - 14, y: c.y + 3), CGPoint(x: x + 7, y: c.y - 4),
        CGPoint(x: x - 5, y: c.y + 25),
      ])
      line(ctx, path.trimmedPath(from: 0, to: t), width: 3, opacity: max(0, 1 - (p - 0.5) * 2.2))
    }
    impact(ctx, c)
  }
  func fire(_ ctx: GraphicsContext, _ c: CGPoint) {
    for i in 0..<7 {
      let t = max(0, min(1, (p - Double(i) * 0.025) * 1.5))
      let side = Double(i) - 3
      var path = Path()
      path.move(to: CGPoint(x: c.x + side * 10, y: c.y + 27))
      path.addCurve(
        to: CGPoint(x: c.x + side * 7 + sin(p * 9 + side) * 12, y: c.y - 28 - 45 * t),
        control1: CGPoint(x: c.x + side * 16 - 18, y: c.y - 3),
        control2: CGPoint(x: c.x + side * 7 + 20, y: c.y - 22))
      line(ctx, path.trimmedPath(from: max(0, t - 0.6), to: t), width: 7 - abs(side), opacity: 0.95)
    }
    ring(ctx, c, radius: 20 + 65 * p, squash: 0.35, opacity: 1 - p, width: 2)
  }
  func leaves(_ ctx: GraphicsContext, _ c: CGPoint) {
    ring(ctx, c, radius: 35 + 20 * p, squash: 0.85, opacity: 1 - p * 0.7, width: 1.2)
    for i in 0..<7 {
      let a = Double(i) * .pi * 2 / 7 + p * 2.4
      let r = 28 + 35 * p
      let point = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r * 0.7)
      var layer = ctx
      layer.translateBy(x: point.x, y: point.y)
      layer.rotate(by: .radians(a + 0.5))
      var path = Path()
      path.move(to: CGPoint(x: -7, y: 0))
      path.addQuadCurve(to: CGPoint(x: 7, y: 0), control: CGPoint(x: 0, y: -8))
      path.addQuadCurve(to: CGPoint(x: -7, y: 0), control: CGPoint(x: 0, y: 8))
      layer.fill(path, with: .color(color.opacity(1 - p * 0.6)))
    }
  }
  func ice(_ ctx: GraphicsContext, _ c: CGPoint) {
    for i in 0..<6 {
      let a = Double(i) * .pi / 3 - .pi / 2
      let r = 24 + 18 * p
      let x = c.x + cos(a) * r
      let y = c.y + sin(a) * r
      var path = Path()
      path.move(to: CGPoint(x: x, y: y - 16))
      path.addLines([
        CGPoint(x: x + 5, y: y), CGPoint(x: x, y: y + 12), CGPoint(x: x - 5, y: y),
        CGPoint(x: x, y: y - 16),
      ])
      ctx.fill(path, with: .color(color.opacity(0.18)))
      line(ctx, path, width: 1.2, opacity: 0.8)
    }
    ring(ctx, c, radius: 46 + 15 * p, squash: 0.9, opacity: 1 - p * 0.6, width: 1)
  }
  func healing(_ ctx: GraphicsContext, _ c: CGPoint) {
    for i in 0..<3 {
      let t = (p + Double(i) * 0.22).truncatingRemainder(dividingBy: 1)
      ring(
        ctx, CGPoint(x: c.x, y: c.y + 25 - 55 * t), radius: 20 + 30 * t, squash: 0.27,
        opacity: sin(.pi * t) * 0.8, width: 1.6)
    }
    for i in 0..<5 {
      let t = (p + Double(i) * 0.19).truncatingRemainder(dividingBy: 1)
      let x = c.x + Double(i - 2) * 21
      let y = c.y + 33 - t * 88
      var cross = Path()
      cross.move(to: CGPoint(x: x - 3, y: y))
      cross.addLine(to: CGPoint(x: x + 3, y: y))
      cross.move(to: CGPoint(x: x, y: y - 3))
      cross.addLine(to: CGPoint(x: x, y: y + 3))
      ctx.stroke(cross, with: .color(color.opacity(sin(.pi * t))), lineWidth: 1.6)
    }
  }
  func shield(_ ctx: GraphicsContext, _ c: CGPoint) {
    for row in -1...1 {
      for col in -2...2 {
        let x = c.x + Double(col) * 23 + Double(abs(row) % 2) * 11.5
        let y = c.y + Double(row) * 20
        var hex = Path()
        for j in 0..<6 {
          let a = Double(j) * .pi / 3 + .pi / 6
          let q = CGPoint(x: x + cos(a) * 12, y: y + sin(a) * 12)
          if j == 0 { hex.move(to: q) } else { hex.addLine(to: q) }
        }
        hex.closeSubpath()
        ctx.fill(hex, with: .color(color.opacity(0.07)))
        ctx.stroke(hex, with: .color(color.opacity(0.35 + 0.3 * sin(.pi * p))), lineWidth: 0.8)
      }
    }
    ring(ctx, c, radius: 48 + 12 * p, squash: 0.85, opacity: 1 - p * 0.5, width: 1.5)
  }
  func time(_ ctx: GraphicsContext, _ c: CGPoint) {
    ring(ctx, c, radius: 43, squash: 1, opacity: 0.9, width: 1.3)
    ring(ctx, c, radius: 51, squash: 1, opacity: 0.4, width: 0.7)
    for i in 0..<12 {
      let a = Double(i) * .pi / 6 - p * 0.8
      var mark = Path()
      mark.move(to: CGPoint(x: c.x + cos(a) * 37, y: c.y + sin(a) * 37))
      mark.addLine(to: CGPoint(x: c.x + cos(a) * 42, y: c.y + sin(a) * 42))
      ctx.stroke(mark, with: .color(color.opacity(0.8)), lineWidth: 1.3)
    }
    var arc = Path()
    arc.addArc(
      center: c, radius: 51, startAngle: .degrees(30 - p * 180), endAngle: .degrees(130 - p * 180),
      clockwise: false)
    line(ctx, arc, width: 2)
  }
}
