import SwiftUI

struct LearningVideoLibraryView: View {
    @AppStorage(LearningVideoExam.selectionKey) private var qualification = LearningVideoExam.itPassport.rawValue
    private var exam: LearningVideoExam { LearningVideoExam(rawValue: qualification) ?? .itPassport }
    private var examSelection: Binding<LearningVideoExam> {
        Binding(get: { exam }, set: { selection in
            if selection != exam { qualification = selection.rawValue }
        })
    }
    @StateObject private var library = LearningVideoLibrary()
    @StateObject private var progress: LearningVideoProgressStore
    @Environment(\.dismiss) private var dismiss
    private let entrySource: String
    @State private var loggedOpen = false
    @State private var search = ""
    @State private var path: [String] = []
    @State private var showsSearch = false
    @State private var showsCategories = false
    @FocusState private var searchFocused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var selectedCategory: String?
    @State private var request: LearningVideoWatchRequest?

    init(accountID: String, entrySource: String = "unknown") {
        self.entrySource = entrySource
        _progress = StateObject(wrappedValue: LearningVideoProgressStore(accountID: accountID))
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                VStack(spacing: 12) {
                    VideoExamTabs(selection: exam) { qualification = $0.rawValue }
                    if showsSearch { searchField }
                }
                .padding(.horizontal, 17)
                .frame(maxWidth: 680)

                TabView(selection: examSelection) {
                    ForEach(LearningVideoExam.allCases, id: \.self) { page in
                        // 未選択のページでは、現在の試験の一覧や操作ボタンを表示しない。
                        ZStack {
                            if page == exam {
                                libraryScroll
                            } else {
                                ProgressView().accessibilityHidden(true)
                            }
                        }
                        .tag(page)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                // Keep the entire bar outside the grid, including when a field is selected.
                if !showsSearch, let catalog = library.catalog, catalog.exam == exam.title,
                   let item = progress.mostRecentUnfinished(in: catalog) {
                    VideoResumeBar(item: item, record: progress.progress(for: item), exam: exam) {
                        play(item, catalog: catalog)
                    }
                    .padding(.horizontal, 17).padding(.top, 9).padding(.bottom, 6)
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                    .background(VideoLibraryStyle.background)
                }
            }
            .background(VideoLibraryStyle.background.ignoresSafeArea())
            .questScreen(.videos)
            .navigationTitle("動画で学ぶ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.body.weight(.medium))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("閉じる")
                    .accessibilityIdentifier("videos.closeLibrary")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showsSearch.toggle()
                        search = ""
                        searchFocused = showsSearch
                    } label: {
                        Image(systemName: showsSearch ? "xmark" : "magnifyingglass")
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(showsSearch ? "検索を終了" : "検索")
                    .accessibilityIdentifier("videos.toggleSearch")
                }
            }
            .sheet(isPresented: $showsCategories) {
                if let catalog = library.catalog {
                    categoryPicker(catalog)
                }
            }
            .onChange(of: exam) { _ in
                path.removeAll()
                search = ""
                showsSearch = false
                showsCategories = false
                selectedCategory = nil
                request = nil
            }
            .navigationDestination(for: String.self) { topicID in
                if let catalog = library.catalog, let topic = catalog.topics.first(where: { $0.id == topicID }) {
                    LearningVideoTopicView(topic: topic, catalog: catalog, progress: progress,
                                           entrySource: entrySource, watch: { request = $0 })
                }
            }
            .task(id: exam) {
                if !loggedOpen {
                    loggedOpen = true
                    LearningVideoAnalytics.log("learning_video_library_open", ["entry_source": entrySource])
                }
                await library.load(exam: exam)
            }
            .onChange(of: library.catalog?.topics.map(\.category)) { categories in
                if let selectedCategory, categories?.contains(selectedCategory) != true {
                    self.selectedCategory = nil
                }
            }
            .fullScreenCover(item: $request) { request in
                LearningVideoWatchView(request: request, progress: progress)
            }
        }.tint(VideoLibraryStyle.accent)
    }

    private var libraryScroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let message = library.message { catalogMessage(message) }
                if let catalog = library.catalog, catalog.exam == exam.title {
                    if !showsSearch, selectedCategory == nil,
                       let picks = LearningVideoRecommendations.make(in: catalog, records: progress.records) {
                        VideoRecommendationSection(picks: picks) { path.append($0) }
                    }
                    topicsSection(catalog)
                    Text("動画の再生には通信が必要です。視聴記録はこの端末に保存されます。")
                        .font(.caption).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity).multilineTextAlignment(.center)
                } else if library.isLoading {
                    ProgressView("動画の一覧を読み込み中")
                        .frame(maxWidth: .infinity).padding(.vertical, 48)
                }
            }
            .padding(.horizontal, 17).padding(.top, 10).padding(.bottom, 18)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .id([exam.rawValue, selectedCategory ?? "", search])
        .accessibilityIdentifier("videos.libraryScroll")
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await library.load(exam: exam) }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("テーマやキーワードで検索", text: $search)
                .privateReplayInput()
                .focused($searchFocused)
                .onAppear { searchFocused = true }
                .font(.subheadline).submitLabel(.search)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
                .accessibilityLabel("動画のテーマを検索")
                .accessibilityIdentifier("videos.search")
            if !search.isEmpty {
                Button { search = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        .frame(width: 32, height: 44)
                }.accessibilityLabel("検索をクリア")
            }
        }
        .padding(.horizontal, 14).frame(minHeight: 48)
        .videoLibraryCard(radius: 14)
    }

    private func catalogMessage(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(message, systemImage: "wifi.exclamationmark")
                .font(.subheadline).foregroundStyle(.secondary)
            Button("一覧を再読み込み") { Task { await library.load(exam: exam) } }
                .font(.subheadline.weight(.semibold))
                .disabled(library.isLoading)
                .accessibilityIdentifier("videos.retryCatalog")
        }.padding(16).videoLibraryCard()
    }

    private func topicsSection(_ catalog: LearningVideoCatalog) -> some View {
        let words = search.split(whereSeparator: \.isWhitespace)
        let topics = catalog.topics.filter { topic in
            guard selectedCategory == nil || topic.category == selectedCategory else { return false }
            if words.isEmpty { return true }
            let text = ([topic.title, topic.category] + topic.shorts.compactMap(\.title)).joined(separator: " ")
            return words.allSatisfy { text.localizedCaseInsensitiveContains(String($0)) }
        }
        let title = words.isEmpty && selectedCategory == nil ? "テーマから選ぶ" : "\(topics.count)テーマ"
        let heading = VideoLibrarySectionTitle(title: title)
            .accessibilityElement(children: .combine)
            .accessibilityValue(words.isEmpty && selectedCategory == nil ? "\(topics.count)テーマ" : "")
            .accessibilityIdentifier("videos.topicsHeading")
        let columns = Array(repeating: GridItem(.flexible(), spacing: 13, alignment: .topLeading),
                            count: typeSize.isAccessibilitySize ? 1 : 2)
        return VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    heading.fixedSize()
                    Spacer(minLength: 8)
                    categoryControl.fixedSize()
                }
                VStack(alignment: .leading, spacing: 0) {
                    heading
                    categoryControl
                }
            }
            if topics.isEmpty {
                VStack(spacing: 12) {
                    Label("一致するテーマがありません", systemImage: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    Button("すべてのテーマを表示") { search = ""; selectedCategory = nil }
                }.font(.subheadline).frame(maxWidth: .infinity).padding(.vertical, 28)
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                    ForEach(topics) { topic in
                        NavigationLink(value: topic.id) {
                            VideoLibraryTopicTile(topic: topic, record: progress.progress(for: topic.items(shorts: false)[0]))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("videos.topic.\(topic.id)")
                    }
                }
            }
        }
    }

    private var categoryControl: some View {
        Button {
            searchFocused = false
            showsCategories = true
        } label: {
            HStack(spacing: 5) {
                Text(selectedCategory ?? "すべての分野")
                Image(systemName: "chevron.down").font(.caption.weight(.semibold))
            }
            .font(.footnote.weight(.semibold))
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .accessibilityHint("分野を選ぶ")
        .accessibilityIdentifier("videos.categories")
    }

    private func categoryPicker(_ catalog: LearningVideoCatalog) -> some View {
        NavigationStack {
            List {
                categoryRow(nil, count: catalog.topics.count)
                ForEach(catalog.categories, id: \.self) { category in
                    categoryRow(category, count: catalog.topics.filter { $0.category == category }.count)
                }
            }
            .navigationTitle("分野を選ぶ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showsCategories = false } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("閉じる")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func categoryRow(_ category: String?, count: Int) -> some View {
        let selected = selectedCategory == category
        return Button {
            selectedCategory = category
            showsCategories = false
        } label: {
            HStack {
                Text(category ?? "すべての分野").foregroundStyle(.primary)
                Spacer()
                Text("\(count)テーマ").font(.caption).foregroundStyle(.secondary)
                if selected { Image(systemName: "checkmark").foregroundStyle(VideoLibraryStyle.accent) }
            }.frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("videos.category." + (category ?? "all"))
    }

    private func play(_ item: LearningVideoItem, catalog: LearningVideoCatalog) {
        request = LearningVideoWatchRequest(items: item.isShort ? catalog.shorts : [item],
                                            startID: item.id, isShort: item.isShort,
                                            entrySource: entrySource, playSource: "resume_card", catalog: catalog)
    }
}

private struct VideoExamTabs: View {
    let selection: LearningVideoExam
    let onSelect: (LearningVideoExam) -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var underline

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(LearningVideoExam.allCases, id: \.rawValue) { option in
                let selected = selection == option
                let mode = LearningQualification(rawValue: option.rawValue) ?? .itPassport
                let tint = mode.foreground(for: colorScheme)
                Button { onSelect(option) } label: {
                    Text(mode.tabTitle)
                        .font(.subheadline.weight(selected ? .bold : .semibold))
                        .foregroundStyle(selected ? tint : Color.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                        .overlay(alignment: .bottom) {
                            if selected {
                                Capsule().fill(tint).frame(height: 3)
                                    .matchedGeometryEffect(id: "selection", in: underline)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("videos.exam." + option.rawValue)
            }
        }
        .background(alignment: .bottom) { Divider() }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: selection)
    }
}

private struct VideoRecommendationSection: View {
    let picks: LearningVideoRecommendations
    let open: (String) -> Void
    @State private var showingAll = false
    @State private var selection: String?
    @ScaledMetric(relativeTo: .subheadline) private var tileWidth: CGFloat = 161
    @Environment(\.colorScheme) private var scheme

    private var accent: Color {
        scheme == .dark ? VideoLibraryStyle.overlayAccent : VideoLibraryStyle.accent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    title.fixedSize()
                    Spacer(minLength: 6)
                    showAll.fixedSize()
                }
                VStack(alignment: .leading, spacing: 0) {
                    title
                    showAll
                }
            }
            Text("\(picks.source.title)に関連する動画")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 11)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 11) {
                    ForEach(picks.topics) { topic in
                        Button { open(topic.id) } label: {
                            VideoLibraryTopicTile(topic: topic, record: LearningVideoProgress())
                                .frame(width: min(tileWidth, 250))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("videos.recommendation.\(topic.id)")
                    }
                }.padding(.horizontal, 17)
            }
            .id(picks.topics.map(\.id))
            .padding(.horizontal, -17)
            .accessibilityIdentifier("videos.recommendations")
        }
        .padding(.horizontal, 17).padding(.bottom, 14)
        .background(LinearGradient(colors: [.clear, accent.opacity(0.07)],
                                   startPoint: .top, endPoint: .bottom))
        .overlay(alignment: .bottom) { Divider() }
        .padding(.horizontal, -17)
        .sheet(isPresented: $showingAll, onDismiss: {
            if let selection {
                self.selection = nil
                open(selection)
            }
        }) {
            NavigationStack {
                List(picks.topics) { topic in
                    Button {
                        selection = topic.id
                        showingAll = false
                    } label: {
                        HStack(spacing: 12) {
                            VideoLessonArtwork(title: topic.title, file: topic.main.file,
                                               duration: topic.main.durationLabel, compact: true, showsPlayOverlay: false)
                                .frame(width: 104, height: 58.5)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(topic.title).font(.subheadline.weight(.semibold))
                                Text(topic.category).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(topic.main.durationLabel)
                    .accessibilityIdentifier("videos.recommendationList.\(topic.id)")
                }
                .navigationTitle("あなたへのおすすめ")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button { showingAll = false } label: { Image(systemName: "xmark") }
                            .accessibilityLabel("閉じる")
                    }
                }
            }.presentationDetents([.medium, .large])
        }
    }

    private var title: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles").foregroundStyle(accent).accessibilityHidden(true)
            Text("あなたへのおすすめ")
        }.font(.headline).accessibilityAddTraits(.isHeader)
    }

    private var showAll: some View {
        Button { showingAll = true } label: {
            HStack(spacing: 3) {
                Text("すべて見る")
                Image(systemName: "chevron.right").font(.caption)
            }
            .font(.footnote.weight(.semibold)).foregroundStyle(accent)
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("おすすめをすべて見る")
        .accessibilityIdentifier("videos.allRecommendations")
    }
}

