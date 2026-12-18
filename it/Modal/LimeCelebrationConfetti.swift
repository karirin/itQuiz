import SwiftUI

/// 全問正解の2回のジャンプだけに同期する、有限時間の紙吹雪。
struct LimeCelebrationConfetti: View {
    let bursts: [Date]
    @State private var isFinished = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0,
                                paused: isFinished)) { timeline in
            Canvas { context, size in
                for (burst, startedAt) in bursts.enumerated() {
                    let elapsed = timeline.date.timeIntervalSince(startedAt)
                    for index in 0..<(burst == 0 ? 48 : 20) {
                        drawPaper(context: context, size: size, elapsed: elapsed, index: index, burst: burst)
                    }
                }
            }
        }
        .clipped()
        .task(id: bursts.count) {
            isFinished = false
            do { try await Task.sleep(nanoseconds: 10_000_000_000) }
            catch { return }
            isFinished = true
        }
    }

    private func drawPaper(context: GraphicsContext, size: CGSize, elapsed: Double, index: Int, burst: Int) {
        func random(_ channel: Double) -> Double {
            let value = sin(Double(index + burst * 101) * 127.1 + channel * 311.7) * 43758.5453
            return value - floor(value)
        }
        let elapsed = elapsed - random(12) * 0.22
        let rise = 0.7 + 0.3 * random(13)
        let fallDuration = 6.8 + 1.5 * random(7)
        let duration = rise + fallDuration
        guard elapsed >= 0, elapsed <= duration else { return }
        let fraction = elapsed / duration
        let depth = 0.72 + 0.28 * random(1)
        let laneMin = size.width * 0.14
        let laneMax = size.width * 0.46
        let laneX = laneMin + random(2) * (laneMax - laneMin)
        let apexY = size.height * (0.10 + 0.26 * random(3))
        let launchX = size.width * (0.02 + 0.02 * random(5))
        let launchY = size.height * (0.70 + 0.03 * random(6))
        let lift = min(1, elapsed / rise)
        let ease = 1 - pow(1 - lift, 2)
        let fall = max(0, (elapsed - rise) / fallDuration)
        let phase = random(8) * .pi * 2
        let flutter = sin(elapsed * 1.65 + phase) * (4 + 4 * random(4)) + sin(elapsed * 0.7 + phase) * 2
        let sideX = min(laneMax + 4, max(laneMin - 4, laneX + flutter))
        let pathX = launchX + (sideX - launchX) * ease
        let dimensions = [CGSize(width: 8, height: 13), CGSize(width: 9, height: 9), CGSize(width: 6, height: 16)][index % 3]
        let width = dimensions.width * depth
        let height = dimensions.height * depth
        let x = index % 2 == 0 ? pathX : size.width - pathX - width
        let y = elapsed < rise ? launchY + (apexY - launchY) * ease : apexY + (size.height - apexY + 18) * pow(fall, 1.06)
        let spin = (random(10) > 0.5 ? 1.0 : -1.0) * (140 + 160 * random(11))
        let rotation = random(9) * 100 - 50 + spin * fraction
        let colors = ["DDB34D", "66B99A", "DDB34D", "F0D79A", "66B99A", "DFA58E"]
        var paper = context
        paper.opacity = (0.65 + 0.3 * depth) * (fraction > 0.94 ? (1 - fraction) / 0.06 : 1)
        paper.translateBy(x: x, y: y)
        paper.rotate(by: .degrees(rotation))
        paper.scaleBy(x: max(0.15, abs(cos(phase + elapsed * 85 * .pi / 180))),
                      y: cos(sin(elapsed * 1.8 + phase) * 28 * .pi / 180))
        paper.fill(Path(roundedRect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height), cornerRadius: 1.5),
                   with: .color(Color(hex: colors[index % colors.count])))
    }
}
