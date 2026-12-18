import SwiftUI

/// 演習・解説・解き直しで同じ保存制限と購入導線を使う。
struct QuestionBookmarkButton: View {
    static let tapSize: CGFloat = 44

    let question: QuizQuestion
    @ObservedObject var store: QuestionBookmarkStore = .shared
    var unselectedColor: Color = RecoveryStyle.secondaryText
    var appearance: Appearance = .plain
    var onPremiumRequested: (() -> Void)? = nil
    @ObservedObject private var appState = AppState.shared
    @State private var showsPremium = false

    enum Appearance {
        case plain, circle, cardTab
    }

    var body: some View {
        let isBookmarked = store.isBookmarked(question)
        Button {
            generateHapticFeedback()
            if !store.toggle(question, subscribed: appState.isSubscribed) {
                if let onPremiumRequested { onPremiumRequested() }
                else { showsPremium = true }
            }
        } label: {
            bookmarkLabel(isBookmarked: isBookmarked)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!appState.hasResolvedSubscriptionState && !isBookmarked
                  && store.bookmarks.count >= LearningLibraryAccessPolicy.freeBookmarkLimit)
        .accessibilityLabel(isBookmarked ? "ブックマークを外す" : "ブックマークする")
        .accessibilityValue(isBookmarked ? "保存済み" : "未保存")
        .accessibilityHint("無料では問題を10問まで保存できます")
        .task {
            store.reloadIfUserChanged()
            if !appState.hasResolvedSubscriptionState { await appState.refreshSubscriptionState() }
        }
        .sheet(isPresented: $showsPremium) {
            PreView(audioManager: .shared, source: .questionBookmarks)
                .environmentObject(appState)
        }
    }

    @ViewBuilder
    private func bookmarkLabel(isBookmarked: Bool) -> some View {
        let color = isBookmarked ? Color.orange : unselectedColor
        let icon = Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
            .foregroundStyle(color)
        switch appearance {
        case .plain:
            icon.font(.system(size: 22, weight: .semibold))
                .frame(width: Self.tapSize, height: Self.tapSize)
        case .circle:
            icon.font(.system(size: 26, weight: .semibold))
                .frame(width: Self.tapSize, height: Self.tapSize)
                .background(isBookmarked ? RecoveryStyle.goldBackground : .white, in: Circle())
                .overlay { Circle().strokeBorder(color.opacity(0.45), lineWidth: 1.5) }
                .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
        case .cardTab:
            icon.font(.system(size: 20, weight: .semibold))
                .frame(width: 40, height: 30)
                .background(.white, in: RoundedCorner(radius: 9, corners: [.topLeft, .topRight]))
                .frame(width: Self.tapSize, height: Self.tapSize, alignment: .bottom)
        }
    }
}
