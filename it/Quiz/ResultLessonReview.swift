import SwiftUI

/// 復習データのIDは保存用に変わるので、出題元・問題文・全選択肢・正答で照合する。
/// 誤った選択肢や解説に出てきた語だけでは動画を勧めない。
enum ResultLessonIndex {
    struct Match: Equatable, Sendable {
        let topicID: String
        let prompt: String
        var exam: LearningVideoExam { LearningVideoExam(identifier: topicID) }
    }

    // 動画の確認問題に含まれない通常問題のうち、対応を確認したもの。
    private static let extraTopics = [
        "it.65ca88d49ade526fca0bf094": "dns",
        "it.fc2f75a99a7d579af042876a": "dhcp_nat",
        "it.cfbb2793aa67ba5ca8cb07f1": "dhcp_nat",
        "it.a11815ca2de01cbe94a26800": "subnet",
        "it.2a26fec54992f8ce645f9013": "signature",
        "it.d82e979ddb1f554dcbf2d769": "backup",
        "it.4f35ce678ea50d5a2317d4c7": "backup",
        "it.ffd3e34758f426be6c972e05": "backup",
        "it.6a3020b4a0c18e6d3b48bbd8": "malware",
        "it.a189bedcaa5ae302a6f862da": "malware",
        "it.ea7bb2590cc7a08d0dc913e1": "malware",
        "it.df8dd441725194f3ca6af46a": "auth",
        "it.9b42391afab25f602b715554": "breakeven",
        "it.c3024902570d6e8df001e717": "https",
        "it.aab535158107fb9e196584fd": "https",
        "it.2d3381f5f11cf8dd9faa246e": "https",
        "it.6922f57fe56c1fc9f1436105": "https",
        "it.06386ab8facdf456ecac3310": "sla",
        "it.e50fdb873e630e1b6ef1f38d": "sla",
        "it.c609bcb17506c786af4c04d5": "wbs",
        "fe.legacy.basic.033": "fe_list",
        "fe.legacy.basic.012": "fe_devmodel"
    ]

    private static let videoExams: [String: LearningVideoExam] = [
        "it": .itPassport, "info": .basicInfo, "applied": .appliedInfo
    ]

    private static let topicsByQuestion: [String: Set<String>] = {
        var index = [String: Set<String>]()
        func include(_ question: QuizQuestion, topicID: String) {
            guard question.hasValidAnswer else { return }
            index[ReviewQuestionRevisionIndex.rawKey(question), default: []].insert(topicID)
        }
        for topicID in LearningVideoPracticeQuestions.questionIDs.keys {
            for question in LearningVideoPracticeQuestions.families(for: topicID).joined() {
                include(question, topicID: topicID)
            }
        }
        for question in ITPassportQuestionBank.all + FundamentalQuestionBank.all {
            guard let id = question.id, let topicID = extraTopics[id] else { continue }
            include(question, topicID: topicID)
        }
        return index
    }()

    static func matches(_ questions: [QuizQuestion], sourceLevel: String?) async -> [Match] {
        var seen = Set<String>()
        var matches = [Match]()
        for question in questions {
            if Task.isCancelled { return [] }
            guard question.hasValidAnswer,
                  let source = sourceLevel ?? question.sourceQuizLevel,
                  let exam = ReviewQuestionRevisionIndex.exam(for: source),
                  let videoExam = videoExams[exam],
                  question.sourceQuizLevel.map({ ReviewQuestionRevisionIndex.exam(for: $0) == exam }) ?? true,
                  let topics = topicsByQuestion[ReviewQuestionRevisionIndex.rawKey(question)] else { continue }
            let scoped = topics.filter { LearningVideoExam(identifier: $0) == videoExam }
            guard scoped.count == 1, let topicID = scoped.first, seen.insert(topicID).inserted else { continue }
            matches.append(Match(topicID: topicID, prompt: question.question))
        }
        return matches
    }
}

/// 動画と確認問題は既存の視聴記録を使い、元の演習結果や復習枠は変更しない。
struct ResultLessonReview: View {
    let questions: [QuizQuestion]
    let accountID: String
    var sourceLevel: String? = nil
    var results: [QuizResult] = []
    var onPresentationChange: ((Bool) -> Void)? = nil

    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var connectivity: ConnectivityMonitor
    @StateObject private var itLibrary = LearningVideoLibrary()
    @StateObject private var feLibrary = LearningVideoLibrary()
    @StateObject private var apLibrary = LearningVideoLibrary()
    @State private var matches: [ResultLessonIndex.Match] = []
    @State private var selectedID: String?
    @State private var isExpanded = false
    @State private var destination: Destination?
    @State private var scores: [String: LearningVideoPracticeScore] = [:]

    private enum Destination: Identifiable {
        case watch(LearningVideoWatchRequest, LearningVideoProgressStore)
        case practice(LearningVideoPracticeSource)

