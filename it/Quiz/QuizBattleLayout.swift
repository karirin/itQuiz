import SwiftUI

/// Answer space depends on the viewport, never on the current question's length.
/// The answer area stays put while QuizBattleReadingLayout shares the space above it.
struct QuizBattleLayoutMetrics {
    static let groundedStageBottomInset: CGFloat = 14
    static let spriteBottomInset: CGFloat = 2

    let availableHeight: CGFloat
    let isPad: Bool
    var reservedFooterHeight: CGFloat = 0

    var answerHeight: CGFloat {
        let fourAnswerHeight: CGFloat = isPad ? 352 : 276
        return min(fourAnswerHeight, availableHeight * 0.46)
    }

    func passportStageHeight(topInset: CGFloat, bottomInset: CGFloat) -> CGFloat {
        // The background fills the full screen, while this stack starts below the top safe area.
        let fullHeight = availableHeight + topInset + bottomInset
        let stageTop = topInset + 46 + 8
        let ground = fullHeight * 0.44
        return max(44, min(ground - stageTop, availableHeight * 0.39))
    }

    func stageHeight(groundPosition: CGFloat, topInset: CGFloat, bottomInset: CGFloat) -> CGFloat {
        let fullHeight = availableHeight + topInset + bottomInset
        let stageTop = topInset + 46 + 8
        return max(44, fullHeight * groundPosition - stageTop
                   + Self.groundedStageBottomInset + Self.spriteBottomInset)
    }

    var monsterSize: CGFloat {
        let maximumSize: CGFloat = isPad ? 190 : 160
        let minimumSize: CGFloat = reservedFooterHeight > 0 ? 88 : 116
        let readingHeight = availableHeight - reservedFooterHeight
        return min(maximumSize, max(minimumSize, (readingHeight - 440) * 0.5))
    }

    var questionMaximumHeight: CGFloat {
        min(isPad ? 320 : 270, max(88, availableHeight * 0.36))
    }
}

/// The choices take their full height. The monster and question share what remains.
struct PracticeBattleLayout: Layout {
    static let questionBarHeight: CGFloat = 36
    let metrics: QuizBattleLayoutMetrics
    let groundedStageHeight: CGFloat?
    var keepsGroundedStage = false
    var minimumStageHeight: CGFloat = 0
    var showsQuestionBar = false
    private let spacing: CGFloat = 8
    private let bottomInset: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        let allocation = allocate(width: width, subviews: subviews)
        return CGSize(width: width, height: max(metrics.availableHeight, totalHeight(allocation)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let heights = allocate(width: bounds.width, subviews: subviews)
        let extraSpace = max(0, bounds.height - totalHeight(heights))
        var y = bounds.minY
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.midX, y: y), anchor: .top,
                          proposal: .init(width: bounds.width, height: heights[index]))
            y += heights[index] + spacing
            if index == 2 { y += extraSpace }
        }
    }

    private func totalHeight(_ heights: [CGFloat]) -> CGFloat {
        heights.reduce(0, +) + CGFloat(heights.count - 1) * spacing + bottomInset
    }

    private func allocate(width: CGFloat, subviews: Subviews) -> [CGFloat] {
        // Header, monster stage, question card, ally HP/progress, then choices.
        let natural = ProposedViewSize(width: width, height: nil)
        let header = subviews[0].sizeThatFits(natural).height
        let question = subviews[2].sizeThatFits(natural).height
        let status = subviews[3].sizeThatFits(natural).height
        let answers = subviews[4].sizeThatFits(natural).height
        // Keep the countdown and bookmark outside the scrollable text budget.
        let bar = showsQuestionBar ? Self.questionBarHeight : 0
        let readingHeight = metrics.availableHeight - totalHeight([header, 0, bar, status, answers])
        let allocation = PracticeReadingAllocation(
            availableHeight: readingHeight, naturalQuestionHeight: max(0, question - bar),
            preferredQuestionHeight: metrics.isPad ? 180 : 150, groundedStageHeight: groundedStageHeight,
            keepsGroundedStage: keepsGroundedStage, minimumStageHeight: minimumStageHeight
        )
        return [header, allocation.stageHeight, bar + allocation.questionHeight, status, answers]
    }
}

