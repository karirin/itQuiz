import SwiftUI

private extension LearningQualification {
    var reportExam: AccuracyExam? {
        switch self {
        case .itPassport: return .it
        case .basicInfo: return .info
        case .appliedInfo: return .applied
        default: return nil
        }
    }

    var extraExam: AdditionalExam? {
        switch self {
        case .securityManagement: return .securityManagement
        case .securitySpecialist: return .securitySpecialist
        case .networkSpecialist: return .networkSpecialist
        case .databaseSpecialist: return .databaseSpecialist
        default: return nil
        }
    }

    var studyLevels: [QuizLevel] {
        if let exam = reportExam { return AccuracyArea.allCases.map { exam.level(for: $0) } }
        if let exam = extraExam { return exam.categories.map(\.level) }
        return self == .strategy ? [.kikaku, .sekkei, .kaihatu, .unyouhoshu]
                                 : [.computerSystem, .softHard, .netwarkTusin, .ESsecurity]
    }

    var reviewLevelForPlan: QuizLevel {
        reportExam?.reviewLevel ?? extraExam?.reviewLevel ?? (self == .strategy ? .incorrectITStrategyAnswer : .incorrectESAnswer)
    }

    // Load a single question bank only when starting the exercise.
    func practiceBank(for level: QuizLevel) -> [QuizQuestion] {
        if let exam = reportExam, let area = AccuracyArea.allCases.first(where: { exam.level(for: $0) == level }) {
            return AnalysisQuestionBank.questions(exam: exam, area: area)
        }
        let binding = Binding.constant(false)
        switch level {
        case .kikaku: return QuizSystemKikakuListView(isPresenting: binding).quizBeginnerList
        case .sekkei: return QuizSystemSekkeiListView(isPresenting: binding).quizBeginnerList
        case .kaihatu: return QuizSystemKaihatuListView(isPresenting: binding).quizBeginnerList
        case .unyouhoshu: return QuizSystemUnyouHoshuListView(isPresenting: binding).quizBeginnerList
        case .computerSystem: return QuizComputerSystemListView(isPresenting: binding).quizBeginnerList
        case .softHard: return QuizSoftHardListView(isPresenting: binding).quizBeginnerList
        case .netwarkTusin: return QuizTusinNetworkListView(isPresenting: binding).quizBeginnerList
        case .ESsecurity: return QuizESsecurityListView(isPresenting: binding).quizBeginnerList
        default: return AdditionalExamQuestionBank.questions(for: level)
        }
    }

    func progress(_ data: Data, now: Date) -> (practice: Int, review: Int) {
        let counts = StudyDayProgress.read(data, day: LearningDates.key(now)).counts
        let practice = studyLevels.reduce(0) { $0 + (counts[$1.description] ?? 0) }
        return (practice, counts[reviewLevelForPlan.description] ?? 0)
    }

    var studyTint: Color { reportExam?.accent ?? AccuracyExam.it.accent }
}

struct StudyPlanEntry: View {
    let course: LearningQualification
    let owner: String
    @AppStorage private var saved: Data
    @AppStorage private var progress: Data
    @State private var showing = false
    @Environment(\.dynamicTypeSize) private var size

    init(course: LearningQualification, owner: String) {
        self.course = course
        self.owner = owner
        _saved = AppStorage(wrappedValue: Data(), StudySchedule.key(owner: owner, course: course.rawValue))
        _progress = AppStorage(wrappedValue: Data(), StudyDayProgress.key(owner))
    }

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = context.date
            Button { showing = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.title3.bold()).foregroundStyle(course.studyTint)
                    VStack(alignment: .leading, spacing: 5) {
                        if let plan = StudySchedule.read(saved), plan.remaining(on: now) >= 0 {
                            let today = course.progress(progress, now: now)
                            let total = plan.practiceTarget + plan.reviewTarget
                            let done = today.practice + today.review
                            let row = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
                            row {
                                Text(plan.countdown(on: now)).font(.subheadline.bold())
                                Text("今日 \(done) / \(total)問").font(.caption.bold()).foregroundStyle(course.studyTint)
                            }
                            ProgressView(value: Double(min(done, total)), total: Double(total)).tint(course.studyTint)
                        } else {
                            Text(saved.isEmpty ? "試験までの学習計画を立てる" : "次の試験日を設定")
                                .font(.subheadline.bold())
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14).padding(.vertical, 9)
                .frame(minHeight: 46)
                .learningModeGlassSurface(gradient: course.gradient)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("study.plan.open")
        }
        .sheet(isPresented: $showing) { StudyPlanView(course: course, owner: owner) }
    }
}

