import SwiftUI

/// Follow the actual question edge, including when a long set of answers scrolls.
struct PracticeDeckEdge: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

struct PracticeDeckBackground: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content.backgroundPreferenceValue(PracticeDeckEdge.self) { anchor in
            GeometryReader { proxy in
                if let anchor {
                    let top = max(0, proxy[anchor].minY - 8)
                    let height = max(0, proxy.size.height - top)
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .overlay {
                            LinearGradient(colors: [PracticePalette.accent.opacity(0.08), PracticePalette.ink.opacity(0.56)],
                                           startPoint: .top, endPoint: .bottom)
                        }
                        .mask {
                            LinearGradient(stops: [.init(color: .clear, location: 0),
                                                   .init(color: .black, location: min(1, 88 / max(1, height)))],
                                           startPoint: .top, endPoint: .bottom)
                        }
                        .opacity(reduceTransparency ? 0 : 1)
                        .background(reduceTransparency ? PracticePalette.cloud : Color.clear)
                        .frame(height: height)
                        .offset(y: top)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// The same artwork always selects the same colors, including when a course overrides its background.
struct PracticeAreaTheme {
    let enemy: Color
    let player: Color
    let combo: Color
    let menu: Color

    private init(_ enemy: String, _ player: String, _ combo: String, _ menu: String) {
        self.enemy = Color(hex: enemy)
        self.player = Color(hex: player)
        self.combo = Color(hex: combo)
        self.menu = Color(hex: menu)
    }

    static let sky = Self("1969B3", "2076B9", "104C8D", "247AC1")
    static let forest = Self("10564D", "146659", "0B403C", "1C7769")
    static let amber = Self("97501E", "A55B1C", "683717", "B16321")
    static let violet = Self("454389", "514B92", "2D2A62", "5B53AB")
    static let cocoa = Self("844220", "985229", "602D18", "A65627")
    static let teal = Self("09596E", "0D697D", "073E55", "10768B")
    static let berry = Self("823552", "994161", "62233D", "9D4368")
    static let night = Self("282451", "383753", "231D49", "493681")

    static func resolve(_ background: String) -> Self {
        switch background {
        case "itBasicBattleBackground", "beginnerBackground", "timeBeginnerBackground",
             "dailyBackground", "sgBasicBackground", "nwBasicBackground",
             "scRelatedBackground", "computerSystemBackground": return .sky
        case "itStrategyBattleBackground", "appliedStrategyBackground", "infoTechnologyBackground",
             "advancedBackground", "timeAdvancedBackground", "sgPracticeBackground",
             "dbDesignBackground", "DungeonSkyDefenseBackground": return .amber
        case "itTechnologyBattleBackground", "infoBasicBackground", "kikakuBackground",
             "unyouHoshuBackground", "sgThreatsBackground", "dbBasicBackground",
             "nwOperationsBackground", "DungeonStorybookForestBackground": return .forest
        case "itManagementBattleBackground", "infoManagementBackground", "intermediateBackground",
             "timeIntermediateBackground", "ESsecurityBackground", "nwSecurityBackground",
             "scAttacksBackground", "dbOperationsBackground", "DungeonSkyTrialBackground": return .violet
        case "appliedBasicBackground", "appliedTechnologyBackground", "sekkeiBackground",
             "DungeonStorybookTerracottaDepthBackground": return .cocoa
        case "databaseBackground", "networkBackground", "netwarkTusinBackground",
             "kaihatuBackground", "scTechnologyBackground", "nwDesignBackground",
             "DungeonClockworkRuinsBackground": return .teal
        case "infoStrategyBackground", "appliedManagementBackground", "sgManagementBackground",
             "dbSQLBackground", "scManagementBackground", "securityBackground",
             "softHardBackground", "DungeonStorybookLavenderCaveBackground": return .berry
        default: return .night
        }
    }
}

private enum PracticeAreaThemeKey: EnvironmentKey {
    static let defaultValue = PracticeAreaTheme.night
}

extension EnvironmentValues {
    var practiceAreaTheme: PracticeAreaTheme {
        get { self[PracticeAreaThemeKey.self] }
        set { self[PracticeAreaThemeKey.self] = newValue }
    }
}

struct PracticeEnemyHUD: View {
    @Environment(\.practiceAreaTheme) private var theme
    let name: String
    let level: Int?
    let hp: Int
    let maximum: Int
    let isMotionEnabled: Bool

    var body: some View {
        let hpText = "\(max(0, hp)) / \(maximum)"
        let shape = RoundedRectangle(cornerRadius: 17, style: .continuous)
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                if let level {
                    Text("Lv.\(level)")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .foregroundStyle(PracticePalette.night)
                        .background(PracticePalette.gold.gradient, in: Capsule())
                        .fixedSize()
                }
                Text(name).lineLimit(1).minimumScaleFactor(0.78)
                Spacer(minLength: 0)
                Text(hpText).monospacedDigit().lineLimit(1).minimumScaleFactor(0.68).layoutPriority(1)
            }
            .foregroundStyle(.white)
            .font(.system(size: 14, weight: .bold, design: .rounded))
            PracticeHealthBar(hp: hp, maximum: maximum, enemy: true, isMotionEnabled: isMotionEnabled)
        }
        .padding(.horizontal, 12)
        .frame(height: 46)
        .background(theme.enemy, in: shape)
        .overlay { shape.strokeBorder(.white.opacity(0.6), lineWidth: 1.5) }
        .shadow(color: PracticePalette.night.opacity(0.3), radius: 2, y: 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name)のHP")
        .accessibilityValue(level.map { "レベル\($0)、\(hpText)" } ?? hpText)
    }
}

private struct PracticeHealthBar: View {
    let hp: Int
    let maximum: Int
    let enemy: Bool
    let isMotionEnabled: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let fraction = min(1, max(0, CGFloat(hp) / CGFloat(max(1, maximum))))
        let animate = isMotionEnabled && !reduceMotion
        let colors = enemy ? [Color(hex: "FF9970"), Color(hex: "FF4368")]
                           : [Color(hex: "60E4D1"), Color(hex: "95F58C")]
        GeometryReader { proxy in
            let width = proxy.size.width * fraction
            ZStack(alignment: .leading) {
                Color.white.opacity(0.18)
                PracticePalette.gold.frame(width: width)
                    .animation(animate ? .easeOut(duration: 0.35).delay(0.14) : nil, value: fraction)
                LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
                    .overlay(alignment: .top) { Color.white.opacity(0.35).frame(height: 2) }
                    .frame(width: width)
                    .animation(animate ? .easeOut(duration: 0.16) : nil, value: fraction)
                ForEach(1..<5) { tick in
                    PracticePalette.night.opacity(0.4).frame(width: 1)
                        .offset(x: proxy.size.width * CGFloat(tick) / 5)
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: 9)
        .accessibilityHidden(true)
    }
}

struct PracticePlayerHUD<Portrait: View>: View {
    @Environment(\.practiceAreaTheme) private var theme
    let hp: Int
    let maximum: Int
    let shield: Int
    let combo: Int
    var isSkillReady = false
    var isPulsing = false
    let showsMultiplier: Bool
    let isMotionEnabled: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewBuilder let portrait: () -> Portrait

