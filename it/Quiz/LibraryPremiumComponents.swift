import SwiftUI

/// 解説画面と解き直し画面で同じ保存制限・購入導線を使う。
struct QuestionBookmarkButton: View {
    let question: QuizQuestion
    @ObservedObject var store: QuestionBookmarkStore = .shared
    var unselectedColor: Color = RecoveryStyle.secondaryText
    @ObservedObject private var appState = AppState.shared
    @State private var showsPremium = false

    var body: some View {
        let isBookmarked = store.isBookmarked(question)
        Button {
            generateHapticFeedback()
            if !store.toggle(question, subscribed: appState.isSubscribed) {
                showsPremium = true
            }
        } label: {
            Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(isBookmarked ? .orange : unselectedColor)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .disabled(!appState.hasResolvedSubscriptionState && !isBookmarked
                  && store.bookmarks.count >= LearningLibraryAccessPolicy.freeBookmarkLimit)
        .accessibilityLabel(isBookmarked ? "ブックマークを外す" : "ブックマークする")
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
}
