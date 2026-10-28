import SwiftUI

struct AnalysisCard<Content: View>: View {
    var gradient: LinearGradient = QuizColors.itPassport
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 16, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .learningModeGlassSurface(gradient: gradient)
    }
}

/// One button look for every action on the analysis screen; prominent is reserved for the main action of a card.
struct AnalysisActionButtonStyle: ButtonStyle {
    let accent: Color
    var prominent = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 50)
            // systemBackground keeps contrast against both the light and dark accent colors.
            .foregroundStyle(prominent ? Color(.systemBackground) : accent)
            .background(prominent ? accent : accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct AnalysisChangeChip: View {
    let change: Double
    let days: Int
    let accent: Color

    var body: some View {
        // Match the arrow and zero state to the displayed precision.
        let rounded = (change * 10).rounded() / 10
        Label(rounded == 0 ? "前の\(days)日間と同じ" : String(format: "前の%d日間より %+.1fpt", days, rounded),
              systemImage: rounded > 0 ? "arrow.up.right" : rounded < 0 ? "arrow.down.right" : "arrow.right")
            .font(.caption.weight(.bold))
            .foregroundStyle(rounded > 0 ? accent : Color.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background((rounded > 0 ? accent : Color.secondary).opacity(0.1), in: Capsule())
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension LearningHistory {
    /// Monday through today, matching the weekly goal.
    func thisWeek(exam: AccuracyExam, now: Date, calendar: Calendar = LearningDates.calendar()) -> [LearningDay] {
        let start = LearningDates.weekStart(now, calendar: calendar)
        let count = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: now)).day! + 1
        return activity(exam: exam, dates: LearningDates.days(ending: now, count: count, calendar: calendar), calendar: calendar)
    }
}

/// The first thing on the screen: the latest accuracy plus this week's momentum.
struct AnalysisHeroCard: View {
    let exam: AccuracyExam
    let history: LearningHistory
    let now: Date
    var showsReviews = false
    var pendingReviews: Int? = nil
    @State private var shownRate = 0.0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var weekCount: LearningCount { history.overallCount(exam: exam, period: .week, now: now) }
    private var usesWeek: Bool { weekCount.answers > 0 }
    private var count: LearningCount { usesWeek ? weekCount : history.overallCount(exam: exam, period: .all, now: now) }
    private var change: Double? { usesWeek ? history.change(exam: exam, period: .week, now: now) : nil }
    private var weekAnswers: Int { history.thisWeek(exam: exam, now: now).reduce(0) { $0 + $1.count } }
    private var streak: Int { history.streak(exam: exam, now: now) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 18) {
                if !dynamicTypeSize.isAccessibilitySize { ring }
                VStack(alignment: .leading, spacing: 4) {
                    Text(usesWeek ? "直近7日の正答率" : "累計の正答率")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    if let rate = count.rate {
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text("\(Int((rate * 100).rounded()))")
                                .font(.system(size: 46, weight: .bold, design: .rounded))
                                .monospacedDigit()
                            Text("%").font(.title3.weight(.bold))
                        }
                        .foregroundStyle(exam.accent)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        Text("\(count.answers.formatted())問中\(count.correct.formatted())問正解")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("問題を解くと記録されます")
                            .font(.headline)
                            .foregroundStyle(exam.accent)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("\(exam.title)の演習に挑戦して、正答率を確認しましょう。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("analysis.recentAccuracy")
                Spacer(minLength: 0)
            }

            if let change {
                AnalysisChangeChip(change: change, days: 7, accent: exam.accent)
                    .accessibilityIdentifier("analysis.weeklyChange")
            }

            let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                AnalysisStatTile(symbol: "pencil.line", value: weekAnswers.formatted(), unit: "問", title: "今週の回答", accent: exam.accent)
                AnalysisStatTile(symbol: "flame.fill", value: "\(streak)", unit: "日", title: "連続学習", accent: exam.accent)
                if showsReviews {
                    AnalysisStatTile(symbol: "arrow.counterclockwise", value: pendingReviews.map(String.init) ?? "—",
                                     unit: "問", title: "復習待ち", accent: exam.accent)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .learningModeGlassSurface(gradient: exam.learningGradient)
        .onAppear(perform: animateRing)
        .onChange(of: count.rate) { _ in animateRing() }
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(exam.accent.opacity(0.12), lineWidth: 10)
            Circle()
                .trim(from: 0, to: shownRate)
                .stroke(exam.accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: usesWeek ? "calendar" : "chart.xyaxis.line")
                .font(.title3.weight(.semibold))
                .foregroundStyle(exam.accent)
        }
        .frame(width: 88, height: 88)
        .accessibilityHidden(true)
    }

    private func animateRing() {
        let rate = count.rate ?? 0
        if reduceMotion { shownRate = rate } else { withAnimation(.easeOut(duration: 0.8)) { shownRate = rate } }
    }
}

private struct AnalysisStatTile: View {
    let symbol: String
    let value: String
    let unit: String
    let title: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol)
                .font(.caption.weight(.bold))
                .foregroundStyle(accent)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value).font(.system(size: 22, weight: .bold, design: .rounded)).monospacedDigit()
                Text(unit).font(.caption2.weight(.semibold))
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) \(value)\(unit)")
    }
}