private struct VideoLibraryTopicTile: View {
    let topic: LearningVideoTopic
    let record: LearningVideoProgress

    private var status: String? {
        if record.completed { return "視聴済み" }
        return record.watchedFraction(duration: topic.main.seconds) > 0 ? "視聴中" : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VideoLessonArtwork(title: topic.title, file: topic.main.file, duration: topic.main.durationLabel,
                               compact: true, showsPlayOverlay: false)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(VideoLibraryStyle.border))
                .overlay(alignment: .topTrailing) {
                    if let status {
                        HStack(spacing: 4) {
                            Image(systemName: record.completed ? "checkmark.circle" : "play.circle")
                            Text(status)
                        }
                        .font(.caption.bold())
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(Color(hex: record.completed ? "047563" : "215C96"), in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.85)))
                        .padding(6)
                    }
                }
            Text(topic.title).font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(topic.title)
        .accessibilityValue("本編 \(topic.main.durationLabel) \(status ?? "未視聴")")
    }
}

private struct VideoResumeBar: View {
    let item: LearningVideoItem
    let record: LearningVideoProgress
    let exam: LearningVideoExam
    let play: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var verticalSize
    @Environment(\.colorScheme) private var scheme

    private var remaining: String {
        let seconds = Int(max(0, item.clip.seconds - record.seconds).rounded(.up))
        let minutes = seconds >= 60 ? "\(seconds / 60)分" : ""
        let tail = seconds % 60 == 0 ? "" : "\(seconds % 60)秒"
        return "残り" + minutes + tail
    }

