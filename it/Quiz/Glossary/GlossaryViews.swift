import SwiftUI

/// 用語集のトップ。分野ごとの一覧と検索。
struct GlossaryHomeView: View {
    @ObservedObject var bookmarks: GlossaryBookmarkStore = .shared
    @ObservedObject private var appState = AppState.shared
    @State private var query = ""

    var body: some View {
        List {
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                browseSections
            } else {
                searchResults
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(RecoveryStyle.background)
        .questScreen(.glossary)
        .navigationTitle("用語集")
        .navigationBarTitleDisplayMode(.inline)
        .interactiveSwipeBackEnabled()
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "用語を検索")
        .autocorrectionDisabled()
    }

    @ViewBuilder
    private var browseSections: some View {
        if !appState.isSubscribed {
            Section {
                NavigationLink {
                    GlossaryTermListView(title: "無料で読める用語", terms: Glossary.all.filter {
                        LearningLibraryAccessPolicy.freeGlossaryTermIDs.contains($0.id)
                    })
                } label: {
                    countRow("無料で読める用語", icon: "book", count: LearningLibraryAccessPolicy.freeGlossaryTermIDs.count)
                }
            } footer: {
                Text("各カテゴリの代表的な用語を合計\(LearningLibraryAccessPolicy.freeGlossaryTermIDs.count)語無料公開しています。その他の用語の基本説明・詳しい解説・関連問題はプレミアム限定です。用語のブックマークは10語まで無料です。")
            }
        }
        Section {
            NavigationLink {
                GlossaryTermListView(title: "全ての用語", terms: Glossary.all)
            } label: {
                countRow("全ての用語", icon: "books.vertical", count: Glossary.all.count)
            }
            NavigationLink {
                GlossaryBookmarkListView()
            } label: {
                countRow("ブックマークした用語", icon: "bookmark", count: bookmarks.terms.count)
            }
        }
        ForEach(GlossaryField.allCases, id: \.self) { field in
            Section(field.rawValue) {
                ForEach(GlossaryCategory.allCases.filter { $0.field == field }) { category in
                    NavigationLink {
                        GlossaryTermListView(title: category.rawValue, terms: Glossary.terms(in: category))
                    } label: {
                        countRow(category.rawValue, icon: nil, count: Glossary.terms(in: category).count)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var searchResults: some View {
        let results = Glossary.search(query, subscribed: appState.isSubscribed)
        if results.isEmpty {
            Text("「\(query)」に当てはまる用語は見つかりませんでした")
                .font(.subheadline).foregroundStyle(RecoveryStyle.secondaryText)
        } else {
            Section("\(results.count)件") {
                ForEach(results.indices, id: \.self) { index in
                    GlossaryTermRow(terms: results, index: index, showsSummary: true)
                }
            }
        }
    }

    private func countRow(_ title: String, icon: String?, count: Int) -> some View {
        HStack {
            if let icon {
                Image(systemName: icon).foregroundStyle(RecoveryTint.theme.main).frame(width: 24)
                    .accessibilityHidden(true)
            }
            Text(title).foregroundStyle(RecoveryStyle.text)
            Spacer()
            Text("\(count)語").font(.subheadline).foregroundStyle(RecoveryStyle.secondaryText)
        }
    }
}

/// 頭文字ごとに区切った用語の一覧。
struct GlossaryTermListView: View {
    let title: String
    let terms: [GlossaryTerm]

    var body: some View {
        let positions = Dictionary(uniqueKeysWithValues: terms.enumerated().map { ($1.id, $0) })
        List {
            ForEach(Glossary.sections(terms)) { section in
                Section(section.key) {
                    ForEach(section.terms) { term in
                        GlossaryTermRow(terms: terms, index: positions[term.id] ?? 0)
                    }
                }
            }
        }
        .listStyle(.plain)
        .questScreen(.glossary)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .interactiveSwipeBackEnabled()
    }
}

struct GlossaryBookmarkListView: View {
    @ObservedObject var bookmarks: GlossaryBookmarkStore = .shared
    @ObservedObject private var appState = AppState.shared

    var body: some View {
        let terms = bookmarks.terms
        Group {
            if terms.isEmpty {
                VStack(alignment: .leading, spacing: 18) {
                    RecoveryCard {
                        Text("ブックマークした用語はまだありません").font(.headline).foregroundStyle(RecoveryStyle.text)
                        Text("用語の画面で、右上のしおりボタンを押すとここに保存されます。")
                            .font(.subheadline).foregroundStyle(RecoveryStyle.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                }
                .padding(20)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
                .background(RecoveryStyle.background)
            } else {
                List {
                    if !appState.isSubscribed {
                        Text("無料の保存枠：\(terms.count) / \(LearningLibraryAccessPolicy.freeBookmarkLimit)語。プレミアムで無制限に保存できます。")
                            .font(.subheadline).foregroundStyle(RecoveryStyle.secondaryText)
                    }
                    ForEach(terms.indices, id: \.self) { index in
                        GlossaryTermRow(terms: terms, index: index, showsSummary: true)
                    }
                }
                .listStyle(.plain)
            }
        }
        .questScreen(.glossary)
        .navigationTitle("ブックマークした用語")
        .navigationBarTitleDisplayMode(.inline)
        .interactiveSwipeBackEnabled()
    }
}

struct GlossaryTermRow: View {
    let terms: [GlossaryTerm]
    let index: Int
    var showsSummary = false
    @ObservedObject var bookmarks: GlossaryBookmarkStore = .shared
    @ObservedObject private var appState = AppState.shared

    var body: some View {
        let term = terms[index]
        let canRead = LearningLibraryAccessPolicy.canReadTerm(term.id, subscribed: appState.isSubscribed)
        NavigationLink {
            GlossaryTermDetailView(terms: terms, index: index)
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(term.term).font(.body).foregroundStyle(RecoveryStyle.text)
                    if showsSummary && canRead {
                        Text(term.summary).font(.caption).foregroundStyle(RecoveryStyle.secondaryText)
                            .lineLimit(2)
                    }
                    if !canRead {
                        Label("プレミアム限定", systemImage: "lock.fill")
                            .font(.caption).foregroundStyle(RecoveryStyle.secondaryText)
                    } else if !appState.isSubscribed {
                        Text("無料公開").font(.caption).foregroundStyle(RecoveryTint.theme.main)
                    }
                }
                Spacer(minLength: 4)
                GlossaryBookmarkButton(term: term, bookmarks: bookmarks)
                    .buttonStyle(.borderless)
            }
        }
    }
}

struct GlossaryBookmarkButton: View {
    let term: GlossaryTerm
    @ObservedObject var bookmarks: GlossaryBookmarkStore
    @ObservedObject private var appState = AppState.shared
    @State private var showsPremium = false

    var body: some View {
        let isBookmarked = bookmarks.isBookmarked(term)
        Button {
            generateHapticFeedback()
            if !bookmarks.toggle(term, subscribed: appState.isSubscribed) {
                showsPremium = true
            }
        } label: {
            Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                .foregroundStyle(isBookmarked ? .orange : RecoveryStyle.secondaryText)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(isBookmarked ? "\(term.term)のブックマークを外す" : "\(term.term)をブックマークする")
        .accessibilityHint("無料では用語を10語まで保存できます")
        .disabled(!appState.hasResolvedSubscriptionState && !isBookmarked
                  && bookmarks.terms.count >= LearningLibraryAccessPolicy.freeBookmarkLimit)
        .sheet(isPresented: $showsPremium) {
            PreView(audioManager: .shared, source: .glossaryBookmarks)
                .environmentObject(appState)
        }
    }
}

/// 用語の説明。前後の用語へ移動でき、この用語が出てくる問題を解ける。
struct GlossaryTermDetailView: View {
    let terms: [GlossaryTerm]
    @State var index: Int
    @ObservedObject var bookmarks: GlossaryBookmarkStore = .shared
    @ObservedObject private var appState = AppState.shared
    @State private var relatedQuestions: [QuizQuestion] = []
    @State private var practiceQuestions: [QuizQuestion]?
    @State private var showsPremium = false

    private var term: GlossaryTerm { terms[index] }
    private var canReadTerm: Bool {
        LearningLibraryAccessPolicy.canReadTerm(term.id, subscribed: appState.isSubscribed)
    }
    /// 1回に解く問題の数。
    private static let practiceLimit = 10

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                RecoveryCard {
                    Text(term.reading).font(.subheadline).foregroundStyle(RecoveryStyle.secondaryText)
                    Text(term.term).font(.title2.bold()).foregroundStyle(RecoveryStyle.text)
                        .fixedSize(horizontal: false, vertical: true)
                    RecoveryTagRow(tags: [RecoveryTag(text: term.category.field.rawValue, tint: .neutral),
                                          RecoveryTag(text: term.category.rawValue, icon: "book", tint: .theme)])
                }
                if canReadTerm {
                    RecoveryCard {
                        Text(term.summary).font(.body.weight(.semibold)).foregroundStyle(RecoveryStyle.text)
                            .fixedSize(horizontal: false, vertical: true)
                        if !term.detail.isEmpty {
                            Text(term.detail).font(.body).foregroundStyle(RecoveryStyle.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    relatedCard
                } else {
                    lockedCard
                }
            }
            .padding(20)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        // 前後の用語へ移ったら先頭から表示する。
        .id(term.id)
        .background(RecoveryStyle.background)
        .safeAreaInset(edge: .bottom) {
            if terms.count > 1 { pager }
        }
        .questScreen(.term)
        .navigationTitle(term.term)
        .navigationBarTitleDisplayMode(.inline)
        .interactiveSwipeBackEnabled()
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                GlossaryBookmarkButton(term: term, bookmarks: bookmarks)
            }
        }
        .task(id: "\(term.id)-\(canReadTerm)") {
            relatedQuestions = canReadTerm ? Glossary.relatedQuestions(for: term) : []
        }
        .onChange(of: canReadTerm) { allowed in
            if !allowed { practiceQuestions = nil }
        }
        .sheet(isPresented: $showsPremium) {
            PreView(audioManager: .shared, source: .glossary)
                .environmentObject(appState)
        }
        .fullScreenCover(isPresented: Binding(
            get: { practiceQuestions != nil },
            set: { if !$0 { practiceQuestions = nil } }
        )) {
            if let practiceQuestions, canReadTerm {
                BookmarkPracticeView(questions: practiceQuestions, store: .shared,
                                     resultNote: "間違えた問題は、しおりボタンでブックマークしておくと見直せます。") {
                    self.practiceQuestions = nil
                }
            }
        }
    }

    private var lockedCard: some View {
        RecoveryCard {
            Label("プレミアム限定の用語", systemImage: "lock.fill")
                .font(.headline).foregroundStyle(RecoveryStyle.text)
            Text("この用語の基本説明・詳しい解説・関連問題は、プレミアムで利用できます。")
                .font(.subheadline).foregroundStyle(RecoveryStyle.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if appState.hasResolvedSubscriptionState {
                Button {
                    showsPremium = true
                } label: {
                    Label("プレミアムですべての用語を見る", systemImage: "lock.open.fill")
                }
                .buttonStyle(RecoveryPrimaryButtonStyle(tint: .theme))
            } else {
                ProgressView("購入状況を確認中")
                    .task { await appState.refreshSubscriptionState() }
            }
        }
    }

    @ViewBuilder
    private var relatedCard: some View {
        RecoveryCard {
            Text("この用語が出てくる問題").font(.headline).foregroundStyle(RecoveryStyle.text)
            if relatedQuestions.isEmpty {
                Text("この用語が出てくる問題はまだありません。")
                    .font(.subheadline).foregroundStyle(RecoveryStyle.secondaryText)
            } else {
                let count = min(relatedQuestions.count, Self.practiceLimit)
                Text("\(relatedQuestions.count)問あります。")
                    .font(.subheadline).foregroundStyle(RecoveryStyle.secondaryText)
                Button {
                    guard canReadTerm else { return }
                    practiceQuestions = Array(relatedQuestions.shuffled().prefix(Self.practiceLimit))
                } label: {
                    Label("\(count)問を解いてみる", systemImage: "play.fill")
                }
                .buttonStyle(RecoveryPrimaryButtonStyle(tint: .theme))
            }
        }
    }

    private var pager: some View {
        HStack(spacing: 12) {
            pagerButton("前の用語へ", icon: "chevron.left", target: index - 1, iconFirst: true)
            pagerButton("次の用語へ", icon: "chevron.right", target: index + 1, iconFirst: false)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private func pagerButton(_ title: String, icon: String, target: Int, iconFirst: Bool) -> some View {
        Button {
            generateHapticFeedback()
            index = target
        } label: {
            HStack(spacing: 6) {
                if iconFirst { Image(systemName: icon) }
                Text(title)
                if !iconFirst { Image(systemName: icon) }
            }
        }
        .buttonStyle(RecoveryOutlineButtonStyle(tint: .theme))
        .opacity(terms.indices.contains(target) ? 1 : 0)
        .disabled(!terms.indices.contains(target))
        .accessibilityHidden(!terms.indices.contains(target))
    }
}
