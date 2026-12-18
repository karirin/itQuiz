import SwiftUI

struct LimeStreakArt: View {
    var costume: LimeCostume
    var phase: LimeStreakPhase

    var body: some View {
        Image(costume.artwork(for: phase))
            .resizable()
            .scaledToFit()
            .accessibilityLabel("\(costume.title)・\(phase.expression)")
    }
}

struct LimeStreakPalette {
    let background: Color
    let accent: Color
    let ink: Color

    init(costume: LimeCostume) {
        switch costume {
        case .wizard, .musician: self.init("35255D", "8B63C5", "FFF1CF")
        case .ninja, .space, .sleepy: self.init("1C2D4D", "547FA8", "ECF8EA")
        case .pirate, .study: self.init("DF765A", "F5B95A", "342941")
        case .chef, .dragon: self.init("F2BD56", "E98C43", "352941")
        case .detective, .santa: self.init("326C70", "77B8A4", "FFF1CD")
        case .scientist, .raincoat: self.init("3B65B0", "78C0D1", "F2F8D9")
        case .artist, .cheer: self.init("C95887", "EA8CB3", "FFF0CB")
        case .gardener, .classic: self.init("C4DE6C", "9ABC49", "1E422F")
        case .samurai: self.init("963749", "D96E68", "FFF0CD")
        case .party, .hero: self.init("F7D876", "EAA24D", "352941")
        }
    }

    init(phase: LimeStreakPhase) {
        switch phase {
        case .night: self.init("302858", "8E69BA", "FFF2D0")
        case .urgent: self.init("553345", "CD7558", "FFF0D8")
        case .done: self.init("D8ED91", "A5D572", "203D2D")
        case .expired, .unavailable: self.init("354C47", "718B78", "F1F2D8")
        case .evening: self.init("294C40", "88B586", "F5F4D7")
        }
    }

    private init(_ background: String, _ accent: String, _ ink: String) {
        self.background = Self.color(background)
        self.accent = Self.color(accent)
        self.ink = Self.color(ink)
    }

    private static func color(_ hex: String) -> Color {
        let value = UInt64(hex, radix: 16) ?? 0
        return Color(red: Double((value >> 16) & 255) / 255,
                     green: Double((value >> 8) & 255) / 255,
                     blue: Double(value & 255) / 255)
    }
}

struct LimeStreakCounter: View {
    var count: Int
    var style: Int = 0
    var ink: Color = .primary
    var compact = false

    private var number: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(count, format: .number.grouping(.never))
                .font(.system(size: compact ? 25 : count >= 100 ? 43 : 50, weight: .black, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text("日").font(.system(size: 11, weight: .bold))
        }
        .foregroundStyle(ink)
    }

    private func flame(_ size: CGFloat) -> some View {
        Image(systemName: "flame.fill")
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(.orange.gradient)
            .shadow(color: .orange.opacity(0.25), radius: 2, y: 1)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    var body: some View {
        switch compact ? 0 : style {
        case 1:
            ZStack {
                flame(70)
                number.padding(.top, 20)
            }
        case 2:
            HStack(spacing: 4) { flame(33); number }
                .padding(.horizontal, 12).padding(.vertical, 3)
                .background(.black.opacity(0.18), in: Capsule())
        case 3:
            HStack(spacing: 3) { flame(24); number; flame(24) }
        case 4:
            number.padding(.horizontal, 19).padding(.vertical, 3)
                .background(.black.opacity(0.12), in: Capsule())
                .overlay(Capsule().stroke(.orange, lineWidth: 2))
                .overlay(alignment: .topTrailing) { flame(26).offset(x: 5, y: -9) }
        case 5:
            HStack(spacing: 4) { flame(36); number }
                .padding(.bottom, 4)
                .overlay(alignment: .bottom) { Capsule().fill(.orange).frame(height: 3) }
                .rotationEffect(.degrees(-6))
        case 6:
            HStack(spacing: 4) { number; flame(39).rotationEffect(.degrees(12)) }
        case 7:
            VStack(spacing: -4) {
                flame(28)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(count)").font(.system(size: count >= 100 ? 29 : 34, weight: .black, design: .rounded)).minimumScaleFactor(0.6)
                    Text("日").font(.system(size: 11, weight: .bold))
                }.foregroundStyle(ink)
            }
        case 8:
            HStack(spacing: 5) { flame(34); number }
                .padding(.horizontal, 10).padding(.vertical, 3)
                .background(.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
                .rotationEffect(.degrees(-4))
        case 9:
            number.padding(.horizontal, 22).padding(.vertical, 4)
                .background(.black.opacity(0.15), in: RoundedRectangle(cornerRadius: 17))
                .overlay(alignment: .leading) { flame(24).offset(x: -2) }
                .overlay(alignment: .trailing) { flame(24).offset(x: 2) }
        default:
            HStack(spacing: compact ? 4 : 5) { flame(compact ? 23 : 37); number }
        }
    }
}

struct LimeStreakSmallTile: View {
    var presentation: LimeStreakPresentation
    private var palette: LimeStreakPalette { .init(costume: presentation.costume) }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                palette.background
                Ellipse().fill(palette.accent.opacity(0.5))
                    .frame(width: geometry.size.width * 1.25, height: geometry.size.height * 0.8)
                    .rotationEffect(.degrees(-20))
                    .offset(x: 18, y: geometry.size.height * 0.48)
                LimeStreakArt(costume: presentation.costume, phase: presentation.phase)
                    .frame(width: geometry.size.width * 1.06, height: geometry.size.height * 0.8)
                    .offset(y: geometry.size.height * 0.40)
                LinearGradient(colors: [palette.background, palette.background.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: geometry.size.height * 0.45)
                if presentation.phase == .unavailable {
                    Text("アプリを開いて始めよう")
                        .font(.system(size: 12, weight: .bold)).foregroundStyle(palette.ink)
                        .padding(12)
                } else {
                    LimeStreakCounter(count: presentation.count, style: presentation.costume.counterStyle, ink: palette.ink)
                        .frame(maxWidth: geometry.size.width - 16, maxHeight: 70)
                        .padding(.top, 6)
                }
            }
            .clipped()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("連続ログイン\(presentation.count)日。\(presentation.phase.expression)")
    }
}