    private var progressTint: Color {
        switch exam {
        case .itPassport: return Color(hex: "7aebce")
        case .basicInfo: return Color(hex: "9ad9ff")
        case .appliedInfo: return Color(hex: "ffc0d9")
        case .strategy: return Color(hex: "dcc8ff")
        }
    }

    private var fill: Color {
        if exam == .appliedInfo { return Color(hex: scheme == .dark ? "69334b" : "89405e") }
        if exam == .strategy { return Color(hex: scheme == .dark ? "45336b" : "5b4290") }
        if exam == .basicInfo { return Color(hex: scheme == .dark ? "1c4265" : "245984") }
        return Color(hex: scheme == .dark ? "144940" : "07564e")
    }

    var body: some View {
        Button(action: play) {
            HStack(spacing: 12) {
                if !typeSize.isAccessibilitySize {
                    VideoLessonArtwork(title: item.topicTitle, file: item.clip.file, duration: nil,
                                       compact: true, portrait: item.isShort, showsPlayOverlay: false)
                        .frame(width: item.isShort ? 30 : 88, height: item.isShort ? 54 : 49.5)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text(item.title).font(.subheadline.weight(.semibold))
                        .lineLimit(verticalSize == .compact ? 1 : 2)
                        .multilineTextAlignment(.leading)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) {
                            Text("続きから見る")
                            Text(remaining).monospacedDigit()
                        }.fixedSize()
                        Text("続きから見る")
                    }
                    .font(.caption).foregroundStyle(.white.opacity(0.92))
                    ProgressView(value: record.watchedFraction(duration: item.clip.seconds))
                        .tint(progressTint)
                        .environment(\.colorScheme, .dark)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "play.fill").font(.body.weight(.semibold))
                    .foregroundStyle(fill).frame(width: 44, height: 44)
                    .background(.white, in: Circle())
            }
            .foregroundStyle(.white)
            .padding(11)
            .background(fill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.title)を続きから見る")
        .accessibilityValue(remaining)
        .accessibilityIdentifier("videos.resume")
    }
}