private struct StudyPractice: Identifiable {
    let id = UUID()
    let level: QuizLevel
    let questions: [QuizQuestion]
}

private struct StudyPracticeView: View {
    let session: StudyPractice
    @Environment(\.dismiss) private var dismiss
    @StateObject private var interstitial = Interstitial()
    @State private var showing = true

    var body: some View {
        QuizView(quizzes: session.questions, quizLevel: session.level,
                 authManager: AuthManager.shared, audioManager: AudioManager.shared,
                 isPresenting: $showing, interstitial: interstitial)
            .onChange(of: showing) { if !$0 { dismiss() } }
    }
}

struct StudyPlanView: View {
    let course: LearningQualification
    let owner: String
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var connectivity: ConnectivityMonitor
    @ObservedObject private var account = AuthManager.shared
    @ObservedObject private var appState = AppState.shared
    @StateObject private var accuracy = LearningModeAccuracyStore()
    @AppStorage private var saved: Data
    @AppStorage private var progress: Data
    @State private var examDate: Date
    @State private var minutes: Int
    @State private var session: StudyPractice?
    @State private var mistakes: [QuizQuestion] = []
    @State private var message: String?
    @State private var confirmReset = false
    @State private var refresh = UUID()
    @State private var now = Date()

    init(course: LearningQualification, owner: String) {
        self.course = course
        self.owner = owner
        let key = StudySchedule.key(owner: owner, course: course.rawValue)
        _saved = AppStorage(wrappedValue: Data(), key)
        _progress = AppStorage(wrappedValue: Data(), StudyDayProgress.key(owner))
        let plan = StudySchedule.read(UserDefaults.standard.data(forKey: key) ?? Data())
        let calendar = LearningDates.calendar()
        let today = calendar.startOfDay(for: Date())
        let valid = plan.flatMap { calendar.date(from: $0.examDay) }.flatMap { $0 >= today ? $0 : nil }
        _examDate = State(initialValue: valid ?? calendar.date(byAdding: .day, value: 30, to: today) ?? today)
        _minutes = State(initialValue: plan?.minutes ?? 20)
    }