struct LimeStreakBanner: View {
    var presentation: LimeStreakPresentation
    var isPreview = false
    var previewSeconds: TimeInterval = 4_424
    private var palette: LimeStreakPalette { .init(phase: presentation.phase) }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                palette.background
                Ellipse().fill(palette.accent.opacity(0.45))
                    .frame(width: geometry.size.width * 0.7, height: geometry.size.height * 1.1)
                    .rotationEffect(.degrees(-20))
                    .offset(x: geometry.size.width * 0.55, y: 30)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill").font(.system(size: 26)).foregroundStyle(.orange.gradient)
                        Text("\(presentation.count)").font(.system(size: 30, weight: .black, design: .rounded)).monospacedDigit()
                        Text("日連続").font(.system(size: 11, weight: .bold))
                    }
                    Group {
                        switch presentation.phase {
                        case .done: Text("記録更新！")
                        case .expired: Text("今日から、また")
                        case .unavailable: Text("ライムと続けよう")
                        default:
                            if isPreview {
                                Text(Self.countdown(previewSeconds))
                            } else {
                                Text(timerInterval: Date.distantPast...presentation.deadline, countsDown: true, showsHours: true)
                            }
                        }
                    }
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                    .padding(.top, 2)
                    Text(subtitle).font(.system(size: 11, weight: .semibold)).opacity(0.8)
                    Text(presentation.nudge).font(.system(size: 11, weight: .bold))
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                }
                .foregroundStyle(palette.ink)
                .padding(.leading, 14).padding(.vertical, 10)
                .frame(width: geometry.size.width * 0.64, alignment: .leading)
                LimeStreakArt(costume: presentation.costume, phase: presentation.phase)
                    .frame(width: min(geometry.size.width * 0.4, 112), height: min(geometry.size.height - 8, 112))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, 2).padding(.bottom, 3)
                if presentation.phase == .done {
                    Image(systemName: "checkmark.seal").foregroundStyle(palette.ink)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(10)
                }
            }
            .clipped()
        }
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        switch presentation.phase {
        case .done: return "今日のログイン、完了"
        case .expired: return "新しい記録をつなごう"
        case .unavailable: return "連続ログインの記録"
        case .urgent: return "今日の締切まで、あと少し"
        default: return "今日の締切まで"
        }
    }

    private static func countdown(_ seconds: TimeInterval) -> String {
        let total = max(Int(seconds), 0)
        return String(format: "%02d:%02d:%02d", total / 3600, total / 60 % 60, total % 60)
    }
}

struct LimeStreakAccessory: View {
    var presentation: LimeStreakPresentation
    var circular = false

    var body: some View {
        Group {
            if circular {
                ZStack {
                    LimeStreakArt(costume: presentation.costume, phase: presentation.phase).opacity(0.2)
                    VStack(spacing: -3) {
                        Image(systemName: "flame.fill").font(.system(size: 25))
                        Text("\(presentation.count)").font(.system(size: presentation.count >= 100 ? 23 : 28, weight: .black, design: .rounded)).minimumScaleFactor(0.7)
                    }
                }
            } else {
                HStack(spacing: 3) {
                    Image(systemName: "flame.fill").font(.system(size: 28))
                    Text("\(presentation.count)").font(.system(size: presentation.count >= 100 ? 27 : 35, weight: .black, design: .rounded)).minimumScaleFactor(0.65).lineLimit(1)
                    Text("日").font(.system(size: 11, weight: .bold))
                    LimeStreakArt(costume: presentation.costume, phase: presentation.phase).frame(maxWidth: 60, maxHeight: 65)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("連続ログイン\(presentation.count)日。\(presentation.phase.expression)")
    }
}
