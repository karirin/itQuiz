import SwiftUI

/// 問題文を「設問・補足・擬似コード」に分け、読み落としやすい語を強調して表示する。
struct QuestionCardView: View {
    let question: String
    let selectedAnswerIndex: Int?
    let correctAnswerIndex: Int?
    var maximumHeight: CGFloat = 270
    @State private var appearAnimation = false
    @State private var contentHeight: CGFloat = 0
    @State private var viewportHeight: CGFloat = 0
    @State private var scrollOffset: CGFloat = 0
    @State private var showsFullQuestion = false

    private var content: QuestionTextContent { QuestionTextContent(question) }

    private var isOverflowing: Bool { contentHeight - viewportHeight > 4 }

    /// 全文が収まらず、まだ末尾まで読んでいないときだけ続きのヒントを出す。
    private var hasMoreBelow: Bool {
        contentHeight - viewportHeight - scrollOffset > 4
    }

    var body: some View {
        questionContent
            .background {
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.1), radius: 15, x: 0, y: 8)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(QuestionCardStyle.accent.opacity(0.18), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottom) {
                if hasMoreBelow {
                    scrollHint
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: hasMoreBelow)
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
            .scaleEffect(appearAnimation ? 1.0 : 0.95)
            .opacity(appearAnimation ? 1.0 : 0)
            .onAppear {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                    appearAnimation = true
                }
            }
            .sheet(isPresented: $showsFullQuestion) { fullQuestionSheet }
    }

    private var questionContent: some View {
        QuizQuestionHeightLayout(maximumHeight: maximumHeight) {
            // Measure the full text; ScrollView reports only its viewport height.
            questionBody.hidden()
            ScrollView(.vertical) {
                questionBody
                    .background(GeometryReader { geometry in
                        let metrics = QuestionCardScrollMetrics(
                            height: geometry.size.height,
                            offset: -geometry.frame(in: .named(QuestionCardStyle.scrollSpace)).minY
                        )
                        Color.clear
                            .onAppear { updateScrollMetrics(metrics) }
                            .onChange(of: metrics) { updateScrollMetrics($0) }
                    })
                    // Center short questions within the card's minimum height.
                    // Longer questions keep their natural height and scroll from the top.
                    .frame(minHeight: viewportHeight, alignment: .center)
                    // A tap opens the full text only when the card cannot show all of it.
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard isOverflowing else { return }
                        showsFullQuestion = true
                    }
            }
            .coordinateSpace(name: QuestionCardStyle.scrollSpace)
            .background(GeometryReader { geometry in
                Color.clear
                    .onAppear { viewportHeight = geometry.size.height }
                    .onChange(of: geometry.size.height) { viewportHeight = $0 }
            })
            // Keep the first line visible when the battle layout gives the card
            // less height than the full question needs.
            .id(question)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("問題")
        .accessibilityValue(question)
    }

    private func updateScrollMetrics(_ metrics: QuestionCardScrollMetrics) {
        contentHeight = metrics.height
        scrollOffset = metrics.offset
    }

    private var questionBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(content.blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .prose(let text):
                    Text(QuestionTextHighlighter.attributed(text))
                        .font(.system(size: isSmallDevice() ? 16 : 17, weight: .medium))
                        .foregroundColor(Color("fontGray"))
                        .lineSpacing(6)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                case .code(let lines):
                    codeBlock(lines)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func codeBlock(_ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line.isEmpty ? " " : line)
                    .font(.system(size: isSmallDevice() ? 13 : 14, weight: .medium, design: .monospaced))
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

    private var fullQuestionSheet: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("閉じる") { showsFullQuestion = false }
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(QuestionCardStyle.accent)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            ScrollView(.vertical) {
                questionBody
            }
        }
        .background(Color.white.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var scrollHint: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [Color.white.opacity(0), Color.white],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 16)
            HStack(spacing: 4) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                Text("スクロール / タップで全文")
            }
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(QuestionCardStyle.accent)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 5)
            .background(Color.white)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private enum QuestionCardStyle {
    static let accent = Color(red: 0.13, green: 0.52, blue: 0.86)
    static let keyword = Color(red: 0.07, green: 0.40, blue: 0.72)
    static let negative = Color(red: 0.86, green: 0.22, blue: 0.24)
    static let codeBackground = Color(red: 0.95, green: 0.97, blue: 0.99)
    static let scrollSpace = "questionCard.scroll"
}

private struct QuestionCardScrollMetrics: Equatable {
    var height: CGFloat = 0
    var offset: CGFloat = 0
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

    static func attributed(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        let range = NSRange(text.startIndex..., in: text)
        for match in keywordPattern?.matches(in: text, range: range) ?? [] {
            guard let stringRange = Range(match.range, in: text),
                  let attributedRange = Range(stringRange, in: result) else { continue }
            result[attributedRange].foregroundColor = QuestionCardStyle.keyword
            result[attributedRange].font = .system(size: isSmallDevice() ? 16 : 17, weight: .bold)
        }
        for match in negativeRanges(in: text) {
            guard let stringRange = Range(match, in: text),
                  let attributedRange = Range(stringRange, in: result) else { continue }
            result[attributedRange].foregroundColor = QuestionCardStyle.negative
            result[attributedRange].font = .system(size: isSmallDevice() ? 16 : 17, weight: .heavy)
            result[attributedRange].underlineStyle = .single
        }
        return result
    }
}

#if DEBUG
struct QuestionCardPreview: View {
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
            quizzes: Array((isRecording ? recordingQuestions : questions)
                .dropFirst(UserDefaults.standard.integer(forKey: "QuestionCardPreviewIndex"))),
            quizLevel: .incorrectAnswer,
            isInfiniteMode: isRecording,
            authManager: AuthManager.shared,
            audioManager: AudioManager.shared,
            isPresenting: $isPresenting,
            interstitial: interstitial
        )
    }
}
#endif
