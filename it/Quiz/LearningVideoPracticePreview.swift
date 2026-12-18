import SwiftUI

struct LearningVideoPracticeSource: Identifiable {
    var id: String { item.id }
    let item: LearningVideoItem
    let catalog: LearningVideoCatalog?
    let progress: LearningVideoProgressStore
    let families: [[QuizQuestion]]
    let questions: [QuizQuestion]
}

/// Reuses the exercise UI for reviewed, exam-specific questions without changing quiz scores.
struct LearningVideoPracticePreview: View {
    static let argument = "-LearningVideoPracticePreview"
    let source: LearningVideoPracticeSource?
    let onClose: (() -> Void)?
    let onNextVideo: (() -> Void)?
    let onReturnToLibrary: (() -> Void)?
    @State private var session: LearningVideoPracticePreviewSession
    @State private var reviewSource: LearningVideoPracticeSource?
    @State private var showsSettings = false
    @State private var unusedSeconds = 0
    @ObservedObject private var audio = AudioManager.shared
    @Environment(\.scenePhase) private var scenePhase

    init(source: LearningVideoPracticeSource? = nil, onClose: (() -> Void)? = nil,
         onNextVideo: (() -> Void)? = nil, onReturnToLibrary: (() -> Void)? = nil) {
        self.source = source
        self.onClose = onClose
        self.onNextVideo = onNextVideo
        self.onReturnToLibrary = onReturnToLibrary
        let questions = source?.questions ?? LearningVideoPracticePreviewSession.questions
        var initial = LearningVideoPracticePreviewSession(questions: questions)
        if source != nil { initial.start() }
        _session = State(initialValue: initial)
    }

    private var results: [QuizResult] {
        session.practiceQuestions.enumerated().map { index, question in
            let answer = session.answers[index] ?? -1
            return QuizResult(question: question.question,
                userAnswer: question.choices.indices.contains(answer) ? question.choices[answer] : "わからない",
                correctAnswer: question.choices[question.correctAnswerIndex], explanation: question.explanation,
                isCorrect: answer == question.correctAnswerIndex, grantsOtomoExperience: false)
        }
    }