struct AnalysisInsightPreviewCard: View {
    let exam: AccuracyExam
    let recommendation: LearningRecommendation
    let source: String
    let onUpgrade: () -> Void

    private var headline: String {
        switch recommendation.reason {
        case .unexplored: return "まだ解いていない分野に挑戦しよう"
        case .sampling: return "もう少し解いて、分析を充実させよう"
        case .weakness: return "次に伸ばしたい分野"
        case .balanced: return "バランスよく学べています"
        }
    }

    private var detail: String {
        switch recommendation.reason {
        case .unexplored: return "この分野はまだ未回答。問題を解くと、正答率がここに表示されます。"
        case .sampling: return "この分野はまだ回答が少なめ。得意・苦手を見つけるために、まずは10問を目指しましょう。"
        case .weakness: return "ほかの分野より正答率が低め。この分野から取り組んでみましょう。"
        case .balanced: return "分野ごとの正答率に大きな差はありません。次はこの分野で理解を深めましょう。"
        }
    }

    var body: some View {
        AnalysisCard(gradient: exam.learningGradient) {
            HStack(alignment: .top, spacing: 8) {
                Label("あなたの分析", systemImage: "sparkles")
                    .font(.headline)
                Spacer(minLength: 0)
                Text("一部公開")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(exam.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(exam.accent.opacity(0.1), in: Capsule())
                    .fixedSize()
            }

            VStack(alignment: .leading, spacing: 12) {
                Text(source).font(.caption).foregroundStyle(.secondary)
                Text(headline)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Label(recommendation.area.title, systemImage: recommendation.area.symbol)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(exam.accent)
                    .fixedSize(horizontal: false, vertical: true)

                if let rate = recommendation.count.rate {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(Int((rate * 100).rounded()))%")
                            .font(.system(.title, design: .rounded).weight(.bold))
                            .foregroundStyle(exam.accent)
                        Text("正答率 · \(recommendation.count.answers)問回答")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("正答率\(Int((rate * 100).rounded()))パーセント、\(recommendation.count.answers)問回答")
                    .accessibilityIdentifier("analysis.previewAccuracy")
                    ProgressView(value: rate)
                        .tint(exam.accent)
                        .accessibilityHidden(true)
                }

                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityIdentifier("analysis.insightPreview")

            Divider()

            // Show the shape of the remaining analysis without inventing scores.
            VStack(spacing: 10) {
                ForEach(AccuracyArea.allCases.filter { $0 != recommendation.area }) { area in
                    HStack {
                        Label(area.title, systemImage: area.symbol)
                        Spacer(minLength: 8)
                        Image(systemName: "lock.fill")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .mask(LinearGradient(colors: [.black, .black.opacity(0.2)], startPoint: .top, endPoint: .bottom))
            .accessibilityHidden(true)

            Label("全分野の比較・おすすめ演習", systemImage: "lock.fill")
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onUpgrade) {
                Text("プレミアムで分析の続きを見る")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(AnalysisActionButtonStyle(accent: exam.accent))
            .accessibilityHint("プレミアムプランの案内を開きます")
            .accessibilityIdentifier("analysis.upgrade")
        }
    }
}

struct AnalysisRecommendationCard: View {
    let recommendation: LearningRecommendation
    let source: String
    let accent: Color
    let gradient: LinearGradient
    let action: () -> Void

    private var headline: String {
        switch recommendation.reason {
        case .unexplored: return "\(recommendation.area.title)をはじめよう"
        case .sampling: return "\(recommendation.area.title)をもう少し"
        case .weakness: return "\(recommendation.area.title)を重点的に"
        case .balanced: return "バランスよく学べています"
        }
    }
    private var detail: String {
        switch recommendation.reason {
        case .unexplored: return "この分野はまだ未回答。まずは5問に挑戦して、理解度を確かめましょう。"
        case .sampling: return "現在\(recommendation.count.answers)問回答。得意・苦手を見つけるために、もう少し解いてみましょう。"
        case .weakness: return "正答率\(Int((recommendation.count.rate ?? 0) * 100))%・\(recommendation.count.answers)問回答。ほかの分野より正答率が低めなので、優先して取り組みましょう。"
        case .balanced: return "各分野に大きな偏りはありません。次の5問で理解を深めましょう。"
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: recommendation.area.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 44, height: 44)
                    .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Label("今日の一手", systemImage: "sparkles")
                        .font(.caption.weight(.bold)).foregroundStyle(accent)
                    Text(headline).font(.title3.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                }
            }
            Text(detail).font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: action) {
                HStack {
                    Image(systemName: "play.fill")
                    Text("\(recommendation.area.title)を5問解く")
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold))
                }
            }
            .buttonStyle(AnalysisActionButtonStyle(accent: accent))
            .accessibilityIdentifier("analysis.recommendedPractice")
            Text(source).font(.caption2).foregroundStyle(.secondary)
        }
        .padding(20)
        .learningModeGlassSurface(gradient: gradient)
    }
}