struct PracticeReadingAllocation {
    let stageHeight: CGFloat
    let questionHeight: CGFloat

    init(availableHeight: CGFloat, naturalQuestionHeight: CGFloat,
         preferredQuestionHeight: CGFloat, groundedStageHeight: CGFloat?, keepsGroundedStage: Bool = false,
         minimumStageHeight: CGFloat = 0) {
        let minimumQuestion = min(naturalQuestionHeight, QuizQuestionHeightLayout.minimumHeight)
        // Keep a readable preview even when the whole battle needs to scroll on a very short screen.
        let height = max(minimumQuestion + minimumStageHeight, availableHeight)
        if keepsGroundedStage, let groundedStageHeight {
            stageHeight = groundedStageHeight
            let preview = min(naturalQuestionHeight, preferredQuestionHeight)
            questionHeight = min(naturalQuestionHeight, max(preview, height - stageHeight))
            return
        }
        let preview = min(naturalQuestionHeight, preferredQuestionHeight,
                          max(minimumQuestion, height - max(64, minimumStageHeight)))
        stageHeight = max(minimumStageHeight, min(groundedStageHeight ?? height, height - preview))
        questionHeight = min(naturalQuestionHeight, height - stageHeight)
    }
}

/// Zoom from the bottom so the painted floor follows the space left after the answers.
/// Background framing never participates in measuring the question or choices.
struct PracticeBattleBackgroundFraming {
    let artwork: CGRect

    init(size: CGSize, sourceGroundPosition: CGFloat?, targetGroundY: CGFloat?) {
        var scale: CGFloat = 1
        if size.height > 0, let sourceGroundPosition, let targetGroundY,
           sourceGroundPosition > 0, sourceGroundPosition < 1, targetGroundY.isFinite {
            let target = min(size.height, max(0, targetGroundY))
            scale = max(1, (size.height - target) / (size.height * (1 - sourceGroundPosition)))
        }
        artwork = CGRect(x: size.width * (1 - scale) / 2, y: size.height * (1 - scale),
                         width: size.width * scale, height: size.height * scale)
    }
}

enum QuizReadingRole {
    case accessory, question, monster
}

struct QuizReadingRoleKey: LayoutValueKey {
    static let defaultValue = QuizReadingRole.accessory
}

/// Measure the actual rendered text before sharing space with the monster.
/// Keeping this in Layout avoids a measurement/state feedback loop between questions.
struct QuizBattleReadingLayout: Layout {
    let metrics: QuizBattleLayoutMetrics
    var scrollViewportHeight: CGFloat? = nil
    private let spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        let availableHeight = scrollViewportHeight ?? proposal.height.flatMap { $0.isFinite ? max(0, $0) : nil }
        let heights = heights(width: width, availableHeight: availableHeight, subviews: subviews)
        let contentHeight = totalHeight(heights)
        let height = scrollViewportHeight.map { max($0, contentHeight) } ?? (availableHeight ?? contentHeight)
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let heights = heights(width: bounds.width, availableHeight: bounds.height, subviews: subviews)
        let extraSpace = max(0, bounds.height - totalHeight(heights)) / 2
        var y = bounds.minY + extraSpace
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.midX, y: y), anchor: .top,
                          proposal: .init(width: bounds.width, height: heights[index]))
            y += heights[index] + spacing
            if subview[QuizReadingRoleKey.self] == .question { y += extraSpace }
        }
    }

    private func totalHeight(_ heights: [CGFloat]) -> CGFloat {
        heights.reduce(0, +) + CGFloat(max(0, heights.count - 1)) * spacing
    }

    private func heights(width: CGFloat, availableHeight: CGFloat?, subviews: Subviews) -> [CGFloat] {
        var heights = subviews.map { $0.sizeThatFits(.init(width: width, height: nil)).height }
        guard let question = subviews.firstIndex(where: { $0[QuizReadingRoleKey.self] == .question }),
              let monster = subviews.firstIndex(where: { $0[QuizReadingRoleKey.self] == .monster }) else {
            return heights
        }
        let naturalHeight = heights[question]
        heights[monster] = metrics.monsterSize
        heights[question] = 0
        let fixedHeight = totalHeight(heights) - metrics.monsterSize
        let readingHeight = availableHeight ?? (fixedHeight + metrics.monsterSize + metrics.questionMaximumHeight)
        // The scroll container can make room for a readable card when the viewport is short.
        let minimumContentHeight = scrollViewportHeight == nil ? 0
            : metrics.monsterSize + min(naturalHeight, QuizQuestionHeightLayout.minimumHeight)
        let allocation = QuizReadingAllocation(
            naturalQuestionHeight: naturalHeight,
            questionMaximumHeight: metrics.questionMaximumHeight,
            monsterSize: metrics.monsterSize,
            availableHeight: max(minimumContentHeight, readingHeight - fixedHeight)
        )
        heights[question] = allocation.questionHeight
        heights[monster] = allocation.monsterSize
        return heights
    }
}

