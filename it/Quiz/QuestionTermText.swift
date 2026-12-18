import SwiftUI
import UIKit

private struct ReturningAppLaunchKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var isReturningAppLaunch: Bool {
        get { self[ReturningAppLaunchKey.self] }
        set { self[ReturningAppLaunchKey.self] = newValue }
    }
}

/// TextKitと同じレイアウトで単語の位置を調べ、タップで意味を開く。
struct QuestionTermText: UIViewRepresentable {
    let text: String
    let textSize: CGFloat
    var excludedTermIDs: Set<String> = []
    var isEmphasized = false
    let onLookup: (GlossaryTerm) -> Void

    func makeUIView(context: Context) -> QuestionTermTextView {
        QuestionTermTextView()
    }

    func updateUIView(_ view: QuestionTermTextView, context: Context) {
        view.onLookup = onLookup
        view.configure(text: text, textSize: textSize, excludedTermIDs: excludedTermIDs, isEmphasized: isEmphasized)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: QuestionTermTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let size = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: ceil(size.height))
    }
}

final class QuestionTermTextView: UITextView, UIGestureRecognizerDelegate {
    var onLookup: ((GlossaryTerm) -> Void)?
    private(set) var termMatches: [QuestionTermLookup.Match] = []
    private var configuredText: String?
    private var configuredSize: CGFloat?
    private var configuredEmphasis = false
    private var configuredExclusions: Set<String> = []

    init() {
        super.init(frame: .zero, textContainer: nil)
        isEditable = false
        isSelectable = false
        isScrollEnabled = false
        backgroundColor = .clear
        textContainerInset = .zero
        textContainer.lineFragmentPadding = 0
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        accessibilityIdentifier = "quiz.question.termText"
        let tap = UITapGestureRecognizer(target: self, action: #selector(lookup(_:)))
        tap.delegate = self
        tap.cancelsTouchesInView = false
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(text: String, textSize: CGFloat, excludedTermIDs: Set<String> = [], isEmphasized: Bool = false) {
        guard configuredText != text || configuredSize != textSize || configuredExclusions != excludedTermIDs
                || configuredEmphasis != isEmphasized else { return }
        configuredText = text
        configuredSize = textSize
        configuredEmphasis = isEmphasized
        configuredExclusions = excludedTermIDs
        termMatches = QuestionTermLookup.matches(in: text).filter { !excludedTermIDs.contains($0.term.id) }
        let attributed = QuestionTextHighlighter.lookupAttributed(text, size: textSize, isEmphasized: isEmphasized)
        for match in termMatches {
            attributed.addAttributes([
                .foregroundColor: UIColor(red: 0.07, green: 0.40, blue: 0.72, alpha: 1),
                .underlineStyle: NSUnderlineStyle.single.rawValue
            ], range: match.range)
        }
        attributedText = attributed
        accessibilityLabel = text
        accessibilityHint = termMatches.isEmpty ? nil : "青い下線の単語をタップすると意味を確認できます。用語ごとのアクションも使えます。"
        var seen = Set<String>()
        accessibilityCustomActions = termMatches.compactMap { match in
            guard seen.insert(match.term.id).inserted else { return nil }
            return UIAccessibilityCustomAction(name: "\(match.term.term)の意味を確認") { [weak self] _ in
                self?.onLookup?(match.term)
                return self != nil
            }
        }
    }

    /// 行末の空白や、別の単語を押したときに近くの用語を誤って開かない。
    func term(at point: CGPoint) -> GlossaryTerm? {
        let location = CGPoint(x: point.x - textContainerInset.left + contentOffset.x,
                               y: point.y - textContainerInset.top + contentOffset.y)
        layoutManager.ensureLayout(for: textContainer)
        let glyph = layoutManager.glyphIndex(for: location, in: textContainer)
        guard glyph < layoutManager.numberOfGlyphs else { return nil }
        let bounds = layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: textContainer)
        guard bounds.insetBy(dx: -3, dy: -5).contains(location) else { return nil }
        let index = layoutManager.characterIndexForGlyph(at: glyph)
        return termMatches.first { NSLocationInRange(index, $0.range) }?.term
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        term(at: touch.location(in: self)) != nil
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        // SwiftUI側のタップ処理と競合させず、スクロール中は意味を開かない。
        !(otherGestureRecognizer is UIPanGestureRecognizer)
    }

    @objc private func lookup(_ gesture: UITapGestureRecognizer) {
        guard gesture.state == .ended, let term = term(at: gesture.location(in: self)) else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        onLookup?(term)
    }
}

/// 公開済みの用語は説明、未解放の用語は既存のプレミアムページへ直接案内する。
struct QuestionTermLookupDestination: View {
    let term: GlossaryTerm
    @ObservedObject private var appState = AppState.shared
    @State private var hasOpenedPremium = false

    private var destination: LearningLibraryAccessPolicy.TermLookupDestination {
        LearningLibraryAccessPolicy.termLookupDestination(
            term.id, subscribed: appState.isSubscribed,
            subscriptionResolved: appState.hasResolvedSubscriptionState)
    }

    var body: some View {
        Group {
            if hasOpenedPremium || destination == .premium {
                PreView(audioManager: .shared, source: .glossary, glossaryTermName: term.term)
                    .environmentObject(appState)
                    // 購入が完了しても、この画面の成功表示と閉じる処理を最後まで使う。
                    .onAppear { hasOpenedPremium = true }
            } else if destination == .meaning {
                QuestionTermMeaningSheet(term: term)
            } else {
                ProgressView("購入状況を確認中")
                    .task { await appState.refreshSubscriptionState() }
            }
        }
    }
}

/// 問題を離れずに説明を読む。公開範囲は既存の用語集とそろえる。
struct QuestionTermMeaningSheet: View {
    let term: GlossaryTerm
    @ObservedObject var bookmarks: GlossaryBookmarkStore = .shared
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var appState = AppState.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("単語の意味", systemImage: "book")
                    .font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                GlossaryBookmarkButton(term: term, bookmarks: bookmarks)
                    .accessibilityIdentifier("quiz.question.meaning.bookmark")
                Button("閉じる") { dismiss() }
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityIdentifier("quiz.question.meaning.close")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(term.term).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text(term.reading).font(.subheadline.weight(.regular)).foregroundStyle(.secondary)
                    if LearningLibraryAccessPolicy.canReadTerm(term.id, subscribed: appState.isSubscribed) {
                        Text(term.summary).font(.body.weight(.regular)).lineSpacing(6)
                        if !term.detail.isEmpty {
                            Text(term.detail).font(.subheadline.weight(.regular)).lineSpacing(5).foregroundStyle(.secondary)
                        }
                    } else if !appState.hasResolvedSubscriptionState {
                        ProgressView("購入状況を確認中")
                            .task { await appState.refreshSubscriptionState() }
                    } else {
                        Label("プレミアム限定の用語", systemImage: "lock.fill").font(.headline)
                        Text("この用語の説明は、プレミアムで利用できます。")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
            }
            Button("問題に戻る") { dismiss() }
                .font(.body.bold()).frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(.white)
                .background(Color(red: 0.13, green: 0.52, blue: 0.86), in: RoundedRectangle(cornerRadius: 14))
                .accessibilityIdentifier("quiz.question.meaning.resume")
                .padding(.top, 12)
        }
        .padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 20)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("quiz.question.meaning")
    }
}