private struct LearningVideoTopicView: View {
    let topic: LearningVideoTopic
    let catalog: LearningVideoCatalog
    @ObservedObject var progress: LearningVideoProgressStore
    let entrySource: String
    @State private var loggedOpen = false
    @ObservedObject private var appState = AppState.shared
    @State private var premiumShort: LearningVideoItem?
    @State private var practiceSource: LearningVideoPracticeSource?
    @State private var practiceUnavailable = false
    let watch: (LearningVideoWatchRequest) -> Void
    @ScaledMetric(relativeTo: .subheadline) private var shortCardWidth: CGFloat = 108

    private var completedShortCount: Int {
        topic.items(shorts: true).filter { progress.progress(for: $0).completed }.count
    }

    var body: some View {
        let main = topic.items(shorts: false)[0]
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                let questionCount = LearningVideoPracticeQuestions.questionCount(for: topic.id)
                if questionCount > 0 {
                    VideoTopicPracticeCard(watched: progress.watchedCount(for: topic),
                                           videoCount: 1 + topic.shorts.count, questionCount: questionCount,
                                           score: progress.practiceScores[topic.id]) {
                        startPractice(for: main)
                    }
                }
                mainButton(main)
                if !topic.shorts.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        shortSectionHeading
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(alignment: .top, spacing: 12) {
                                ForEach(topic.items(shorts: true)) { item in
                                    shortCard(item)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
            .frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
        .background(VideoLibraryStyle.background.ignoresSafeArea())
        .navigationTitle(topic.title).navigationBarTitleDisplayMode(.inline)
        .questScreen(.videoTopic)
        .fullScreenCover(item: $practiceSource) { source in
            LearningVideoPracticePreview(source: source, onClose: { practiceSource = nil })
        }
        .alert("確認問題を開けませんでした", isPresented: $practiceUnavailable) {
            Button("閉じる", role: .cancel) {}
        }
        .sheet(item: $premiumShort) { _ in
            PreView(audioManager: .shared, source: .learningVideo)
                .environmentObject(appState)
        }
        .onAppear {
            if let firstShort = topic.items(shorts: true).first, firstShort.isFree {
                LearningShortPreparation.shared.prepare(firstShort)
            }
            guard !loggedOpen else { return }
            loggedOpen = true
            LearningVideoAnalytics.log("learning_video_topic_open",
                                       ["topic_id": topic.id, "entry_source": entrySource])
        }
    }

    private var shortSectionHeading: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                shortSectionTitle.fixedSize()
                Spacer(minLength: 0)
                shortCompletionCount.fixedSize()
            }
            VStack(alignment: .leading, spacing: 6) {
                shortSectionTitle.fixedSize(horizontal: false, vertical: true)
                shortCompletionCount
            }
        }
    }

    private var shortSectionTitle: some View {
        VideoLibrarySectionTitle(title: "忙しい人向けの分割ショート動画", symbol: "bolt")
    }

    private var shortCompletionCount: some View {
        Text("\(completedShortCount)/\(topic.shorts.count) 視聴済み")
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            .accessibilityLabel("ショート\(topic.shorts.count)本中\(completedShortCount)本視聴済み")
    }

    private func startPractice(for item: LearningVideoItem) {
        let families = LearningVideoPracticeQuestions.families(for: item.topicID)
        let questions = LearningVideoPracticeQuestions.draw(from: families)
        guard !questions.isEmpty else {
            practiceUnavailable = true
            return
        }
        practiceSource = LearningVideoPracticeSource(item: item, catalog: catalog, progress: progress,
                                                     families: families, questions: questions)
    }

    private func mainButton(_ item: LearningVideoItem) -> some View {
        let record = progress.progress(for: item)
        let canResume = record.resumePosition(duration: item.clip.seconds) > 0
        return Button {
            watch(LearningVideoWatchRequest(items: [item], startID: item.id, isShort: false,
                                            entrySource: entrySource, playSource: "topic_main", catalog: catalog))
        } label: {
            ZStack(alignment: .bottomLeading) {
                Color.clear.aspectRatio(16 / 10, contentMode: .fit)
                VStack(alignment: .leading, spacing: 9) {
                    Spacer(minLength: 54)
                    VStack(alignment: .leading, spacing: 9) {
                        Text(topic.category).font(.caption.weight(.medium))
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .center, spacing: 12) {
                                Text(topic.title).font(.title2.bold()).fixedSize()
                                Spacer(minLength: 0)
                                mainPlayLabel(record: record, canResume: canResume).fixedSize()
                            }
                            VStack(alignment: .leading, spacing: 9) {
                                Text(topic.title).font(.title2.bold())
                                    .fixedSize(horizontal: false, vertical: true)
                                mainPlayLabel(record: record, canResume: canResume)
                            }
                        }
                        Text("本編 \(item.clip.durationLabel)" + (appState.isSubscribed ? "" : " ・ 途中まで無料"))
                            .font(.caption.monospacedDigit())
                        VideoLessonProgress(record: record, duration: item.clip.seconds, onArtwork: true)
                    }
                    .padding(14)
                    .shadow(color: .black.opacity(0.55), radius: 2, y: 1)
                    .background(alignment: .bottom) { VideoLessonInformationShade() }
                }
                .foregroundStyle(.white)
            }
            .background {
                VideoLessonArtwork(title: topic.title, file: item.clip.file, duration: nil,
                                   informationOverlay: true)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("videos.play.\(item.id)")
    }

    private func mainPlayLabel(record: LearningVideoProgress, canResume: Bool) -> some View {
        Label(record.completed ? "もう一度見る" : canResume ? "続きから再生" : "本編を見る",
              systemImage: "play.fill")
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Color.white.opacity(0.16), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.45), lineWidth: 1))
    }

    private func shortCard(_ item: LearningVideoItem) -> some View {
        let record = progress.progress(for: item)
        return Button {
            guard item.isFree || appState.isSubscribed else {
                LearningVideoAnalytics.log("learning_video_premium_gate", ["video_id": item.id, "topic_id": item.topicID])
                premiumShort = item
                return
            }
            watch(LearningVideoWatchRequest(items: catalog.shorts, startID: item.id, isShort: true,
                                            entrySource: entrySource, playSource: "topic_short", catalog: catalog))
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(item.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(3, reservesSpace: true)
                    .fixedSize(horizontal: false, vertical: true)
                VideoLessonProgress(record: record, duration: item.clip.seconds, onArtwork: true)
            }
            .padding(9)
            .shadow(color: .black.opacity(0.55), radius: 2, y: 1)
            .background(alignment: .bottom) { VideoLessonInformationShade() }
            .frame(width: shortCardWidth, alignment: .leading)
            .frame(minHeight: shortCardWidth * 2, alignment: .bottomLeading)
            .background {
                VideoLessonArtwork(title: item.topicTitle, file: item.clip.file,
                                   duration: item.clip.durationLabel, portrait: true,
                                   informationOverlay: true)
            }
            .overlay(alignment: .topLeading) {
                if !appState.isSubscribed {
                    Group {
                        if item.isFree {
                            Label("無料", systemImage: "play.circle")
                        } else {
                            Image(systemName: "crown.fill")
                                .foregroundStyle(.yellow)
                                .accessibilityLabel("プレミアムプラン")
                        }
                    }
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 5)
                        .background(.black.opacity(0.75), in: Capsule())
                        .padding(7)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("videos.play.\(item.id)")
    }
}

private struct VideoTopicPracticeCard: View {
    let watched: Int
    let videoCount: Int
    let questionCount: Int
    let score: LearningVideoPracticeScore?
    let start: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme
    @ScaledMetric(relativeTo: .subheadline) private var diameter: CGFloat = 62

    private var tint: Color {
        scheme == .dark ? VideoLibraryStyle.overlayAccent : Color(hex: "007F70")
    }

    var body: some View {
        VStack(spacing: 14) {
            if typeSize >= .xxLarge {
                viewing
                Divider()
                accuracy
            } else {
                HStack(alignment: .top, spacing: 14) {
                    viewing
                    Divider()
                    accuracy
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            Button(action: start) {
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    Label("確認問題を解く", systemImage: "checklist")
                        .font(.headline)
                    Text("\(questionCount)問")
                        .font(.caption.weight(.semibold)).fixedSize()
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(.primary.opacity(0.14), in: RoundedRectangle(cornerRadius: 6))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.bold())
                }
                .foregroundStyle(scheme == .dark ? Color(hex: "093B33") : Color.white)
                .padding(.horizontal, 12).padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(tint, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("確認問題を\(questionCount)問解く")
            .accessibilityIdentifier("videos.topicPractice")
        }
        .padding(14)
        .background(VideoLibraryStyle.surface, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(VideoLibraryStyle.border))
        .shadow(color: .black.opacity(0.045), radius: 6, y: 3)
    }

    private var viewing: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text("視聴済み")
            } icon: {
                Image(systemName: "play.circle").foregroundStyle(tint)
            }
            .font(.subheadline.weight(.semibold))
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("\(watched)").font(.largeTitle.bold())
                    Text("/ \(videoCount)本").font(.subheadline).foregroundStyle(.secondary)
                }
                .monospacedDigit()
                HStack(spacing: 4) {
                    ForEach(0..<videoCount, id: \.self) { index in
                        Capsule().fill(index < watched ? VideoLibraryStyle.accent : Color.primary.opacity(0.09))
                    }
                }.frame(height: 6)
            }
            .frame(minHeight: diameter)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("視聴済み")
        .accessibilityValue("\(videoCount)本中\(watched)本")
        .accessibilityIdentifier("videos.topicWatched")
    }

    private var accuracy: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text("前回の正答率")
            } icon: {
                Image(systemName: "trophy").foregroundStyle(scheme == .dark ? .yellow : Color(hex: "B36C00"))
            }
            .font(.subheadline.weight(.semibold))
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 9) { scoreRing; scoreText }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 6) { scoreRing; scoreText }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("前回の正答率")
        .accessibilityValue(score.map { "\($0.percentage)%、\($0.total)問中\($0.correct)問正解" } ?? "未挑戦")
        .accessibilityIdentifier("videos.topicAccuracy")
    }

    private var scoreRing: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.09), lineWidth: diameter * 0.1)
            if let score {
                Circle().trim(from: 0, to: CGFloat(score.fraction))
                    .stroke(Color(hex: "F0AC36"), lineWidth: diameter * 0.1)
                    .rotationEffect(.degrees(-90))
            }
            Text(score.map { "\($0.percentage)%" } ?? "—")
                .font(.subheadline.bold().monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.75)
                .frame(width: diameter * 0.73)
        }
        .padding(diameter * 0.05)
        .frame(width: diameter, height: diameter)
    }

    @ViewBuilder private var scoreText: some View {
        if let score {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(score.total)問中").font(.caption).foregroundStyle(.secondary)
                Text("\(score.correct)問正解").font(.subheadline.bold())
            }
        } else {
            Text("未挑戦").font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

#if DEBUG
private struct VideoLibraryGridPreviews: PreviewProvider {
    static var previews: some View {
        let topics = [
            LearningVideoTopic(id: "dns", title: "DNSのしくみ", category: "テクノロジ系",
                               main: LearningVideoClip(file: "dns_r20261211.mp4", title: nil, seconds: 83.5), shorts: []),
            LearningVideoTopic(id: "raid", title: "RAIDのしくみ", category: "テクノロジ系",
                               main: LearningVideoClip(file: "raid_r20261211.mp4", title: nil, seconds: 87.9), shorts: []),
            LearningVideoTopic(id: "pubkey", title: "公開鍵暗号", category: "テクノロジ系",
                               main: LearningVideoClip(file: "pubkey_r20261211.mp4", title: nil, seconds: 95.5), shorts: [])
        ]
        let record = LearningVideoProgress(seconds: 36)
        let records = ["dns": record, "raid": LearningVideoProgress(completed: true)]
        VStack(spacing: 16) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())]) {
                ForEach(topics) { topic in
                    VideoLibraryTopicTile(topic: topic, record: records[topic.id] ?? LearningVideoProgress())
                }
            }
            VideoResumeBar(item: topics[0].items(shorts: false)[0], record: record, exam: .itPassport) {}
        }
        .padding(17)
        .frame(width: 375)
        .background(VideoLibraryStyle.background)
        .previewLayout(.sizeThatFits)
    }
}