/// Only shrink when a small adjustment can reveal the entire question.
struct QuizReadingAllocation {
    let questionHeight: CGFloat
    let monsterSize: CGFloat

    init(naturalQuestionHeight: CGFloat, questionMaximumHeight: CGFloat,
         monsterSize: CGFloat, availableHeight: CGFloat) {
        let baselineHeight = max(0, min(naturalQuestionHeight, questionMaximumHeight, availableHeight - monsterSize))
        // Reserve readable text above the full-question button on compact screens.
        let readableMinimum = min(naturalQuestionHeight, 112)
        if baselineHeight < readableMinimum {
            self.questionHeight = min(readableMinimum, max(0, availableHeight))
            self.monsterSize = min(monsterSize, max(0, availableHeight - self.questionHeight))
            return
        }
        let overflow = max(0, naturalQuestionHeight - baselineHeight)
        let shrinkBudget = min(40, max(0, monsterSize - 80))
        if overflow > 0, overflow <= shrinkBudget {
            let reduction = max(0, naturalQuestionHeight + monsterSize - availableHeight)
            self.questionHeight = naturalQuestionHeight
            self.monsterSize = monsterSize - reduction
        } else {
            self.questionHeight = baselineHeight
            self.monsterSize = monsterSize
        }
    }
}

/// Let the image and its effects use the size chosen by the reading layout.
struct QuizReadingMonsterView<Content: View>: View {
    let maximumSize: CGFloat
    @ViewBuilder var content: (CGFloat) -> Content

    var body: some View {
        GeometryReader { geometry in
            content(min(maximumSize, geometry.size.height))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .layoutValue(key: QuizReadingRoleKey.self, value: .monster)
    }
}

/// Keeps short questions compact while allowing long questions to use the available space.
struct QuizQuestionHeightLayout: Layout {
    static let minimumHeight: CGFloat = 88
    let maximumHeight: CGFloat
    // Short practice prompts already have a separate timer row. Do not center them
    // in a second 88pt viewport. Long prompts still keep their full reading budget.
    var hasTimerRow = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        let naturalHeight = subviews.first?.sizeThatFits(.init(width: width, height: nil)).height ?? Self.minimumHeight
        let availableHeight = proposal.height ?? maximumHeight
        return CGSize(width: width, height: min(max(hasTimerRow ? 0 : Self.minimumHeight, naturalHeight), maximumHeight, availableHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.last?.place(
            at: CGPoint(x: bounds.midX, y: bounds.midY),
            anchor: .center,
            proposal: .init(width: bounds.width, height: bounds.height)
        )
    }
}

/// Keep the answers in a separate viewport even when the question and battle status need to scroll.
struct QuizBattleReadingScrollView<Content: View>: View {
    let metrics: QuizBattleLayoutMetrics
    let questionIndex: Int
    @ViewBuilder var content: () -> Content

