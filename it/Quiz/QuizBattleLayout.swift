import SwiftUI

/// Answer space depends on the viewport, never on the current question's length.
/// The answer area stays put while QuizBattleReadingLayout shares the space above it.
struct QuizBattleLayoutMetrics {
    let availableHeight: CGFloat
    let isPad: Bool
    var reservedFooterHeight: CGFloat = 0

    var answerHeight: CGFloat {
        let fourAnswerHeight: CGFloat = isPad ? 352 : 276
        return min(fourAnswerHeight, availableHeight * 0.46)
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

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        let naturalHeight = subviews.first?.sizeThatFits(.init(width: width, height: nil)).height ?? Self.minimumHeight
        let availableHeight = proposal.height ?? maximumHeight
        return CGSize(width: width, height: min(max(Self.minimumHeight, naturalHeight), maximumHeight, availableHeight))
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
        }
    }
}

typealias QuizAnswerScrollView<Content: View> = QuizBattleScrollView<Content>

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
    var placement: TutorialSpotlight.Placement = .below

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
            cornerRadius = 30
            icon = "timer"
            title = "制限時間に注意"
            message = "時間切れになると自分がダメージを受けます"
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