    private var plan: StudySchedule { StudySchedule(examDate: examDate, minutes: minutes) }
    private var edited: Bool { StudySchedule.read(saved) != plan }
    private var tint: Color { course.studyTint }
    private var availableReviews: [QuizQuestion] {
        ReviewAccessPolicy.available(mistakes, userID: owner, subscribed: appState.isSubscribed)
    }
    private var studyLevel: QuizLevel? {
        let levels = course.studyLevels
        guard !levels.isEmpty else { return nil }
        if appState.isSubscribed, let weak = levels.filter({ accuracy.count(for: $0, userID: owner).answers >= 5 })
            .min(by: { (accuracy.count(for: $0, userID: owner).rate ?? 1) < (accuracy.count(for: $1, userID: owner).rate ?? 1) }) {
            return weak
        }
        let day = LearningDates.calendar().ordinality(of: .day, in: .year, for: now) ?? 1
        return levels[(day - 1) % levels.count]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    AnalysisCard(gradient: course.gradient) {
                        DatePicker("試験日", selection: $examDate, in: LearningDates.calendar().startOfDay(for: now)...,
                                   displayedComponents: .date)
                            .environment(\.locale, Locale(identifier: "ja_JP"))
                            .accessibilityIdentifier("study.plan.date")
                        Text("1日の学習時間").font(.subheadline.bold())
                        Picker("1日の学習時間", selection: $minutes) {
                            ForEach(StudySchedule.choices, id: \.self) { Text("\($0)分").tag($0) }
                        }.pickerStyle(.segmented)
                        if edited {
                            Button(saved.isEmpty ? "この計画で始める" : "変更を保存") {
                                saved = (try? JSONEncoder().encode(plan)) ?? saved
                            }
                            .buttonStyle(AnalysisActionButtonStyle(accent: tint))
                            .accessibilityIdentifier("study.plan.save")
                        } else {
                            Label("この端末に保存済み", systemImage: "checkmark.circle.fill")
                                .font(.caption.bold()).foregroundStyle(tint)
                        }
                    }
                    tasks
                    if !saved.isEmpty {
                        Button("学習計画を削除", role: .destructive) { confirmReset = true }
                            .font(.subheadline).frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .padding(16).frame(maxWidth: 620).frame(maxWidth: .infinity)
            }
            .background { LearningModeGlassBackground() }
            .questScreen(.plan)
            .navigationTitle("試験までの学習計画")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() } }
            }
        }
        .tint(tint)
        .task(id: refresh) { await load() }
        .onChange(of: account.currentUserId) { if $0 != owner { dismiss() } }
        .onChange(of: appState.isSubscribed) { _ in refresh = UUID() }
        .onChange(of: connectivity.isConnected) { _ in refresh = UUID() }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in refresh = UUID() }
        .fullScreenCover(item: $session, onDismiss: { refresh = UUID() }) { StudyPracticeView(session: $0) }
        .confirmationDialog("学習計画を削除しますか", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("削除", role: .destructive) { saved = Data(); dismiss() }
            Button("キャンセル", role: .cancel) {}
        } message: { Text("これまでの学習記録は残ります。") }
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(course.title).font(.subheadline.bold())
                Text(plan.countdown(on: now)).font(.title2.bold())
                Text("今日の目安　\(minutes)分").font(.subheadline)
            }
            Spacer()
            Image("プレミアムプランライム").resizable().scaledToFit().frame(width: 68, height: 68).accessibilityHidden(true)
        }
        .foregroundStyle(.white).padding(18)
        .background(LinearGradient(colors: [Color(hex: "163958"), Color(hex: "11696D")],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 20))
    }

    private var tasks: some View {
        let today = course.progress(progress, now: now)
        let total = plan.practiceTarget + plan.reviewTarget
        let done = today.practice + today.review
        let reviews = availableReviews
        let targets = plan.targets(on: now, reviewCount: reviews.count + today.review)
        let remaining = max(0, total - done)
        let toReview = min(remaining, min(reviews.count, max(0, targets.review - today.review)))
        let toPractice = remaining - toReview
        return AnalysisCard(gradient: course.gradient) {
            HStack {
                Text("今日の学習").font(.headline)
                Spacer()
                Text("\(done) / \(total)問").font(.subheadline.bold()).foregroundStyle(tint)
            }
            ProgressView(value: Double(min(done, total)), total: Double(total)).tint(tint)
            if edited {
                Text("計画を保存すると、ここから問題を解けます。").font(.caption).foregroundStyle(.secondary)
            }
            if remaining == 0 {
                Label("今日の目標を達成しました", systemImage: "checkmark.circle.fill").foregroundStyle(tint)
            }
            if toReview > 0 {
                taskButton("間違えた問題を復習", icon: "arrow.counterclockwise", count: toReview) {
                    start(course.reviewLevelForPlan, questions: Array(availableReviews.shuffled().prefix(toReview)))
                }
            }
            if let level = studyLevel, toPractice > 0 {
                taskButton(level.reviewDisplayName, icon: "pencil.line", count: toPractice) {
                    start(level, questions: Array(course.practiceBank(for: level).filter(\.hasValidAnswer).shuffled().prefix(toPractice)))
                }
            }
            if plan.remaining(on: now) <= 7 && toReview > 0 {
                Text("試験直前は、復習を優先します。").font(.caption).foregroundStyle(.secondary)
            }
            if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
            if let videoExam = LearningVideoExam(rawValue: course.rawValue) {
                Divider()
                StudyPlanVideo(exam: videoExam, owner: owner, now: now)
            }
            Text("この端末で今日解いた演習と復習の問題数を集計します。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func taskButton(_ title: String, icon: String, count: Int, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                Text(title).multilineTextAlignment(.leading)
                Spacer()
                Text("\(count)問").fixedSize()
                Image(systemName: "chevron.right").font(.caption.bold())
            }
        }
        .buttonStyle(AnalysisActionButtonStyle(accent: tint))
        .disabled(edited).opacity(edited ? 0.55 : 1)
    }

    private func start(_ level: QuizLevel, questions: [QuizQuestion]) {
        guard account.currentUserId == owner, !questions.isEmpty else {
            message = "問題を準備できませんでした。学習計画を開き直してください。"
            return
        }
        session = StudyPractice(level: level, questions: questions)
    }

    @MainActor
    private func load() async {
        guard account.currentUserId == owner else { return }
        now = Date()
        let today = LearningDates.calendar().startOfDay(for: now)
        if examDate < today { examDate = today }
        message = nil
        if let extra = course.extraExam {
            mistakes = AdditionalExamReviewStore.questions(exam: extra, userID: owner)
        } else {
            mistakes = LocalIncorrectAnswerStore.questions(userId: owner, category: course.reviewLevelForPlan.localReviewCategory)
        }
        guard connectivity.isConnected else { return }
        if let exam = course.reportExam {
            do {
                let all = try await LearningAnalyticsService.fetchReviews(userID: owner, exam: exam)
                guard !Task.isCancelled, account.currentUserId == owner else { return }
                mistakes = all
            } catch {
                if !Task.isCancelled { message = "保存済みの復習問題だけを使っています。" }
            }
        }
        if appState.isSubscribed, !Task.isCancelled {
            await accuracy.refresh(userID: owner, isConnected: true, isShowingQuiz: false)
        }
    }
}