    var body: some View {
        GeometryReader { geometry in
            QuizBattleScrollView(questionIndex: questionIndex) {
                QuizBattleReadingLayout(metrics: metrics, scrollViewportHeight: geometry.size.height) {
                    content()
                }
            }
        }
    }
}

/// Reset only the scroll position between questions, preserving feedback state.
struct QuizBattleScrollView<Content: View>: View {
    let questionIndex: Int
    var scrollTarget: AnyHashable? = nil
    @ViewBuilder var content: Content

    @Namespace private var topID

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 0).id(topID)
                    content
                }
            }
            .onChange(of: questionIndex) { _ in
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    proxy.scrollTo(topID, anchor: .top)
                }
            }
            .onAppear {
                if let scrollTarget { proxy.scrollTo(scrollTarget) }
            }
            .onChange(of: scrollTarget) { target in
                if let target {
                    proxy.scrollTo(target)
                } else {
                    proxy.scrollTo(topID, anchor: .top)
                }
            }
        }
    }
}

typealias QuizAnswerScrollView<Content: View> = QuizBattleScrollView<Content>

/// The learning list and both dungeon encounters use the same question and lookup rules.
struct PracticeBattleQuestion: View {
    let question: QuizQuestion
    let level: QuizLevel
    let selectedIndex: Int?
    let remainingSeconds: Int?
    var showsBookmark = true
    var isBookmarkEnabled = true
    let allowsTermIntroduction: Bool
    let onBookmarkPremiumRequested: () -> Void
    let onDetailPresentationChanged: (Bool) -> Void

    private var allowsTermLookup: Bool {
        switch level {
        case .itBasic, .itStrategy, .itManagement, .itTechnology: return true
        default: return false
        }
    }

    var body: some View {
        PracticeQuestionPanel(
            remainingSeconds: remainingSeconds,
            totalSeconds: question.recommendedTimeLimit,
            isCorrect: selectedIndex.map { $0 == question.correctAnswerIndex }
        ) {
            if showsBookmark {
                QuestionBookmarkButton(question: question, unselectedColor: PracticePalette.secondary,
                                       onPremiumRequested: onBookmarkPremiumRequested)
                    .disabled(!isBookmarkEnabled)
                    .accessibilityIdentifier("quiz.question.bookmark")
            }
        } content: {
            QuestionCardView(
                question: question.question, selectedAnswerIndex: nil, correctAnswerIndex: nil,
                maximumHeight: .infinity, isInPracticePanel: true,
                allowsTermLookup: allowsTermLookup, termLookupQuestion: question,
                allowsTermIntroduction: allowsTermIntroduction,
                onDetailPresentationChanged: onDetailPresentationChanged
            )
        }
    }
}

struct PracticeHitFeedback: View {
    let impact: QuizAttackImpact?
    let combo: Int
    let isEnabled: Bool
    let timeoutMessage: String?

    var body: some View {
        PracticeHitCelebration(impactID: impact?.id, combo: combo,
                               isEnabled: isEnabled && impact?.isFinisher != true)
        if let timeoutMessage {
            Text("時間切れ  " + timeoutMessage)
                .font(.subheadline.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(PracticePalette.night, in: Capsule())
                .allowsHitTesting(false)
        }
    }
}

struct PracticeBattleHeader<Status: View>: View {
    var menuLabel = "メニュー"
    var isMenuDisabled = false
    let onMenu: () -> Void
    @ViewBuilder var status: () -> Status

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onMenu) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 16))
                    .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.32)) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(menuLabel)
            .disabled(isMenuDisabled)

            status()
        }
        .padding(.horizontal, 12)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct PracticeBattleGroundAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

