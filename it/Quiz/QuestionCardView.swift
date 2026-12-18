import SwiftUI
import UIKit

/// 問題文を「設問・補足・擬似コード」に分け、読み落としやすい語を強調して表示する。
struct QuestionCardView: View {
    let question: String
    let selectedAnswerIndex: Int?
    let correctAnswerIndex: Int?
    var maximumHeight: CGFloat = 270
    var isInPracticePanel = false
    var allowsTermLookup = false
    var termLookupQuestion: QuizQuestion? = nil
    var allowsTermIntroduction = false
    var onDetailPresentationChanged: (Bool) -> Void = { _ in }
    @Environment(\.isReturningAppLaunch) private var isReturningAppLaunch
    @AppStorage(QuestionTermIntroduction.presentedKey) private var hasPresentedTermIntroduction = false
    @AppStorage("hasSeenTutorial") private var hasSeenTutorial = false
    @AppStorage("onboarding.needsNameRegistration") private var hasPendingNameRegistration = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appearAnimation = false
    @State private var contentHeight: CGFloat = 0
    @State private var viewportHeight: CGFloat = 0
    @State private var detail: QuestionDetail?
    @State private var showsTermIntroduction = false

    private var excludedTermIDs: Set<String> {
        guard allowsTermLookup else { return [] }
        guard let termLookupQuestion, termLookupQuestion.question == question else {
            return Set(Glossary.all.map(\.id))
        }
        return QuestionTermLookup.excludedTermIDs(for: termLookupQuestion)
    }

    private var isOverflowing: Bool { viewportHeight > 0 && contentHeight > viewportHeight + 1 }

    private var shouldPresentTermIntroduction: Bool {
        allowsTermLookup && allowsTermIntroduction && detail == nil && !showsTermIntroduction
            && QuestionTermIntroduction.shouldPresent(
                isReturningLaunch: isReturningAppLaunch, hasSeenTutorial: hasSeenTutorial,
                hasPendingNameRegistration: hasPendingNameRegistration,
                hasPresented: hasPresentedTermIntroduction)
    }