private struct VideoExamTabsPreviews: PreviewProvider {
    static var previews: some View {
        Group {
            VideoExamTabs(selection: .itPassport, onSelect: { _ in })
            VideoExamTabs(selection: .basicInfo, onSelect: { _ in })
            VideoExamTabs(selection: .appliedInfo, onSelect: { _ in })
                .environment(\.colorScheme, .dark)
                .dynamicTypeSize(.accessibility2)
        }
        .padding(.horizontal, 20)
        .frame(width: 320)
        .background(VideoLibraryStyle.background)
        .previewLayout(.sizeThatFits)
    }
}

private struct VideoTopicPracticeCardPreviews: PreviewProvider {
    static var previews: some View {
        Group {
            VideoTopicPracticeCard(watched: 2, videoCount: 4, questionCount: 5,
                                   score: LearningVideoPracticeScore(correct: 4, total: 5)) {}
            VideoTopicPracticeCard(watched: 0, videoCount: 4, questionCount: 5, score: nil) {}
                .preferredColorScheme(.dark)
            VideoTopicPracticeCard(watched: 4, videoCount: 4, questionCount: 5,
                                   score: LearningVideoPracticeScore(correct: 5, total: 5)) {}
                .dynamicTypeSize(.accessibility2)
        }
        .padding(20)
        .background(VideoLibraryStyle.background)
        .previewLayout(.sizeThatFits)
    }
}
#endif