struct PracticeBattleStage<Artwork: View>: View {
    let isGrounded: Bool
    var reportsGroundPosition = false
    @ViewBuilder var artwork: (CGFloat) -> Artwork

    var body: some View {
        GeometryReader { slot in
            let bottomInset = isGrounded ? QuizBattleLayoutMetrics.groundedStageBottomInset : 4
            let height = max(0, slot.size.height - bottomInset)
            let size = min(slot.size.width * 0.8, height)
            artwork(size)
                .frame(width: slot.size.width, height: height, alignment: .bottom)
        }
        .anchorPreference(key: PracticeBattleGroundAnchor.self, value: .bounds) {
            reportsGroundPosition ? $0 : nil
        }
    }
}

struct PracticeQuestionTimer: View {
    let remainingSeconds: Int
    let totalSeconds: Int

    var body: some View {
        let seconds = max(0, remainingSeconds)
        let fraction = min(1, CGFloat(seconds) / CGFloat(max(1, totalSeconds)))
        GeometryReader { bar in
            ZStack(alignment: .leading) {
                Rectangle().fill(.blue.opacity(0.15))
                Rectangle().fill(seconds <= 5 ? Color.red : Color.blue)
                    .frame(width: bar.size.width * fraction)
            }
        }
        .frame(height: 5)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("残り時間")
        .accessibilityValue("残り\(seconds)秒")
    }
}

struct PracticeEnemyHealthPanel: View {
    let hp: Int
    let maximum: Int
    var title = "モンスター"
    var accessibilityLabel = "モンスターのHP"
    var level: Int? = nil

    var body: some View {
        let hpText = "\(max(0, hp)) / \(maximum)"
        let fraction = min(1, CGFloat(max(0, hp)) / CGFloat(max(1, maximum)))
        let shape = RoundedRectangle(cornerRadius: 16)
        VStack(spacing: 5) {
            HStack(spacing: 8) {
                Text(title).lineLimit(1)
                if let level { Text("Lv.\(level)").monospacedDigit().fixedSize() }
                Spacer(minLength: 0)
                Text(hpText).monospacedDigit().fixedSize()
            }
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(.white)
            GeometryReader { bar in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.19))
                    Capsule().fill(
                        LinearGradient(colors: [.orange, .red], startPoint: .leading, endPoint: .trailing)
                    )
                    .frame(width: bar.size.width * fraction)
                }
            }
            .frame(height: 7)
        }
        .padding(.horizontal, 12)
        .frame(height: 46)
        .background(.black.opacity(0.58), in: shape)
        .overlay { shape.strokeBorder(.white.opacity(0.2)) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(level.map { "レベル\($0)、\(hpText)" } ?? hpText)
    }
}

struct PracticeGroundedMonsterStage<Artwork: View>: View {
    let imageName: String
    let size: CGFloat
    let showsShadow: Bool
    var measuresFooting = false
    var isAirborne = false
    @ViewBuilder var artwork: () -> Artwork