    var body: some View {
        Group {
            switch session.phase {
            case .question: exercise
            case .result: result
            case .videoEnd: videoEnd
            case .nextVideo: nextVideo
            case .replay: replay
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack {
                Text(source == nil ? "確認問題の結果は保存しません" : "\(session.practiceQuestions.count)問解くと成績をこの端末に保存します")
                    .font(.caption2)
                Spacer(minLength: 4)
                if let onClose { Button("閉じる", action: onClose).font(.caption) }
            }
            .foregroundStyle(.secondary).padding(.horizontal, 16).padding(.vertical, 4)
            .background(Color(.systemBackground))
        }
        .questScreen(.videoPractice)
        .onAppear { LearningVideoOrientation.setLandscapeAllowed(false) }
        .fullScreenCover(item: $reviewSource) { review in
            LearningVideoWatchView(request: LearningVideoWatchRequest(items: [review.item],
                startID: review.item.id, isShort: review.item.isShort, entrySource: "video_practice",
                playSource: "practice_review", catalog: review.catalog),
                progress: review.progress, allowsPractice: false)
        }
        .confirmationDialog("確認問題", isPresented: $showsSettings, titleVisibility: .visible) {
            Button(source == nil ? "あとで続ける" : "確認問題をやめる") {
                if source != nil { onClose?() } else { session.phase = .videoEnd }
            }
            Button("最初から解く") { session.start() }
            Button("問題に戻る", role: .cancel) {}
        } message: {
            Text("時間制限なしで解けます。")
        }
    }

    private func submitAnswer(_ answer: Int) {
        guard scenePhase == .active, !showsSettings, session.answer(answer) else { return }
        if let source, let correct = session.completedRoundCorrectCount {
            source.progress.recordPractice(topicID: source.item.topicID, correct: correct,
                                           total: session.practiceQuestions.count)
        }
        guard answer >= 0 else { return }
        if answer == session.question.correctAnswerIndex { audio.playCorrectSound() }
        else { audio.playUnCorrectSound() }
    }

    private var exercise: some View {
        ZStack {
            ReviewGardenBackground(isMotionEnabled: session.selected == nil && !showsSettings)
            ReviewExerciseContent(question: session.question,
                questionIndex: session.position, questionCount: session.queue.count,
                selectedAnswerIndex: session.selected, hasAnswered: session.selected != nil,
                answersDisabled: session.selected != nil || showsSettings || scenePhase != .active,
                showsTimer: false, remainingSeconds: $unusedSeconds,
                monsterName: (source?.item.topicTitle ?? "DNS") + "の確認問題",
                onSettings: { showsSettings = true },
                onAnswer: submitAnswer, onUnknown: { submitAnswer(-1) })
                .id(session.originalIndex)
                .accessibilityHidden(session.selected != nil)
            if let selected = session.selected {
                Color.black.opacity(0.7).ignoresSafeArea()
                if selected == -1 {
                    ReviewUnansweredExplanationView(reason: .unknown, question: session.question,
                        questionIndex: session.position, questionCount: session.queue.count,
                        isLastQuestion: session.isLastQuestion, onContinue: { session.advance() },
                        onReviewVideo: reviewVideo)
                } else {
                    ModalExplanationView(isPresented: .constant(true), selectedAnswerIndex: .constant(selected),
                        showAlert: .constant(false), audioManager: audio,
                        question: session.question.question, userAnswer: session.question.choices[selected],
                        correctAnswer: session.question.choices[session.question.correctAnswerIndex],
                        explanation: session.question.explanation,
                        currentQuizIndex: .constant(session.position), userFlag: .constant(0),
                        pauseTimer: {}, startTimer: {}, reviewQuestionCount: session.queue.count,
                        allowsHidingExplanation: false,
                        continueTitle: session.isLastQuestion ? "結果を見る" : "次の問題へ",
                        onContinue: { session.advance() }, isCorrect: selected == session.question.correctAnswerIndex,
                        onReviewVideo: reviewVideo)
                }
            }
        }
    }

    private var nextRound: ResultBarButton {
        guard let groups = source?.families, groups.allSatisfy({ $0.count > 1 }) else {
            return ResultBarButton(title: "もう一度解く", action: { session.start() })
        }
        return ResultBarButton(title: "もう5問解く") {
            let next = LearningVideoPracticeQuestions.draw(from: groups, excluding: session.practiceQuestions)
            session = LearningVideoPracticePreviewSession(questions: next)
            session.start()
        }
    }

    private var result: some View {
        VStack(spacing: 0) {
            ResultNavigationBar(title: (source?.item.topicTitle ?? "DNS") + "の確認問題・結果", correctCount: session.correctCount,
                totalCount: session.practiceQuestions.count, onBack: returnToVideos)
            ScrollView {
                ResultReportContent(results: results, duration: 0, experience: 0, coins: 0,
                    scoreHeadline: session.correctCount == session.practiceQuestions.count ? "全問正解" : "不正解の問題を見直す",
                    showsRewards: false) { EmptyView() }
            }
        }
        .background(ResultPalette.screen.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ResultActionBar(secondary: source != nil && onReturnToLibrary == nil ? nil : ResultBarButton(
                title: source != nil && onNextVideo == nil ? "動画に戻る" : "次の動画へ",
                action: nextVideoAction),
                primary: session.incorrectIndices.isEmpty
                    ? nextRound
                    : ResultBarButton(title: "不正解の\(session.incorrectIndices.count)問を解き直す", action: { session.retry() }),
                onHome: returnToVideos, homeTitle: "テーマの動画に戻る")
        }
    }

    private var videoEnd: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("DNSのしくみ").font(.title2.bold())
                Image("LearningVideoThumbnail_dns").resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                Label("視聴済み", systemImage: "checkmark.circle.fill").foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 12) {
                    Text("学んだ内容を確認する").font(.title2.bold())
                    Text("DNSの役割や使い方を、3問でおさらいできます。")
                    Button(session.answers.contains(where: { $0 == nil }) && session.answers.contains(where: { $0 != nil })
                           ? "続きから解く" : "確認問題を解く") {
                        if session.answers.contains(where: { $0 == nil }) && session.answers.contains(where: { $0 != nil }) {
                            session.phase = .question
                        } else { session.start() }
                    }
                    .buttonStyle(RecoveryPrimaryButtonStyle(tint: .theme))
                    .accessibilityIdentifier("videoPractice.start")
                }
                Text("次の動画").font(.headline)
                Button { session.phase = .nextVideo } label: {
                    Label("DHCPとNAT", systemImage: "network").frame(maxWidth: .infinity, alignment: .leading)
                }.buttonStyle(RecoveryOutlineButtonStyle(tint: .theme))
                Button("もう一度見る") { session.phase = .replay }
            }.padding(24).frame(maxWidth: 640).frame(maxWidth: .infinity)
        }.background(Color(.systemGroupedBackground).ignoresSafeArea())
    }

    private func reviewVideo() {
        if let source { reviewSource = source } else { session.reviewVideo() }
    }

    private func nextVideoAction() {
        if let onNextVideo { onNextVideo() }
        else if source != nil { onClose?() }
        else { session.phase = .nextVideo }
    }

    private func returnToVideos() {
        if let onReturnToLibrary { onReturnToLibrary() }
        else if source != nil { onClose?() }
        else { session.phase = .videoEnd }
    }

    private var nextVideo: some View {
        VStack(spacing: 24) {
            Image("LearningVideoThumbnail_dhcp_nat").resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 16))
            Text("DHCPとNAT").font(.title2.bold())
            Text("次の動画への移動を確認しました").foregroundStyle(.secondary)
            Button("DNSの確認画面に戻る") { session.phase = .videoEnd }
                .buttonStyle(RecoveryPrimaryButtonStyle(tint: .theme))
        }.padding(24)
    }

    private var replay: some View {
        VStack(spacing: 24) {
            Image("LearningVideoThumbnail_dns").resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 16))
            Text("DNSのしくみ").font(.title2.bold())
            Text("DNSは、ドメイン名に対応するIPアドレスを調べる仕組みです。")
            Text("画面確認用のため、動画は再生しません").font(.footnote).foregroundStyle(.secondary)
            Button(session.isReviewingVideo ? "問題の解説に戻る" : "視聴後の画面に戻る") { session.returnFromVideo() }
                .buttonStyle(RecoveryPrimaryButtonStyle(tint: .theme))
        }.padding(24)
    }
}