        var id: String {
            switch self {
            case .watch(let request, _): return request.id.uuidString
            case .practice(let source): return source.id
            }
        }
    }

    private struct Lesson {
        let prompt: String
        let topic: LearningVideoTopic
        let short: LearningVideoItem
        let main: LearningVideoItem
    }

    private var entrySource: String { sourceLevel == nil ? "weakness_mistake" : "quiz_mistake" }
    private var accent: Color { ResultPalette.dynamic("106C5D", "74E1C6") }

    private var lessons: [Lesson] {
        matches.compactMap { match in
            let library: LearningVideoLibrary
            switch match.exam {
            case .itPassport: library = itLibrary
            case .basicInfo: library = feLibrary
            case .appliedInfo: library = apLibrary
            // ITストラテジストの通常問題には照合用のIDがなく、ここでは勧めない。
            case .strategy: return nil
            }
            guard let topic = library.catalog?.topics.first(where: { $0.id == match.topicID }),
                  let short = topic.items(shorts: true).first(where: \.isFree),
                  let main = topic.items(shorts: false).first else { return nil }
            return Lesson(prompt: match.prompt, topic: topic, short: short, main: main)
        }
    }

    var body: some View {
        let available = lessons
        let index = available.firstIndex { $0.topic.id == selectedID } ?? 0
        VStack(spacing: 0) {
            if available.indices.contains(index) {
                card(available[index], index: index, available: available)
            }
        }
        .task(id: questions) {
            let found = await ResultLessonIndex.matches(questions, sourceLevel: sourceLevel)
            guard !Task.isCancelled else { return }
            matches = found
        }
        .task(id: matches.contains { $0.exam == .itPassport } && connectivity.isConnected) {
            if matches.contains(where: { $0.exam == .itPassport }), connectivity.isConnected, itLibrary.catalog == nil {
                await itLibrary.load(exam: .itPassport)
            }
        }
        .task(id: matches.contains { $0.exam == .basicInfo } && connectivity.isConnected) {
            if matches.contains(where: { $0.exam == .basicInfo }), connectivity.isConnected, feLibrary.catalog == nil {
                await feLibrary.load(exam: .basicInfo)
            }
        }
        .task(id: matches.contains { $0.exam == .appliedInfo } && connectivity.isConnected) {
            if matches.contains(where: { $0.exam == .appliedInfo }), connectivity.isConnected, apLibrary.catalog == nil {
                await apLibrary.load(exam: .appliedInfo)
            }
        }
        .fullScreenCover(item: $destination, onDismiss: {
            onPresentationChange?(false)
            scores = LearningVideoProgressStore(accountID: accountID).practiceScores
        }) { target in
            switch target {
            case .watch(let request, let progress):
                LearningVideoWatchView(request: request, progress: progress)
            case .practice(let source):
                LearningVideoPracticePreview(source: source, onClose: { destination = nil })
            }
        }
    }

    private func card(_ lesson: Lesson, index: Int, available: [Lesson]) -> some View {
        // 復習一覧では従来どおり開いておき、結果画面では解答一覧を優先する。
        let isResult = sourceLevel != nil
        let showsDetails = !isResult || isExpanded
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if isResult {
                    Button {
                        isExpanded.toggle()
                    } label: {
                        let topic = available.count == 1 ? lesson.topic.title : "\(available.count)テーマ"
                        ResultActionLabel(
                            icon: "play.circle.fill", iconColor: accent,
                            title: "間違えたところを動画で学ぶ",
                            detail: isExpanded ? nil : Text(topic).foregroundColor(.secondary),
                            chevron: isExpanded ? "chevron.up" : "chevron.down"
                        )
                        .foregroundStyle(accent)
                    }
                    .accessibilityValue(isExpanded ? "展開中" : "折りたたみ中")
                    .accessibilityIdentifier("mistakeLesson.toggle")
                } else {
                    Label("動画で解き直す", systemImage: "play.rectangle.fill")
                        .font(.headline).foregroundStyle(accent).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 4)
                }
                if showsDetails, available.count > 1 {
                    Button {
                        selectedID = available[(index + 1) % available.count].topic.id
                    } label: {
                        HStack(spacing: 6) {
                            Text("\(index + 1) / \(available.count)").monospacedDigit()
                            Image(systemName: "chevron.right")
                        }
                        .font(.subheadline.bold()).frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("次のテーマ")
                    .accessibilityValue("\(available.count)件中\(index + 1)件目")
                    .accessibilityIdentifier("mistakeLesson.next")
                    .padding(.trailing, isResult ? 14 : 0)
                }
            }
            if showsDetails {
                details(lesson)
                    .padding(.horizontal, isResult ? 16 : 0)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, isResult ? 0 : 16)
        .padding(.top, isResult ? 0 : 16)
        .padding(.bottom, showsDetails ? 16 : 0)
        .background(ResultPalette.card, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mistakeLesson." + lesson.topic.id)
    }