    var body: some View {
        let footing = PracticeMonsterFooting.forArtwork(imageName)
            ?? (measuresFooting ? PracticeMonsterFooting.measured(for: imageName) : nil)
        let baseline = size - QuizBattleLayoutMetrics.spriteBottomInset
        let lift = isAirborne ? min(26, size * 0.1) : 0
        ZStack {
            if showsShadow, let footing, size > 2 {
                let width = size * footing.shadowWidth
                Circle()
                    .fill(
                        RadialGradient(colors: [.black.opacity(0.58), .black.opacity(0.29), .clear],
                                       center: .center, startRadius: 0, endRadius: width / 2)
                    )
                    .frame(width: width, height: width)
                    .scaleEffect(x: 1, y: 0.18)
                    .opacity(isAirborne ? 0.55 : 1)
                    .position(x: size * footing.center, y: baseline - 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            artwork()
                .offset(y: footing.map { baseline - size * $0.bottom - lift } ?? 0)
        }
        .frame(width: size, height: size)
    }
}

// The square sprites have different transparent margins around their feet.
private struct PracticeMonsterFooting {
    let center: CGFloat
    let bottom: CGFloat
    let shadowWidth: CGFloat

    private final class Measurement {
        let footing: PracticeMonsterFooting?
        init(_ footing: PracticeMonsterFooting?) { self.footing = footing }
    }

    private static let measurements: NSCache<NSString, Measurement> = {
        let cache = NSCache<NSString, Measurement>()
        cache.countLimit = 64
        return cache
    }()

    static func measured(for name: String) -> Self? {
        let key = name as NSString
        if let cached = measurements.object(forKey: key) { return cached.footing }
        let footing = UIImage(named: name)?.cgImage.flatMap(measure)
        measurements.setObject(Measurement(footing), forKey: key)
        return footing
    }

    // Sample the same aspect-fit square as the sprite, ignoring nearly transparent pixels.
    private static func measure(_ image: CGImage) -> Self? {
        let side = 64
        let scale = CGFloat(side) / CGFloat(max(image.width, image.height))
        let width = CGFloat(image.width) * scale
        let height = CGFloat(image.height) * scale
        guard let bitmap = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                     bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = bitmap.data else { return nil }
        bitmap.draw(image, in: CGRect(x: (CGFloat(side) - width) / 2, y: (CGFloat(side) - height) / 2,
                                      width: width, height: height))
        let pixels = data.assumingMemoryBound(to: UInt8.self)
        var bottom: Int?
        var left = side
        var right = -1
        for row in (0..<side).reversed() {
            if let bottom, bottom - row > side / 5 { break }
            for column in 0..<side where pixels[(row * side + column) * 4 + 3] >= 96 {
                if bottom == nil { bottom = row }
                left = min(left, column)
                right = max(right, column)
            }
        }
        guard let bottom else { return nil }
        return .init(center: CGFloat(left + right + 1) / CGFloat(side * 2),
                     bottom: CGFloat(bottom + 1) / CGFloat(side),
                     shadowWidth: max(0.28, CGFloat(right - left + 1) / CGFloat(side)))
    }

    static func forArtwork(_ name: String) -> Self? {
        switch name {
        case "itBasicMonster1": return .init(center: 0.544, bottom: 0.888, shadowWidth: 0.74)
        case "itBasicMonster2": return .init(center: 0.508, bottom: 0.910, shadowWidth: 0.64)
        case "itStrategyMonster1": return .init(center: 0.502, bottom: 0.960, shadowWidth: 0.64)
        case "itStrategyMonster2": return .init(center: 0.510, bottom: 0.934, shadowWidth: 0.76)
        case "itTechnologyMonster1": return .init(center: 0.508, bottom: 0.986, shadowWidth: 0.88)
        case "itTechnologyMonster2": return .init(center: 0.558, bottom: 0.918, shadowWidth: 0.70)
        case "itManagementMonster1": return .init(center: 0.508, bottom: 0.991, shadowWidth: 0.84)
        case "itManagementMonster2": return .init(center: 0.502, bottom: 0.982, shadowWidth: 0.72)
        default: return nil
        }
    }
}

struct PracticeAllyHealthPanel<Portrait: View>: View {
    let hp: Int
    let maximum: Int
    var shield = 0
    @ViewBuilder var portrait: () -> Portrait

    var body: some View {
        let size: CGFloat = 44
        let hpText = "\(max(0, hp))/\(maximum)"
        let fraction = min(1, CGFloat(max(0, hp)) / CGFloat(max(1, maximum)))
        ZStack(alignment: .trailing) {
            PracticeAllyHPTrack(progress: fraction, portraitSize: size)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            Text(hpText)
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, 7)
                .background(.black.opacity(0.66), in: Capsule())
                .frame(maxWidth: .infinity)
                .frame(height: 22)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 2)
                .accessibilityLabel("あなたのHP")
                .accessibilityValue(hpText)

            portrait()
                .frame(width: size, height: size)
                .overlay {
                    PracticeAllyHPTrack.portraitOutline(lineWidth: 1)
                        .foregroundStyle(.white.opacity(0.28))
                        .allowsHitTesting(false)
                }
        }
        .frame(height: size)
        .overlay(alignment: .topLeading) {
            if shield > 0 {
                OtomoSkillStatus(shield: shield)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.black.opacity(0.75), in: Capsule())
                    .padding(.leading, 20)
                    .allowsHitTesting(false)
            }
        }
    }
}

