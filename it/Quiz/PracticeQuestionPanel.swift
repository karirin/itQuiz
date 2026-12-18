import SwiftUI

enum PracticePalette {
    static let ink = Color(hex: "18354E")
    static let secondary = Color(hex: "46637E")
    static let accent = Color(hex: "2367AC")
    static let night = Color(hex: "231C49")
    static let iris = Color(hex: "473681")
    static let gold = Color(hex: "FFDA72")
    static let mint = Color(hex: "DBFFF0")
    static let correct = Color(hex: "036B50")
    static let incorrect = Color(hex: "AC2342")
    static let rose = Color(hex: "FFE7ED")
    static let sky = Color(hex: "4F94D5")
    static let cloud = Color(hex: "F1F7FD")
}

/// Answer identity comes from the index, even when two choices have the same text.
enum PracticeChoiceState: Equatable {
    case pending, correct, incorrect, other

    init(index: Int, selected: Int?, correct: Int) {
        guard let selected else { self = .pending; return }
        if index == correct { self = .correct }
        else if index == selected { self = .incorrect }
        else { self = .other }
    }
}

struct PracticeQuestionPanel<Bookmark: View, Content: View>: View {
    let remainingSeconds: Int?
    let totalSeconds: Int
    let isCorrect: Bool?
    @ViewBuilder let bookmark: () -> Bookmark
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if let isCorrect {
                    Label(isCorrect ? "正解" : "不正解", systemImage: isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(isCorrect ? PracticePalette.correct : PracticePalette.incorrect)
                        .fixedSize()
                        .accessibilityIdentifier("practice.question.status")
                }
                if let remainingSeconds {
                    PracticeCountdown(seconds: remainingSeconds, total: totalSeconds)
                        .background(GeometryReader { geometry in
                            Color.clear.preference(key: ViewPositionKey3.self,
                                                   value: [geometry.frame(in: .global).insetBy(dx: 0, dy: -6)])
                        })
                } else {
                    Spacer(minLength: 0)
                }
                // Retain the 44pt tap target even though the visual row is shorter.
                bookmark().frame(height: PracticeBattleLayout.questionBarHeight)
            }
            .padding(.leading, 16)
            .padding(.trailing, 5)
            .frame(height: PracticeBattleLayout.questionBarHeight)

            content()
        }
        .clipShape(shape)
        .background {
            shape.fill(.white.opacity(reduceTransparency ? 1 : 0.98))
                .shadow(color: PracticePalette.ink.opacity(0.15), radius: 9, y: 4)
        }
    }
}

private struct PracticeCountdown: View {
    let seconds: Int
    let total: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let remaining = max(0, seconds)
        let fraction = min(1, CGFloat(remaining) / CGFloat(max(1, total)))
        let urgent = remaining <= 5
        let tint = urgent ? PracticePalette.incorrect : PracticePalette.accent
        HStack(spacing: 12) {
            GeometryReader { bar in
                Capsule().fill(PracticePalette.ink.opacity(0.11))
                    .overlay(alignment: .leading) {
                        Capsule().fill(urgent ? tint : PracticePalette.sky)
                            .frame(width: bar.size.width * fraction)
                            .animation(reduceMotion ? nil : .linear(duration: 0.25), value: remaining)
                    }
            }
            .frame(height: 5)
            HStack(spacing: 4) {
                Image(systemName: urgent ? "exclamationmark.circle.fill" : "timer")
                Text("\(remaining)秒").monospacedDigit()
            }
            .font(.system(size: 15, weight: .heavy, design: .rounded))
            .foregroundStyle(tint)
            .frame(minWidth: 53, alignment: .trailing)
            .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("残り時間")
        .accessibilityValue("\(remaining)秒")
        .accessibilityIdentifier("practice.question.timer")
    }
}

struct PracticeAnswers: View {
    let question: QuizQuestion
    let selectedIndex: Int?
    private var correctIndex: Int { question.correctAnswerIndex }
    let compact: Bool
    var isMotionEnabled = true
    let onAnswer: (Int) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dealt = false

    // Keep reading order and card positions stable through the reveal. Longer text
    // can still wrap without a line limit, including unexpectedly wide glyphs.
    static func usesGrid(_ choices: [String], typeSize: DynamicTypeSize) -> Bool {
        choices.count == 4 && typeSize <= .xLarge &&
            choices.allSatisfy { $0.count <= 14 && !$0.contains(where: \.isNewline) }
    }