    var body: some View {
        let hpText = "\(max(0, hp))/\(maximum)"
        let celebrate = isPulsing && isMotionEnabled && !reduceMotion
        HStack(spacing: 10) {
            portrait()
                .frame(width: 44, height: 44)
                .background(Color(hex: "FAF0CE"), in: Circle())
                .background(Circle().fill(PracticePalette.gold).padding(-2))
                .rotationEffect(.degrees(celebrate ? -10 : 0))
                .offset(y: celebrate ? -6 : 0)
                .animation(isMotionEnabled && !reduceMotion ? .spring(response: 0.25, dampingFraction: 0.52) : nil,
                           value: celebrate)
            VStack(spacing: 4) {
                HStack(spacing: 5) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 5) {
                            Image(systemName: "heart.fill").foregroundStyle(Color(hex: "FF809A"))
                            Text(hpText)
                        }
                        Text(hpText).font(.system(size: 13, weight: .heavy, design: .rounded))
                    }
                    .monospacedDigit()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("あなたのHP")
                    .accessibilityValue(hpText)
                    Spacer(minLength: 0)
                    if shield > 0 { OtomoSkillStatus(shield: shield).fixedSize() }
                }
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                PracticeHealthBar(hp: hp, maximum: maximum, enemy: false, isMotionEnabled: isMotionEnabled)
            }
            PracticeComboMeter(count: combo, isPulsing: isPulsing, showsMultiplier: showsMultiplier, isMotionEnabled: isMotionEnabled)
        }
        .padding(.trailing, 4)
        .frame(height: 44)
        .background {
            if isSkillReady {
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: "BC431D"), theme.player, theme.combo],
                                         startPoint: .leading, endPoint: .trailing))
                    .overlay { Capsule().strokeBorder(PracticePalette.gold, lineWidth: 2) }
                    .shadow(color: Color.orange.opacity(0.8), radius: 6)
            } else {
                Capsule().fill(theme.player)
            }
        }
    }
}