struct PracticeAllyHPTrack: View {
    private static let joinStart = Angle.degrees(195)
    private static let joinSweep = Angle.degrees(277)

    let progress: CGFloat
    let portraitSize: CGFloat

    static func portraitOutline(lineWidth: CGFloat) -> some View {
        Circle()
            .inset(by: lineWidth / 2)
            .trim(from: 0, to: joinSweep.degrees / 360)
            .stroke(style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .rotationEffect(joinStart)
    }

    var body: some View {
        Canvas { context, size in
            let radius = portraitSize / 2
            let center = CGPoint(x: size.width - radius, y: size.height / 2)
            let barY = size.height - 13
            let fadeStart = max(0, center.x - radius - 8)
            let fadeEnd = max(fadeStart + 1, center.x - 4)
            let shape = silhouette(center: center, radius: radius, barY: barY)
            let color = Color("hpUserColor")
            let start = CGPoint(x: 0, y: barY)
            let end = CGPoint(x: size.width, y: barY)
            let startStop = min(1, fadeStart / max(1, size.width))
            let endStop = min(1, fadeEnd / max(1, size.width))
            func fade(_ tint: Color) -> Gradient {
                Gradient(stops: [
                    .init(color: tint, location: 0),
                    .init(color: tint, location: startStop),
                    .init(color: color.opacity(0), location: endStop),
                    .init(color: color.opacity(0), location: 1)
                ])
            }

            context.fill(shape, with: .color(.black.opacity(0.46)))
            context.fill(shape, with: .linearGradient(
                fade(color.opacity(0.3)), startPoint: start, endPoint: end
            ))

            var filled = context
            filled.clip(to: Path(CGRect(x: 0, y: 0, width: fadeEnd * progress, height: size.height)))
            filled.fill(shape, with: .linearGradient(
                fade(color), startPoint: start, endPoint: end
            ))
        }
    }

    private func silhouette(center: CGPoint, radius: CGFloat, barY: CGFloat) -> Path {
        let cap: CGFloat = 11
        let top = barY - cap
        let bottom = barY + cap
        let upperAngle = Self.joinStart
        let lowerAngle = Angle.degrees(upperAngle.degrees + Self.joinSweep.degrees)
        let upper = CGPoint(x: center.x + radius * cos(upperAngle.radians),
                            y: center.y + radius * sin(upperAngle.radians))
        let lower = CGPoint(x: center.x + radius * cos(lowerAngle.radians),
                            y: center.y + radius * sin(lowerAngle.radians))
        let shoulder = max(cap, upper.x - 21)
        let handle: CGFloat = 10

        // The two curves join the portrait along the tangent of its circle.
        var path = Path()
        path.move(to: CGPoint(x: cap, y: top))
        path.addLine(to: CGPoint(x: shoulder, y: top))
        path.addCurve(to: upper,
                      control1: CGPoint(x: shoulder + handle, y: top),
                      control2: CGPoint(x: upper.x + handle * sin(upperAngle.radians),
                                        y: upper.y - handle * cos(upperAngle.radians)))
        path.addRelativeArc(center: center, radius: radius, startAngle: upperAngle, delta: Self.joinSweep)
        path.addCurve(to: CGPoint(x: shoulder, y: bottom),
                      control1: CGPoint(x: lower.x - handle * sin(lowerAngle.radians),
                                        y: lower.y + handle * cos(lowerAngle.radians)),
                      control2: CGPoint(x: shoulder + handle, y: bottom))
        path.addLine(to: CGPoint(x: cap, y: bottom))
        path.addRelativeArc(center: CGPoint(x: cap, y: barY), radius: cap,
                            startAngle: .degrees(90), delta: .degrees(180))
        path.closeSubpath()
        return path
    }
}

private struct DungeonBattleTutorialAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        if let next = nextValue() { value = next }
    }
}