private struct VideoLessonInformationShade: View {
    var body: some View {
        LinearGradient(stops: [
            .init(color: .clear, location: 0),
            .init(color: Color(white: 0.09).opacity(0.56), location: 0.25),
            .init(color: Color(white: 0.06).opacity(0.74), location: 1)
        ], startPoint: .top, endPoint: .bottom)
        .padding(.top, -24)
        .allowsHitTesting(false)
    }
}

private struct VideoLessonProgress: View {
    let record: LearningVideoProgress
    let duration: Double
    var onArtwork = false

    private var fraction: Double { record.watchedFraction(duration: duration) }
    private var percentage: Int { Int((fraction * 100).rounded(.down)) }
    private var status: String { record.completed ? "視聴済み" : fraction > 0 ? "視聴中" : "未視聴" }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ProgressView(value: fraction)
                .progressViewStyle(.linear)
                .tint(onArtwork ? VideoLibraryStyle.overlayAccent : VideoLibraryStyle.accent)
                .environment(\.colorScheme, onArtwork ? .dark : colorScheme)
            HStack(spacing: 4) {
                if record.completed {
                    Image(systemName: "checkmark.circle.fill")
                }
                Text(status)
                Spacer(minLength: 0)
                Text("\(percentage)%").monospacedDigit()
            }
            .font(.caption2.weight(.medium))
            .foregroundStyle(onArtwork ? Color.white : record.completed ? VideoLibraryStyle.accent : Color.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("視聴の進み具合、\(status)")
        .accessibilityValue("\(percentage)%")
    }