    @ViewBuilder
    private func details(_ lesson: Lesson) -> some View {
        Text(lesson.prompt)
            .font(.subheadline.weight(.semibold)).foregroundStyle(ResultPalette.primaryText)
            .lineLimit(3).fixedSize(horizontal: false, vertical: true)
        if let result = results.first(where: { !$0.isCorrect && $0.question == lesson.prompt }) {
            VStack(alignment: .leading, spacing: 4) {
                Text("あなたの回答　\(result.userAnswer)").foregroundStyle(.secondary)
                Text("正解　\(result.correctAnswer)").foregroundStyle(ResultPalette.correctText)
            }
            .font(.footnote).fixedSize(horizontal: false, vertical: true)
        }
        Button { play(lesson.short) } label: {
            HStack(spacing: 12) {
                thumbnail(lesson.short)
                VStack(alignment: .leading, spacing: 5) {
                    Text(lesson.topic.title).font(.headline).foregroundStyle(ResultPalette.primaryText)
                    Text(lesson.short.title).font(.caption).foregroundStyle(.secondary)
                    Text("無料ショートを見る　\(lesson.short.clip.durationLabel)")
                        .font(.footnote.bold()).foregroundStyle(accent)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .disabled(!connectivity.isConnected)
        .accessibilityIdentifier("mistakeLesson.short." + lesson.topic.id)
        if !connectivity.isConnected {
            Text("動画の再生には通信が必要です").font(.caption).foregroundStyle(.secondary)
        }
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { actions(lesson) }.fixedSize(horizontal: true, vertical: false)
            VStack(spacing: 6) { actions(lesson) }
        }
        .frame(maxWidth: .infinity)
        if let score = scores[lesson.topic.id] {
            Text("前回の確認問題は\(score.total)問中\(score.correct)問正解")
                .font(.footnote.weight(.medium)).foregroundStyle(accent)
        }
    }

    @ViewBuilder
    private func actions(_ lesson: Lesson) -> some View {
        let preview = !lesson.main.isFree && !appState.isSubscribed
        Button { play(lesson.main) } label: {
            Text(preview ? (lesson.main.freePreview == nil ? "プレミアムで本編を見る" : "本編の冒頭を見る") : "本編を見る")
                .font(.subheadline.bold()).foregroundStyle(accent)
                .padding(.horizontal, 10).frame(minHeight: 44).contentShape(Rectangle())
        }
        .disabled(!connectivity.isConnected)
        .accessibilityIdentifier("mistakeLesson.main." + lesson.topic.id)
        let count = LearningVideoPracticeQuestions.questionCount(for: lesson.topic.id)
        if count > 0 {
            Button { practice(lesson.short) } label: {
                Text("確認問題を\(count)問解く")
                    .font(.subheadline.bold()).foregroundStyle(.white)
                    .padding(.horizontal, 14).frame(minHeight: 44)
                    .background(Color(hex: "106C5D"), in: RoundedRectangle(cornerRadius: 12))
            }
            .accessibilityIdentifier("mistakeLesson.practice." + lesson.topic.id)
        }
    }

    private func thumbnail(_ item: LearningVideoItem) -> some View {
        ZStack {
            Color.black
            if let image = UIImage(named: "LearningVideoThumbnail_" + String(item.id.dropLast(4))) {
                Image(uiImage: image).resizable().scaledToFit()
            }
            Image(systemName: "play.fill").foregroundStyle(.white).padding(9)
                .background(.black.opacity(0.55), in: Circle())
        }
        .frame(width: 57, height: 100).clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
    }

    private func play(_ item: LearningVideoItem) {
        guard destination == nil, connectivity.isConnected else { return }
        let request = LearningVideoWatchRequest(items: [item], startID: item.id, isShort: item.isShort,
            entrySource: entrySource, playSource: "mistake_review")
        onPresentationChange?(true)
        destination = .watch(request, LearningVideoProgressStore(accountID: accountID))
    }

    private func practice(_ item: LearningVideoItem) {
        guard destination == nil else { return }
        let families = LearningVideoPracticeQuestions.families(for: item.topicID)
        let round = LearningVideoPracticeQuestions.draw(from: families)
        guard !round.isEmpty, round.allSatisfy(\.hasValidAnswer) else { return }
        LearningVideoAnalytics.log("learning_video_practice_open", ["entry_source": entrySource, "topic_id": item.topicID])
        onPresentationChange?(true)
        destination = .practice(LearningVideoPracticeSource(item: item, catalog: nil,
            progress: LearningVideoProgressStore(accountID: accountID), families: families, questions: round))
    }
}