#if DEBUG
struct DebugVideoPracticePreviewSettings: View {
    @State private var showsPreview = false
    var body: some View {
        Button { showsPreview = true } label: {
            Label("動画後の確認問題を試す", systemImage: "play.rectangle.on.rectangle")
                .frame(maxWidth: .infinity, alignment: .leading).padding(20)
        }
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        .fullScreenCover(isPresented: $showsPreview) {
            LearningVideoPracticePreview(onClose: { showsPreview = false })
        }
    }
}

/// Opens the actual player, not the static design preview. A short local DNS
/// thumbnail clip drives its normal EOF notification and practice presentation.
struct LearningVideoPracticePlayerPreview: View {
    @StateObject private var progress = LearningVideoProgressStore(accountID: "video-practice-player-preview")
    @State private var request: LearningVideoWatchRequest? = Self.initialRequest()

    var body: some View {
        LearningVideoLibraryView(accountID: "video-practice-player-preview", entrySource: "practice_qa")
            .fullScreenCover(item: $request) { request in
                LearningVideoWatchView(request: request, progress: progress)
            }
    }

    private static func initialRequest() -> LearningVideoWatchRequest {
        let dns = LearningVideoTopic(id: "dns", title: "DNSのしくみ", category: "テクノロジ系",
            main: LearningVideoClip(file: "dns.mp4", title: nil, seconds: 3, access: "free"), shorts: [])
        let next = LearningVideoTopic(id: "dhcp_nat", title: "DHCP・NAT", category: "テクノロジ系",
            main: LearningVideoClip(file: "dhcp_nat.mp4", title: nil, seconds: 3, access: "free"), shorts: [])
        let item = dns.items(shorts: false)[0]
        return LearningVideoWatchRequest(items: [item], startID: item.id, isShort: false,
            entrySource: "practice_qa", playSource: "practice_end_qa",
            catalog: LearningVideoCatalog(exam: "ITパスポート", topics: [dns, next]))
    }
}
#endif