struct PracticeSkillBadge: View {
    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "bolt.fill")
            Text("タップ")
        }
        .font(.system(size: 12, weight: .black, design: .rounded))
        .foregroundStyle(PracticePalette.night)
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background(LinearGradient(colors: [.white, PracticePalette.gold, .orange],
                                   startPoint: .top, endPoint: .bottom), in: Capsule())
        .overlay { Capsule().strokeBorder(.white, lineWidth: 1) }
        .shadow(color: PracticePalette.night.opacity(0.7), radius: 2, y: 1)
        .fixedSize()
    }
}

struct PracticeComboMeter: View {
    @Environment(\.practiceAreaTheme) private var theme
    let count: Int
    var isPulsing = false
    let showsMultiplier: Bool
    let isMotionEnabled: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let multiplier = String(format: "%.1f", MonsterComboSystem.multiplier(for: count))
        let motion = isMotionEnabled && !reduceMotion
        HStack(spacing: 4) {
            Image(systemName: "flame.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(count > 0 ? PracticePalette.gold : Color.white.opacity(0.55))
            Text("\(count)")
                .font(.system(size: count >= 100 ? 14 : count >= 10 ? 20 : 25,
                              weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(PracticePalette.gold)
                .fixedSize()
            VStack(spacing: 1) {
                Text("COMBO").tracking(0.4)
                if showsMultiplier && count >= 2 {
                    Text("×\(multiplier)").foregroundStyle(PracticePalette.gold)
                } else {
                    HStack(spacing: 3) {
                        ForEach(MonsterComboSystem.tiers.reversed(), id: \.requiredStreak) { tier in
                            Image(systemName: "star.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(count >= tier.requiredStreak ? PracticePalette.gold : .white.opacity(0.35))
                        }
                    }
                }
            }
            .font(.system(size: 10, weight: .black, design: .rounded))
            .foregroundStyle(.white)
            .fixedSize()
        }
        .lineLimit(1)
        .padding(.leading, 8)
        .padding(.trailing, 13)
        .frame(minWidth: 118, minHeight: 38)
        .fixedSize()
        .background(theme.combo, in: Capsule())
        .overlay { Capsule().strokeBorder(count >= 2 ? PracticePalette.gold : .white.opacity(0.24), lineWidth: 1.5) }
        .scaleEffect(motion && isPulsing ? 1.07 : 1, anchor: .trailing)
        .animation(motion ? .spring(response: 0.24, dampingFraction: 0.55) : nil, value: isPulsing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count)コンボ" + (showsMultiplier ? "、攻撃倍率\(multiplier)倍" : ""))
    }
}

struct PracticeMenuButton: View {
    @Environment(\.practiceAreaTheme) private var theme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 20, weight: .black))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(theme.menu.gradient, in: Circle())
                .overlay { Circle().strokeBorder(PracticePalette.gold, lineWidth: 2) }
                .shadow(color: PracticePalette.night.opacity(0.4), radius: 2, y: 2)
        }
        .accessibilityLabel("メニュー")
        .buttonStyle(PracticePressStyle())
    }
}