extension View {
    func dungeonBattleTutorialTarget(_ step: Int, activeStep: Int) -> some View {
        anchorPreference(key: DungeonBattleTutorialAnchor.self, value: .bounds) {
            step == activeStep ? $0 : nil
        }
    }

    func dungeonBattleTutorial(step: Int, onStepChange: @escaping (Int) -> Void) -> some View {
        overlayPreferenceValue(DungeonBattleTutorialAnchor.self) { anchor in
            if let prompt = DungeonBattleTutorialPrompt(step: step) {
                GeometryReader { geometry in
                    let origin = geometry.frame(in: .global).origin
                    let rect = anchor.map { geometry[$0].offsetBy(dx: origin.x, dy: origin.y) } ?? .zero
                    TutorialSpotlight(
                        spotlight: rect,
                        cornerRadius: prompt.cornerRadius,
                        step: step,
                        icon: prompt.icon,
                        title: prompt.title,
                        message: prompt.message,
                        accent: prompt.accent,
                        placement: prompt.placement,
                        onSkip: {
                            generateHapticFeedback()
                            onStepChange(0)
                        }
                    )
                    .onTapGesture { onStepChange(step == 7 ? 0 : step + 1) }
                }
                .ignoresSafeArea()
            }
        }
    }
}

// Resolve the active target in the overlay without writing scroll or animation frames into battle state.
private struct DungeonBattleTutorialPrompt {
    let cornerRadius: CGFloat
    let icon: String
    let title: String
    let message: String
    let accent: [Color]
    var placement: TutorialSpotlight.Placement = .auto

    init?(step: Int) {
        switch step {
        case 4:
            cornerRadius = 16
            icon = "doc.text.fill"
            title = "問題が出題されます"
            message = "ここに問題文が表示されます"
            accent = [Color(hex: "667eea"), Color(hex: "764ba2")]
        case 5:
            cornerRadius = 20
            icon = "hand.tap.fill"
            title = "選択肢をタップ"
            message = "正解と思うものを選んでください"
            accent = [Color(hex: "11998e"), Color(hex: "38ef7d")]
            placement = .above
        case 6:
            cornerRadius = 16
            icon = "heart.fill"
            title = "バトルのルール"
            message = "正解で敵にダメージ、不正解で自分がダメージ\nHPが0になるとゲームオーバーです"
            accent = [Color(hex: "fa709a"), Color(hex: "fee140")]
        case 7:
            cornerRadius = 3
            icon = "timer"
            title = "制限時間に注意"
            message = "問題カード上のバーが残り時間です\n時間切れになると自分がダメージを受けます"
            accent = [Color(hex: "f093fb"), Color(hex: "f5576c")]
        default:
            return nil
        }
    }
}

/// Show why answers are unavailable and allow recovery without spending stamina.
struct QuizBattleLoadingView: View {
    let hasFailed: Bool
    let onRetry: () -> Void
    let onExit: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 16) {
                if hasFailed {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.largeTitle)
                        .foregroundStyle(.orange)
                    Text("バトル情報を読み込めませんでした")
                        .font(.headline)
                    Text("通信状況を確認して、もう一度お試しください。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Button("再読み込み", action: onRetry)
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("dungeon.loading.retry")
                } else {
                    ProgressView()
                    Text("バトルの準備中…")
                        .font(.headline)
                }
                Button("ダンジョンに戻る", action: onExit)
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("dungeon.loading.exit")
            }
            .multilineTextAlignment(.center)
            .padding(24)
            .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 20))
            .padding(.horizontal, 24)
        }
    }
}