struct AnalysisWeekCard: View {
    let exam: AccuracyExam
    let history: LearningHistory
    let now: Date
    @AppStorage private var weeklyGoal: Int
    private let calendar = LearningDates.calendar()

    init(exam: AccuracyExam, history: LearningHistory, userID: String, now: Date) {
        self.exam = exam
        self.history = history
        self.now = now
        _weeklyGoal = AppStorage(wrappedValue: 50, "analysis.weeklyGoal.\(userID).\(exam.rawValue)")
    }
    private var days: [LearningDay] { history.thisWeek(exam: exam, now: now, calendar: calendar) }
    private var answers: Int { days.reduce(0) { $0 + $1.count } }
    private var goal: Int { max(1, weeklyGoal) }

    var body: some View {
        AnalysisCard(gradient: exam.learningGradient) {
            HStack {
                Text("今週の目標").font(.headline)
                Spacer(minLength: 8)
                Menu {
                    ForEach([25, 50, 100, 200], id: \.self) { target in
                        Button {
                            weeklyGoal = target
                        } label: {
                            if weeklyGoal == target { Label("週\(target)問", systemImage: "checkmark") }
                            else { Text("週\(target)問") }
                        }
                    }
                } label: {
                    Label("週\(goal)問", systemImage: "pencil")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(exam.accent.opacity(0.1), in: Capsule())
                }
                .accessibilityLabel("週間目標を変更、現在\(goal)問")
                .accessibilityIdentifier("analysis.weeklyGoal")
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(answers.formatted())
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(exam.accent)
                Text("/ \(goal)問").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Label(answers >= goal ? "達成！" : "あと\(goal - answers)問",
                      systemImage: answers >= goal ? "checkmark.seal.fill" : "flag.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(answers >= goal ? exam.accent : Color.primary)
            }
            .accessibilityElement(children: .combine)
            ProgressView(value: Double(min(answers, goal)), total: Double(goal)).tint(exam.accent)
                .accessibilityLabel("週間目標").accessibilityValue("\(goal)問中\(answers)問")
            weekDots
        }
    }

    private var weekDots: some View {
        HStack(spacing: 0) {
            ForEach(Array(["月", "火", "水", "木", "金", "土", "日"].enumerated()), id: \.offset) { index, label in
                let day = index < days.count ? days[index] : nil
                let isToday = index == days.count - 1
                VStack(spacing: 6) {
                    Text(label).font(.caption2).foregroundStyle(.secondary)
                    ZStack {
                        Circle().fill((day?.count ?? 0) > 0 ? exam.accent : exam.accent.opacity(0.08))
                        if (day?.count ?? 0) > 0 {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundStyle(Color(.systemBackground))
                        }
                    }
                    .frame(width: 26, height: 26)
                    .overlay(Circle().strokeBorder(isToday ? exam.accent : .clear, lineWidth: 2).padding(-3))
                    .opacity(day == nil ? 0.4 : 1)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("今週学習した日 \(days.filter { $0.count > 0 }.count)日")
    }
}

private struct AnalysisMetric: View {
    let value: String
    let unit: String
    let title: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
                Text(unit).font(.caption)
            }
            .foregroundStyle(accent)
            .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct AnalysisReviewCard: View {
    let pendingCount: Int?
    let correctCount: Int
    let failed: Bool
    let accent: Color
    let gradient: LinearGradient
    let onReview: () -> Void
    let onRetry: () -> Void

    var body: some View {
        AnalysisCard(gradient: gradient) {
            Label("復習の成果", systemImage: "arrow.counterclockwise.circle.fill")
                .font(.headline)
            HStack(spacing: 24) {
                AnalysisMetric(value: pendingCount.map(String.init) ?? "—", unit: "問", title: "復習待ち", accent: accent)
                AnalysisMetric(value: "\(correctCount)", unit: "問", title: "復習で正解（累計）", accent: accent)
            }
            if failed {
                Text("復習対象を読み込めませんでした。")
                    .font(.subheadline).foregroundStyle(.secondary)
                Button("再読み込み", action: onRetry)
                    .buttonStyle(AnalysisActionButtonStyle(accent: accent, prominent: false))
            } else if let pendingCount {
                if pendingCount > 0 {
                    Button(action: onReview) {
                        Label("復習を\(min(5, pendingCount))問解く", systemImage: "play.fill")
                    }
                    .buttonStyle(AnalysisActionButtonStyle(accent: accent, prominent: false))
                    .accessibilityIdentifier("analysis.reviewPractice")
                } else {
                    Label("復習待ちの問題はありません", systemImage: "checkmark.circle")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            } else {
                SlimeInlineLoadingView(message: "復習対象を確認中")
            }
        }
    }
}

struct AnalysisActivityCard: View {
    let exam: AccuracyExam
    let history: LearningHistory
    let now: Date
    @State private var monthOffset = 0
    @State private var selectedDate: Date?
    private let calendar = LearningDates.calendar()

    private var month: Date { calendar.date(byAdding: .month, value: monthOffset, to: now)! }
    private var monthStart: Date { calendar.date(from: calendar.dateComponents([.year, .month], from: month))! }
    private var monthDays: [LearningDay] {
        let range = calendar.range(of: .day, in: .month, for: month)!
        let dates = range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: monthStart) }
        return history.activity(exam: exam, dates: dates, calendar: calendar)
    }
    private var offset: Int { (calendar.component(.weekday, from: monthStart) + 5) % 7 }
    private var visibleDays: [LearningDay] { monthDays.filter { $0.date <= now } }
    private var selected: LearningDay? { monthDays.first { $0.date == selectedDate } }

    var body: some View {
        AnalysisCard(gradient: exam.learningGradient) {
            HStack {
                Button { changeMonth(-1) } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }
                .accessibilityLabel("前の月").accessibilityIdentifier("analysis.previousMonth")
                Spacer()
                Text(month, format: .dateTime.year().month(.wide)).font(.headline)
                Spacer()
                Button { changeMonth(1) } label: {
                    Image(systemName: "chevron.right").frame(width: 44, height: 44)
                }
                .disabled(monthOffset >= 0)
                .accessibilityLabel("次の月").accessibilityIdentifier("analysis.nextMonth")
            }
            HStack(spacing: 24) {
                AnalysisMetric(value: visibleDays.reduce(0) { $0 + $1.count }.formatted(), unit: "問", title: "この月の回答", accent: exam.accent)
                AnalysisMetric(value: "\(visibleDays.filter { $0.count > 0 }.count)", unit: "日", title: "学習した日", accent: exam.accent)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 6) {
                ForEach(["月", "火", "水", "木", "金", "土", "日"], id: \.self) { day in
                    Text(day).font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
                ForEach(0..<offset, id: \.self) { _ in Color.clear.frame(height: 36).accessibilityHidden(true) }
                ForEach(monthDays) { day in
                    Button { selectedDate = day.date } label: {
                        Text("\(calendar.component(.day, from: day.date))")
                            .font(.caption.weight(day.count > 0 ? .bold : .regular))
                            .frame(maxWidth: .infinity).frame(minHeight: 36)
                            .foregroundStyle(day.count >= 20 ? Color(.systemBackground) : day.count > 0 ? exam.accent : Color.secondary)
                            .background(cellColor(day.count), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(selectedDate == day.date ? exam.accent : .clear, lineWidth: 2))
                            .opacity(day.date > now ? 0.3 : 1)
                    }
                    .buttonStyle(.plain).disabled(day.date > now)
                    .accessibilityLabel("\(day.date.formatted(.dateTime.month().day()))、\(day.count)問回答")
                }
            }
            HStack {
                if let selected {
                    Text("\(selected.date.formatted(.dateTime.month().day()))：\(selected.count)問回答")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(exam.accent)
                } else {
                    Text("日付をタップで回答数を表示")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                legend
            }
        }
    }

    private var legend: some View {
        HStack(spacing: 3) {
            Text("少").font(.caption2).foregroundStyle(.secondary)
            ForEach([0, 1, 10, 20], id: \.self) { count in
                RoundedRectangle(cornerRadius: 3).fill(cellColor(count)).frame(width: 12, height: 12)
            }
            Text("多").font(.caption2).foregroundStyle(.secondary)
        }
        .accessibilityHidden(true)
    }

    private func cellColor(_ count: Int) -> Color {
        switch count {
        case 0: return Color(.tertiarySystemGroupedBackground)
        case 1..<10: return exam.accent.opacity(0.15)
        case 10..<20: return exam.accent.opacity(0.35)
        default: return exam.accent
        }
    }

    private func changeMonth(_ value: Int) {
        monthOffset = min(0, monthOffset + value)
        selectedDate = nil
    }
}

enum AnalysisSection: String, CaseIterable, Identifiable {
    case overview, areas, records
    var id: String { rawValue }
    var title: String {
        switch self {
        case .overview: return "概要"
        case .areas: return "分野"
        case .records: return "記録"
        }
    }
    var symbol: String {
        switch self {
        case .overview: return "square.grid.2x2.fill"
        case .areas: return "chart.pie.fill"
        case .records: return "calendar"
        }
    }
}

struct AnalysisSectionBar: View {
    @Binding var selection: AnalysisSection
    let accent: Color
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AnalysisSection.allCases) { section in
                let isSelected = selection == section
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { selection = section }
                } label: {
                    Label(section.title, systemImage: section.symbol)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .foregroundStyle(isSelected ? Color(.systemBackground) : Color.secondary)
                        .background {
                            if isSelected {
                                Capsule().fill(accent).matchedGeometryEffect(id: "section", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                .accessibilityIdentifier("analysis.section.\(section.rawValue)")
            }
        }
        .padding(4)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.5), lineWidth: 1))
    }
}

/// Collects the counting rules that used to sit under each card.
struct AnalysisNotesCard: View {
    let isPremium: Bool
    @State private var isExpanded = false

    private var notes: [String] {
        var notes = [
            "正答率は演習の正解数 ÷ 回答数です。復習の回答は含みません。",
            "直近7日の正答率は日付付きで記録された回答が対象です。記録がないときは累計を表示します。",
            "前の期間との比較は、両期間の記録が揃い、それぞれ10問以上になると表示します。",
            "今週の回答・連続学習・学習カレンダーは、演習と復習の両方を数えます。"
        ]
        if isPremium {
            notes += [
                "期間別の正答率は、この機能の追加後に記録された回答が対象です。以前の成績は「累計」で確認できます。",
                "復習で正解した数は累計で、同じ問題の解き直しも含みます。"
            ]
        }
        return notes
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(notes, id: \.self) { note in
                    HStack(alignment: .top, spacing: 6) {
                        Text("・")
                        Text(note).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.top, 10)
        } label: {
            Label("集計について", systemImage: "info.circle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityIdentifier("analysis.notes")
    }
}