    @Environment(\.colorScheme) private var colorScheme
}

private enum VideoLibraryStyle {
    static let accent = Color(hex: "11998e")
    static let overlayAccent = Color(hex: "51d9c7")
    static let background = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 0.06, green: 0.10, blue: 0.09, alpha: 1)
            : UIColor(red: 0.965, green: 0.980, blue: 0.973, alpha: 1)
    })
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
    static let border = Color.primary.opacity(0.065)
}

private struct VideoLibrarySectionTitle: View {
    let title: String
    var symbol: String?

    var body: some View {
        HStack(spacing: 7) {
            if let symbol {
                Image(systemName: symbol).foregroundStyle(VideoLibraryStyle.accent)
            }
            Text(title).foregroundStyle(.primary)
        }.font(.headline).accessibilityAddTraits(.isHeader)
    }
}

/// Bundled video frames keep browsing independent of remote image/video requests.
/// Newly published clips without a bundled frame retain the topic illustration.
private struct VideoLessonArtwork: View {
    let title: String
    let file: String
    let duration: String?
    var compact = false
    var portrait = false
    var informationOverlay = false
    var showsPlayOverlay = true
    @Environment(\.colorScheme) private var colorScheme

    private var appearance: (symbol: String, companion: String, color: Color) {
        let text = title.lowercased()
        if ["暗号", "署名", "セキュリティ", "認証"].contains(where: text.contains) {
            return ("shield.lefthalf.filled", "key.fill", Color(hex: "7779AA"))
        }
        if ["raid", "バックアップ", "データ", "記憶"].contains(where: text.contains) {
            return ("externaldrive.fill", "square.stack.3d.up.fill", Color(hex: "A98745"))
        }
        if ["dns", "dhcp", "nat", "サブネット", "ネットワーク"].contains(where: text.contains) {
            return ("network", "cloud", VideoLibraryStyle.accent)
        }
        if ["進数", "計算", "論理"].contains(where: text.contains) {
            return ("number", "circle.grid.2x2", Color(hex: "8A72A0"))
        }
        return ("play.rectangle", "book.closed", VideoLibraryStyle.accent)
    }