    var body: some View {
        questionContent
            .background {
                if !isInPracticePanel {
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color.white)
                        .shadow(color: Color.black.opacity(0.1), radius: 15, x: 0, y: 8)
                        .overlay {
                            RoundedRectangle(cornerRadius: 20)
                                .strokeBorder(QuestionCardStyle.accent.opacity(0.18), lineWidth: 1)
                        }
                }
            }
            .overlay {
                // Result marks do not change the card's height or intercept scrolling.
                if let selected = selectedAnswerIndex {
                    Group {
                        if selected == correctAnswerIndex {
                            Circle()
                                .stroke(Color.red, lineWidth: 8)
                                .frame(width: 80, height: 80)
                        } else {
                            Image(systemName: "xmark")
                                .font(.system(size: 60, weight: .bold))
                                .foregroundColor(.blue)
                        }
                    }
                    .opacity(0.8)
                    .transition(.scale.combined(with: .opacity))
                    .allowsHitTesting(false)
                }
            }
            .scaleEffect(appearAnimation || reduceMotion || isInPracticePanel ? 1.0 : 0.95)
            .opacity(appearAnimation || reduceMotion || isInPracticePanel ? 1.0 : 0)
            .onAppear {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                    appearAnimation = true
                }
                presentTermIntroductionIfNeeded()
            }
            .sheet(item: $detail) { item in
                switch item {
                case .fullQuestion(let text):
                    FullQuestionSheet(question: text, scalesText: isInPracticePanel, allowsTermLookup: allowsTermLookup, excludedTermIDs: excludedTermIDs)
                case .meaning(let term):
                    QuestionTermLookupDestination(term: term)
                }
            }
            .alert("単語の意味を調べられます", isPresented: $showsTermIntroduction) {
                Button("わかった", role: .cancel) {}
            } message: {
                Text("問題文の青い下線のある単語をタップすると、意味を確認できます。\n説明画面のしおりボタンで用語をブックマークできます。説明を読んでいる間はタイマーが止まります。")
            }
            .onChange(of: shouldPresentTermIntroduction) { if $0 { presentTermIntroductionIfNeeded() } }
            .onChange(of: detail != nil || showsTermIntroduction) { onDetailPresentationChanged($0) }
            .onChange(of: question) { _ in detail = nil }
            .onDisappear { onDetailPresentationChanged(false) }
    }

    private var questionContent: some View {
        let content = QuestionTextContent(question)
        return QuizQuestionHeightLayout(maximumHeight: maximumHeight, hasTimerRow: isInPracticePanel) {
            // Measure the full text; ScrollView reports only its viewport height.
            QuestionCardText(content: content, scalesText: isInPracticePanel, excludedTermIDs: excludedTermIDs,
                             onLookup: allowsTermLookup ? { _ in } : nil)
                .hidden()
            VStack(spacing: 0) {
                ScrollView(.vertical) {
                    QuestionCardText(content: content, scalesText: isInPracticePanel,
                                     excludedTermIDs: excludedTermIDs,
                                     onLookup: allowsTermLookup ? { detail = .meaning($0) } : nil)
                        .background(GeometryReader { geometry in
                            Color.clear
                                .onAppear { contentHeight = geometry.size.height }
                                .onChange(of: geometry.size.height) { contentHeight = $0 }
                        })
                        .frame(minHeight: isOverflowing ? 0 : viewportHeight, alignment: .leading)
                        .contentShape(Rectangle())
                        .simultaneousGesture(TapGesture().onEnded {
                            if isOverflowing && !allowsTermLookup { openFullQuestion() }
                        })
                }
                .id(question)
                .accessibilityElement(children: allowsTermLookup ? .contain : .ignore)
                .accessibilityLabel("問題")
                .accessibilityValue(question)
                .overlay(alignment: .bottom) {
                    if isInPracticePanel && isOverflowing {
                        LinearGradient(colors: [.white.opacity(0), .white], startPoint: .top, endPoint: .bottom)
                            .frame(height: 10)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                if isOverflowing {
                    Button(action: openFullQuestion) {
                        Label("全文を表示", systemImage: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(isInPracticePanel ? PracticePalette.accent : QuestionCardStyle.accent)
                            .frame(maxWidth: .infinity, minHeight: isInPracticePanel ? 44 : 32)
                            .background(QuestionCardStyle.codeBackground)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("quiz.question.showFullText")
                }
            }
            .background(GeometryReader { geometry in
                Color.clear
                    .onAppear { viewportHeight = geometry.size.height }
                    .onChange(of: geometry.size.height) { viewportHeight = $0 }
            })
        }
        .clipShape(RoundedRectangle(cornerRadius: isInPracticePanel ? 0 : 20))
    }

    private func openFullQuestion() {
        detail = .fullQuestion(question)
    }

    private func presentTermIntroductionIfNeeded() {
        guard shouldPresentTermIntroduction else { return }
        // 閉じる前にアプリを終了しても、次回は同じ案内を繰り返さない。
        hasPresentedTermIntroduction = true
        showsTermIntroduction = true
    }

    private enum QuestionDetail: Identifiable {
        case fullQuestion(String)
        case meaning(GlossaryTerm)

        var id: String {
            switch self {
            case .fullQuestion(let text): return "full-\(text)"
            case .meaning(let term): return "term-\(term.id)"
            }
        }
    }
}

private struct QuestionCardText: View {
    let content: QuestionTextContent
    var scalesText: Bool
    @ScaledMetric(relativeTo: .body) private var scaledSize: CGFloat = 17
    private var emphasizesShortPrompt: Bool {
        guard scalesText, content.blocks.count == 1, case .prose(let text) = content.blocks[0] else { return false }
        return text.count <= 28 && scaledSize <= 20
    }
    private var textSize: CGFloat {
        let base: CGFloat = isSmallDevice() ? 16 : 17
        return scalesText ? (base + (emphasizesShortPrompt ? 2 : 0)) * scaledSize / 17 : base
    }
    var excludedTermIDs: Set<String> = []
    var onLookup: ((GlossaryTerm) -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(content.blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .prose(let text):
                    if let onLookup {
                        QuestionTermText(text: text, textSize: textSize, excludedTermIDs: excludedTermIDs,
                                         isEmphasized: emphasizesShortPrompt, onLookup: onLookup)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(QuestionTextHighlighter.attributed(text, size: textSize))
                            .font(.system(size: textSize, weight: emphasizesShortPrompt ? .semibold : .medium))
                            .foregroundColor(emphasizesShortPrompt ? PracticePalette.ink : Color("fontGray"))
                            .lineSpacing(6)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                case .code(let lines):
                    codeBlock(lines)
                }
            }
            if onLookup != nil, content.blocks.contains(where: { block in
                if case .prose(let text) = block { return QuestionTermLookup.matches(in: text).contains { !excludedTermIDs.contains($0.term.id) } }
                return false
            }) {
                Label("青い下線の単語をタップで確認", systemImage: "hand.point.up.left")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 18)
        // The 36pt row contributes 15.5pt below its 5pt bar. Match it below the text.
        .padding(.top, scalesText ? 0 : 15)
        .padding(.bottom, 15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func codeBlock(_ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line.isEmpty ? " " : line)
                    .font(.system(size: textSize - 3, weight: .medium, design: .monospaced))
                    .foregroundColor(Color("fontGray"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(QuestionCardStyle.codeBackground, in: RoundedRectangle(cornerRadius: 10))
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(QuestionCardStyle.accent)
                .frame(width: 3)
                .padding(.vertical, 8)
        }
    }
}

private struct FullQuestionSheet: View {
    let question: String
    let scalesText: Bool
    var allowsTermLookup = false
    var excludedTermIDs: Set<String> = []
    @State private var selectedTerm: GlossaryTerm?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("問題文")
                    .font(.headline)
                    .foregroundStyle(Color("fontGray"))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: { dismiss() }) {
                    Text("閉じる").frame(minHeight: 44)
                }
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(QuestionCardStyle.accent)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            ScrollView(.vertical) {
                QuestionCardText(content: QuestionTextContent(question), scalesText: scalesText,
                                 excludedTermIDs: excludedTermIDs,
                                 onLookup: allowsTermLookup ? { selectedTerm = $0 } : nil)
                    .padding(.top, scalesText ? 10 : 0)
            }
        }
        .background(Color.white.ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .sheet(item: $selectedTerm) { QuestionTermLookupDestination(term: $0) }
    }
}

private enum QuestionCardStyle {
    static let accent = Color(red: 0.13, green: 0.52, blue: 0.86)
    static let keyword = Color(red: 0.07, green: 0.40, blue: 0.72)
    static let negative = Color(red: 0.86, green: 0.22, blue: 0.24)
    static let codeBackground = Color(red: 0.95, green: 0.97, blue: 0.99)
}

/// 改行区切りの問題文を、文章と擬似コードのブロックに分ける。
struct QuestionTextContent {
    enum Block {
        case prose(String)
        case code([String])
    }

    let blocks: [Block]

    init(_ question: String) {
        let lines = question.components(separatedBy: "\n")
        var blocks: [Block] = []
        var codeLines: [String] = []
        // 1行目は常に設問文。2行目以降で擬似コードらしい行は等幅でまとめて表示する。
        for (index, line) in lines.enumerated() {
            if index > 0 && Self.looksLikeCode(line) {
                codeLines.append(line)
                continue
            }
            if !codeLines.isEmpty {
                blocks.append(.code(codeLines))
                codeLines = []
            }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty { blocks.append(.prose(trimmed)) }
        }
        if !codeLines.isEmpty { blocks.append(.code(codeLines)) }
        self.blocks = blocks.isEmpty ? [.prose(question)] : blocks
    }

    private static let codeMarkers = ["←", "for (", "if (", "while (", "return", "endif", "endfor",
                                      "endwhile", "else", "整数型", "実数型", "文字列型", "論理型", "○", "/*", "//"]

    private static func looksLikeCode(_ line: String) -> Bool {
        if line.hasPrefix("  ") || line.hasPrefix("\t") { return true }
        return codeMarkers.contains { line.contains($0) }
    }
}

/// 「」で囲まれた用語と、否定形で問う語句（〜でないもの 等）を強調する。
enum QuestionTextHighlighter {
    private static let negativePattern = try? NSRegularExpression(
        pattern: "(ではない|でない|しない|されない|含まれない|当てはまらない|該当しない|誤っている|誤った|誤り|不適切な|不適切|適切でない|正しくない)(?=(もの(?!とす)|のは|はどれ|記述|説明|組合せ|選択肢|例))"
    )
    private static let keywordPattern = try? NSRegularExpression(pattern: "「[^「」]{1,30}」")

    static func negativeRanges(in text: String) -> [NSRange] {
        let range = NSRange(text.startIndex..., in: text)
        return negativePattern?.matches(in: text, range: range).map(\.range) ?? []
    }

    static func attributed(_ text: String, size: CGFloat) -> AttributedString {
        var result = AttributedString(text)
        let range = NSRange(text.startIndex..., in: text)
        for match in keywordPattern?.matches(in: text, range: range) ?? [] {
            guard let stringRange = Range(match.range, in: text),
                  let attributedRange = Range(stringRange, in: result) else { continue }
            result[attributedRange].foregroundColor = QuestionCardStyle.keyword
            result[attributedRange].font = .system(size: size, weight: .bold)
        }
        for match in negativeRanges(in: text) {
            guard let stringRange = Range(match, in: text),
                  let attributedRange = Range(stringRange, in: result) else { continue }
            result[attributedRange].foregroundColor = QuestionCardStyle.negative
            result[attributedRange].font = .system(size: size, weight: .heavy)
            result[attributedRange].underlineStyle = .single
        }
        return result
    }

    static func lookupAttributed(_ text: String, size: CGFloat, isEmphasized: Bool = false) -> NSMutableAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 6
        paragraph.alignment = .left
        let result = NSMutableAttributedString(string: text, attributes: [
            .font: UIFont.systemFont(ofSize: size, weight: isEmphasized ? .semibold : .medium),
            .foregroundColor: isEmphasized ? UIColor(PracticePalette.ink) : (UIColor(named: "fontGray") ?? .darkGray),
            .paragraphStyle: paragraph
        ])
        let range = NSRange(text.startIndex..., in: text)
        for match in keywordPattern?.matches(in: text, range: range) ?? [] {
            result.addAttributes([
                .foregroundColor: UIColor(QuestionCardStyle.keyword),
                .font: UIFont.systemFont(ofSize: size, weight: .bold)
            ], range: match.range)
        }
        for range in negativeRanges(in: text) {
            result.addAttributes([
                .foregroundColor: UIColor(QuestionCardStyle.negative),
                .font: UIFont.systemFont(ofSize: size, weight: .heavy),
                .underlineStyle: NSUnderlineStyle.single.rawValue
            ], range: range)
        }
        return result
    }
}

#if DEBUG
struct QuestionCardPreview: View {
    var previewsTermLookup = false
    private var previewsIntroduction: Bool {
        previewsTermLookup && ProcessInfo.processInfo.arguments.contains("-QuestionTermIntroductionPreview")
    }

    private static let introductionDefaults: UserDefaults = {
        let defaults = UserDefaults(suiteName: "QuestionTermIntroductionPreview")!
        defaults.set(true, forKey: "hasSeenTutorial")
        if ProcessInfo.processInfo.arguments.contains("-QuestionTermIntroductionReset") {
            defaults.removeObject(forKey: QuestionTermIntroduction.presentedKey)
        }
        return defaults
    }()
    @State private var isPresenting = true
    @StateObject private var interstitial = Interstitial()

    private var isRecording: Bool {
        ProcessInfo.processInfo.arguments.contains("-AppPreviewRecording")
    }

    /// Use real questions from several fields for recording the normal answer flow.
    private var recordingQuestions: [QuizQuestion] {
        let bank = ITPassportQuestionBank.basic + ITPassportQuestionBank.technology
            + ITPassportQuestionBank.management + ITPassportQuestionBank.strategy
        let ids = [
            "it.6b5ccea5d41dba0631d7e97a", // Security
            "it.3c86ade0256943e485137c29", // Network
            "it.7fd949ebe96dfbc4ffa86015", // Management
            "it.10925b276cab6f6881250987", // Hardware
            "it.b28a7ec8cb06826f3a7b5498", // Strategy
            "it.064270926fb8a09da19fcb65"  // Intellectual property
        ]
        return ids.compactMap { id in bank.first { $0.id == id } }
    }

    private let questions = [
        QuizQuestion(
            id: "question-card-preview-1",
            question: "情報セキュリティの三要素ではないものはどれか？",
            choices: ["機密性", "完全性", "可用性", "拡張性"],
            correctAnswerIndex: 3,
            explanation: "情報セキュリティの三要素は機密性・完全性・可用性です。"
        ),
        QuizQuestion(
            id: "question-card-preview-2",
            question: "次の処理でwork()が呼ばれる回数のオーダーはどれか。nは正の整数とする。\ni ← 1\nwhile (i ≦ n)\n  for (jを1からnまで1ずつ増やす)\n    work()\n  endfor\n  i ← i×2\nendwhile",
            choices: ["O(log n)", "O(n)", "O(n log n)", "O(n²)"],
            correctAnswerIndex: 2,
            explanation: "外側のループはlog n回、内側はn回なのでO(n log n)です。"
        ),
        QuizQuestion(
            id: "question-card-preview-3",
            question: "知的財産権における「著作権」とは、どのようなものを保護する権利か？",
            choices: ["発明", "思想又は感情の創作的な表現", "商品のマーク", "物品のデザイン"],
            correctAnswerIndex: 1,
            explanation: "著作権は、思想又は感情を創作的に表現した著作物を保護します。"
        ),
        QuizQuestion(
            id: "question-card-preview-4",
            question: "「IoT（Internet of Things）」の説明として正しいものはどれか？",
            choices: ["様々な物がインターネットに接続される概念", "インターネット上の仮想通貨取引", "AIによる自動翻訳システム", "クラウド上でのデータ保管サービス"],
            correctAnswerIndex: 0,
            explanation: "IoTは、様々な物をインターネットに接続してデータを活用する概念です。"
        ),
        // A few extra lines should borrow space from the monster before scrolling.
        QuizQuestion(
            id: "question-card-preview-5",
            question: "利用者IDとパスワードで認証するシステムに、多要素認証を導入したい。異なる種類の認証要素を組み合わせているものはどれか？",
            choices: ["パスワードと指紋", "パスワードと秘密の質問", "パスワードと暗証番号", "異なる二つのパスワード"],
            correctAnswerIndex: 0,
            explanation: "知識情報のパスワードと、生体情報の指紋を組み合わせます。"
        )
    ]

    var body: some View {
        // `-QuestionCardPreviewIndex 1` starts from a later sample without signing in.
        QuizView(
            quizzes: Array((previewsTermLookup ? ITPassportQuestionBank.basic : isRecording ? recordingQuestions : questions)
                .dropFirst(UserDefaults.standard.integer(forKey: "QuestionCardPreviewIndex"))),
            quizLevel: previewsTermLookup ? .itBasic : .incorrectAnswer,
            isInfiniteMode: isRecording || (previewsTermLookup && !ProcessInfo.processInfo.arguments.contains("-QuestionTermLookupTimed")),
            authManager: AuthManager.shared,
            audioManager: AudioManager.shared,
            isPresenting: $isPresenting,
            interstitial: interstitial
        )
        .defaultAppStorage(previewsIntroduction ? Self.introductionDefaults : .standard)
        .environment(\.isReturningAppLaunch, previewsIntroduction
                     && !ProcessInfo.processInfo.arguments.contains("-QuestionTermIntroductionFirstLaunch"))
        .onAppear {
            if previewsTermLookup {
                AppState.shared.setDebugSubscriptionOverride(ProcessInfo.processInfo.arguments.contains("-QuestionTermLookupPremium"))
            }
        }
    }
}
#endif