    var body: some View {
        let indices = question.practiceChoiceIndices
        let grid = indices.count == 4 && Self.usesGrid(question.choices, typeSize: typeSize)
        VStack(spacing: compact ? 8 : 11) {
            if grid {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 11) {
                        choice(row * 2, grid: true)
                        choice(row * 2 + 1, grid: true)
                    }
                }
            } else {
                ForEach(indices, id: \.self) { index in
                    choice(index, grid: false)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .onAppear { dealt = true }
        .onChange(of: selectedIndex) { selected in
            guard let selected else { return }
            UINotificationFeedbackGenerator().notificationOccurred(selected == correctIndex ? .success : .error)
        }
    }

    private func choice(_ index: Int, grid: Bool) -> some View {
        let state = PracticeChoiceState(index: index, selected: selectedIndex, correct: correctIndex)
        let motion = isMotionEnabled && !reduceMotion
        return Button { onAnswer(index) } label: {
            PracticeAnswerLabel(text: question.choices[index], state: state, compact: compact, grid: grid)
        }
        .buttonStyle(PracticePressStyle())
        .modifier(PracticeCardMotion(kind: state == .incorrect ? .miss : .hit,
                                     phase: state == .incorrect || state == .correct ? 1 : 0))
        .animation(motion && selectedIndex != nil ? .linear(duration: 0.38) : nil, value: selectedIndex)
        .modifier(PracticeCardMotion(kind: .deal, phase: dealt ? 1 : 0))
        .animation(motion ? .linear(duration: 0.29).delay(Double(index) * 0.04) : nil, value: dealt)
        .accessibilityLabel(Text(question.choices[index]))
        .accessibilityValue(state == .correct ? "正解" : state == .incorrect ? "不正解" : "")
        .accessibilityAddTraits(selectedIndex == index ? .isSelected : [])
        .accessibilityIdentifier("practice.choice.\(index)")
    }
}

/// All transforms start and end at identity. The buttons never change layout or
/// wait for an entrance animation before accepting a tap.
struct PracticeCardMotion: GeometryEffect {
    enum Kind { case deal, hit, miss }
    let kind: Kind
    var phase: CGFloat
    var animatableData: CGFloat {
        get { phase }
        set { phase = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        guard phase > 0, phase < 1 else { return ProjectionTransform(CGAffineTransform.identity) }
        let pulse = sin(.pi * phase) * (1 - phase)
        var transform = CGAffineTransform.identity
        switch kind {
        case .deal:
            transform = transform.translatedBy(x: 0, y: -9 * pulse)
        case .hit:
            let scale = 1 + 0.085 * pulse
            transform = transform.translatedBy(x: size.width / 2, y: size.height / 2)
                .scaledBy(x: scale, y: scale)
                .translatedBy(x: -size.width / 2, y: -size.height / 2)
        case .miss:
            transform = transform.translatedBy(x: sin(phase * .pi * 5) * 5 * (1 - phase), y: 0)
        }
        return ProjectionTransform(transform)
    }
}

private struct PracticeAnswerLabel: View {
    let text: String
    let state: PracticeChoiceState
    let compact: Bool
    let grid: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ScaledMetric(relativeTo: .body) private var textSize: CGFloat = 16

    private var tint: Color {
        switch state {
        case .correct: return PracticePalette.correct
        case .incorrect: return PracticePalette.incorrect
        case .pending: return PracticePalette.ink
        case .other: return PracticePalette.secondary
        }
    }

    private var fill: Color {
        switch state {
        case .correct: return PracticePalette.mint
        case .incorrect: return PracticePalette.rose
        case .pending, .other: return .white.opacity(reduceTransparency ? 1 : 0.94)
        }
    }

    var body: some View {
        let highlighted = state == .correct || state == .incorrect
        let shape = RoundedRectangle(cornerRadius: grid ? 20 : 16, style: .continuous)
        Text(text)
            .font(.system(size: textSize * (isIPad() ? 1.25 : 1), weight: .semibold, design: .rounded))
            .foregroundStyle(tint)
            .multilineTextAlignment(grid ? .center : .leading)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: grid ? .center : .leading)
            // Reserve space for the result mark before the user answers.
            .padding(.leading, grid ? 10 : 16)
            .padding(.trailing, grid ? 10 : 36)
            .padding(.vertical, grid ? 22 : (compact ? 7 : 10))
            .frame(maxWidth: .infinity, minHeight: grid ? (compact ? 90 : (isIPad() ? 136 : 107))
                                                       : (compact ? 50 : (isIPad() ? 72 : 56)))
            .background {
                shape.fill(fill)
                    .shadow(color: PracticePalette.ink.opacity(0.16), radius: 5, y: 3)
            }
            .overlay {
                if highlighted {
                    shape.strokeBorder(tint, lineWidth: 2)
                        .overlay(alignment: grid ? .topTrailing : .trailing) {
                            Image(systemName: state == .correct ? "checkmark" : "xmark")
                                .font(.system(size: 13, weight: .heavy))
                                .foregroundStyle(tint)
                                .padding(.trailing, 12)
                                .padding(.top, grid ? 6 : 0)
                                .accessibilityHidden(true)
                        }
                }
            }
            .contentShape(shape)
    }
}

struct PracticePressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? -0.05 : 0)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.966 : 1)
            .offset(y: configuration.isPressed && !reduceMotion ? 3 : 0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.09), value: configuration.isPressed)
    }
}