    var body: some View {
        ZStack {
            if let image = UIImage(named: "LearningVideoThumbnail_" + String(file.dropLast(4)).replacingOccurrences(of: "_r20261211", with: "")) {
                Color.black
                    .overlay {
                        Image(uiImage: image)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: informationOverlay ? .fill : .fit)
                    }
            } else {
                topicIllustration
            }

            if showsPlayOverlay {
                if informationOverlay {
                    Color(red: 0.16, green: 0.17, blue: 0.19).opacity(0.14)
                } else {
                    Color.black.opacity(0.38)
                }

                Image(systemName: "play.fill")
                    .font(.system(size: compact ? 13 : 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .offset(x: 1)
                    .frame(width: compact ? 28 : 36, height: compact ? 28 : 36)
                    .background(Color.black.opacity(0.25), in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.7), lineWidth: 1))
                    .offset(y: informationOverlay ? (portrait ? -18 : -35) : 0)
            }
        }
        .overlay(alignment: informationOverlay ? .topTrailing : .bottomTrailing) {
            if let duration {
                Text(duration).font(.caption2.monospacedDigit().weight(.medium))
                    .foregroundStyle(.white).padding(.horizontal, 6).padding(.vertical, 3)
                    .background(Color.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 5))
                    .padding(7)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: compact ? 12 : (portrait ? 14 : 18), style: .continuous))
        .accessibilityHidden(true)
    }

    private var topicIllustration: some View {
        let style = appearance
        return ZStack {
            VideoLibraryStyle.surface
            style.color.opacity(colorScheme == .dark ? 0.22 : 0.13)
            GeometryReader { geometry in
                Circle().stroke(style.color.opacity(0.12), lineWidth: 1)
                    .frame(width: geometry.size.width * 0.95, height: geometry.size.width * 0.95)
                    .offset(x: geometry.size.width * 0.55, y: -geometry.size.width * 0.45)
                Circle().stroke(style.color.opacity(0.10), lineWidth: 1)
                    .frame(width: geometry.size.width * 0.8, height: geometry.size.width * 0.8)
                    .offset(x: -geometry.size.width * 0.45, y: geometry.size.height * 0.7)
            }
            VStack(spacing: compact ? 8 : 16) {
                HStack(spacing: compact ? 8 : 14) {
                    Image(systemName: style.symbol)
                    if !portrait {
                        Capsule().frame(width: compact ? 12 : 26, height: 1).opacity(0.5)
                        Image(systemName: style.companion)
                    }
                }.font(.system(size: compact ? 23 : portrait ? 30 : 42, weight: .light))
                if !compact {
                    Text(title).font(portrait ? .subheadline.weight(.bold) : .title3.weight(.bold))
                        .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.8)
                        .padding(.horizontal, 8)
                }
            }
            .foregroundStyle(style.color).brightness(colorScheme == .dark ? 0.2 : 0)
            .padding(.bottom, duration == nil ? 0 : 12)
        }
    }
}

private extension View {
    func videoLibraryCard(radius: CGFloat = 21) -> some View {
        background(VideoLibraryStyle.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(VideoLibraryStyle.border, lineWidth: 1))
    }
}
