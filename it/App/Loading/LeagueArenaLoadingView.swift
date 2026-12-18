import SwiftUI

/// ロビーの初回取得中に表示する入場演出。画像は同梱素材だけを使う。
struct LeagueArenaLoadingView: View {
    var isMotionEnabled = true

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
    @ScaledMetric(relativeTo: .title3) private var titleSize = 21.0

    private var isAnimating: Bool {
        isMotionEnabled && scenePhase == .active && !reduceMotion && !isLowPowerMode
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                background
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    Image("LeagueRankGold")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 37, height: 37)
                        .shadow(color: LeagueEntryPalette.gold.opacity(0.22), radius: 9)
                        .accessibilityHidden(true)

                    LeagueEntryCompanion(isAnimating: isAnimating)
                        .frame(height: 228)
                        .padding(.top, 26)

                    Text("読み込み中")
                        .font(.system(size: titleSize, weight: .heavy, design: .rounded))
                        .foregroundStyle(LeagueEntryPalette.ink)
                        .multilineTextAlignment(.center)
                        .padding(.top, 26)

                    LeagueEntryLoadingBar(isAnimating: isAnimating)
                        .frame(width: 136, height: 3)
                        .padding(.top, 26)
                }
                .frame(width: min(max(geometry.size.width - 32, 0), 354))
                .position(x: geometry.size.width / 2, y: geometry.size.height * 0.44)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LeagueEntryPalette.background.ignoresSafeArea())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("読み込み中")
        .accessibilityIdentifier("league.loading")
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }

    private var background: some View {
        GeometryReader { geometry in
            Image("LeagueArenaGold")
                .resizable()
                .scaledToFill()
                .frame(width: geometry.size.width, height: geometry.size.height)
                .scaleEffect(1.06)
                .saturation(0.75)
                .brightness(-0.22)
                .overlay {
                    LinearGradient(stops: [
                        .init(color: LeagueEntryPalette.background.opacity(0.97), location: 0),
                        .init(color: LeagueEntryPalette.background.opacity(0.77), location: 0.23),
                        .init(color: LeagueEntryPalette.background.opacity(0.64), location: 0.48),
                        .init(color: LeagueEntryPalette.background.opacity(0.93), location: 0.72),
                        .init(color: LeagueEntryPalette.background, location: 0.95)
                    ], startPoint: .top, endPoint: .bottom)
                }
                .clipped()
        }
        .accessibilityHidden(true)
    }
}

private enum LeagueEntryPalette {
    static let background = Color(red: 27 / 255, green: 31 / 255, blue: 74 / 255)
    static let gold = Color(red: 1, green: 216 / 255, blue: 107 / 255)
    static let ink = Color(red: 1, green: 248 / 255, blue: 239 / 255)
}

/// 装飾の更新はロビーや背景画像のレイアウトから切り離す。
private struct LeagueEntryCompanion: View {
    let isAnimating: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isAnimating)) { timeline in
            let time = isAnimating ? timeline.date.timeIntervalSinceReferenceDate : 0
            let wave = (1 - cos(time * 2 * .pi / 2.6)) / 2

            ZStack(alignment: .top) {
                RadialGradient(colors: [LeagueEntryPalette.gold.opacity(0.12), .clear],
                               center: UnitPoint(x: 0.5, y: 0.76), startRadius: 0, endRadius: 115)

                Canvas { context, size in
                    drawFloor(in: context, size: size, wave: wave)
                    if isAnimating { drawSparks(in: context, size: size, time: time) }
                }

                Image("SplashCompanionSlime")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 190, height: 190)
                    .scaleEffect(x: 1.025 - wave * 0.045, y: 0.98 + wave * 0.045,
                                 anchor: UnitPoint(x: 0.5, y: 0.82))
                    .shadow(color: Color.mint.opacity(0.23), radius: 16)
                    .offset(y: 8 - wave * 11)
            }
        }
        .accessibilityHidden(true)
    }

    private func drawFloor(in context: GraphicsContext, size: CGSize, wave: Double) {
        let center = CGPoint(x: size.width / 2, y: size.height - 58)
        let glow = 0.32 + wave * 0.16
        let outer = CGRect(x: center.x - 109, y: center.y - 31, width: 218, height: 62)
        let inner = CGRect(x: center.x - 89, y: center.y - 24, width: 178, height: 48)
        var halo = context
        halo.addFilter(.blur(radius: 9))
        halo.stroke(Path(ellipseIn: outer), with: .color(LeagueEntryPalette.gold.opacity(glow)), lineWidth: 3)
        context.stroke(Path(ellipseIn: outer), with: .color(LeagueEntryPalette.gold.opacity(glow)), lineWidth: 1)
        context.stroke(Path(ellipseIn: inner), with: .color(LeagueEntryPalette.gold.opacity(0.17)), lineWidth: 1)

        var shadow = context
        shadow.addFilter(.blur(radius: 5))
        let width = 95 - wave * 20
        let rect = CGRect(x: center.x - width / 2, y: center.y - 4, width: width, height: 16)
        shadow.fill(Path(ellipseIn: rect), with: .color(.black.opacity(0.3 - wave * 0.15)))
    }

    private func drawSparks(in context: GraphicsContext, size: CGSize, time: Double) {
        let positions = [0.16, 0.30, 0.73, 0.84, 0.53, 0.65]
        let delays = [0.0, 2.0, 1.0, 3.0, 0.6, 2.6]
        for index in positions.indices {
            let progress = ((time + delays[index]) / 4).truncatingRemainder(dividingBy: 1)
            let x = 38 + (size.width - 76) * positions[index] + progress * 9
            let y = size.height - 46 - progress * 155
            let radius = index.isMultiple(of: 2) ? 1.5 : 1.0
            let dot = Path(ellipseIn: CGRect(x: x, y: y, width: radius * 2, height: radius * 2))
            context.fill(dot, with: .color(LeagueEntryPalette.gold.opacity(sin(progress * .pi) * 0.8)))
        }
    }
}

private struct LeagueEntryLoadingBar: View {
    let isAnimating: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isAnimating)) { timeline in
            Canvas { context, size in
                let band = min(52, size.width)
                let phase = timeline.date.timeIntervalSinceReferenceDate
                    .truncatingRemainder(dividingBy: 1.8) / 1.8
                let eased = (1 - cos(phase * .pi)) / 2
                let x = isAnimating ? -band + (size.width + band) * eased : (size.width - band) / 2
                let rect = CGRect(x: x, y: 0, width: band, height: size.height)
                context.fill(Path(rect), with: .linearGradient(
                    Gradient(colors: [.clear, LeagueEntryPalette.gold, .clear]),
                    startPoint: CGPoint(x: x, y: 0), endPoint: CGPoint(x: x + band, y: 0)
                ))
            }
        }
        .background(Color.white.opacity(0.07), in: Capsule())
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

#if DEBUG
struct LeagueArenaLoadingView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            LeagueArenaLoadingView()
                .previewDisplayName("リーグ入場")

            LeagueArenaLoadingView(isMotionEnabled: false)
                .previewLayout(.fixed(width: 320, height: 568))
                .previewDisplayName("小さい画面・動きを減らす")
        }
    }
}
#endif
