import SwiftUI

/// 採用したノックの接触フレーム（90 / 60秒）から広がる、2つの波紋。
struct LimeKnockRipples: View {
    let startedAt: Date
    @State private var isFinished = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: isFinished)) { timeline in
            Canvas { context, size in
                let elapsed = timeline.date.timeIntervalSince(startedAt)
                for index in 0..<2 {
                    let time = (elapsed - 1.5 - Double(index) * 0.15) / 1.05
                    guard time >= 0, time < 1 else { continue }
                    let progress = 1 - pow(1 - time, 3)
                    let scale: Double
                    let opacity: Double
                    if progress < 0.14 {
                        scale = 0.45 + 0.55 * progress / 0.14
                        opacity = 0.75 * progress / 0.14
                    } else {
                        let fade = (progress - 0.14) / 0.86
                        scale = 1 + 3.7 * fade
                        opacity = 0.75 * (1 - fade)
                    }
                    let radius = CGFloat(25 * scale)
                    let circle = Path(ellipseIn: CGRect(
                        x: size.width * 0.5 - radius,
                        y: size.height * 0.44 - radius,
                        width: radius * 2, height: radius * 2
                    ))
                    var ring = context
                    ring.addFilter(.shadow(color: Color(hex: "9EE5CF").opacity(0.22 * opacity), radius: 7))
                    ring.stroke(circle, with: .color(Color(hex: "54AE92").opacity(0.7 * opacity)), lineWidth: 2)
                }
            }
        }
        .task(id: startedAt) {
            isFinished = false
            do { try await Task.sleep(nanoseconds: 3_000_000_000) }
            catch { return }
            isFinished = true
        }
    }
}