private struct StudyPlanVideo: View {
    let exam: LearningVideoExam
    let owner: String
    let now: Date
    @StateObject private var library = LearningVideoLibrary()
    @StateObject private var progress: LearningVideoProgressStore
    @State private var request: LearningVideoWatchRequest?

    init(exam: LearningVideoExam, owner: String, now: Date) {
        self.exam = exam
        self.owner = owner
        self.now = now
        _progress = StateObject(wrappedValue: LearningVideoProgressStore(accountID: owner))
    }

    private var lesson: LearningVideoItem? {
        guard let catalog = library.catalog, catalog.exam == exam.title else { return nil }
        let lessons = catalog.topics.compactMap { $0.items(shorts: true).first(where: \.isFree) }
        guard !lessons.isEmpty else { return nil }
        let day = LearningDates.calendar().ordinality(of: .day, in: .year, for: now) ?? 1
        return lessons[(day - 1) % lessons.count]
    }

    var body: some View {
        Group {
            if let lesson {
                let watched = progress.progress(for: lesson)
                let complete = watched.completed && watched.updatedAt.map { Calendar.current.isDate($0, inSameDayAs: now) } == true
                Button {
                    request = LearningVideoWatchRequest(items: [lesson], startID: lesson.id, isShort: true,
                                                        entrySource: "study_plan", catalog: library.catalog)
                } label: {
                    HStack {
                        Image(systemName: complete ? "checkmark.circle.fill" : "play.rectangle.fill")
                        VStack(alignment: .leading, spacing: 4) {
                            Text(lesson.topicTitle).font(.subheadline.bold())
                            Text(complete ? "視聴済み" : "今日のショート動画　\(lesson.clip.durationLabel)").font(.caption)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.bold())
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain)
            } else if library.isLoading {
                ProgressView("動画を準備中")
            } else {
                Button("今日の動画を再読み込み") { Task { await library.load(exam: exam) } }
            }
        }
        .task(id: exam) { await library.load(exam: exam) }
        .fullScreenCover(item: $request) { LearningVideoWatchView(request: $0, progress: progress) }
    }
}
