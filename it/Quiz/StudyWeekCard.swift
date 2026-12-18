import SwiftUI

struct StudyWeekCard: View {
    let exam: AccuracyExam
    let history: LearningHistory
    let now: Date
    let isPremium: Bool
    let onPractice: (AccuracyArea) -> Void
    let onUpgrade: () -> Void
    @State private var previous = false
    @State private var expanded = false

    private func dateLabel(_ date: Date) -> String {
        let c = LearningDates.calendar().dateComponents([.month, .day], from: date)
        return "\(c.month ?? 1)/\(c.day ?? 1)"
    }

    var body: some View {
        let week = StudyWeek(history: history, exam: exam, now: now, previous: previous)
        let activeDays = week.days.filter { $0.count > 0 }.count
        VStack(alignment: .leading, spacing: 14) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { expanded.toggle() }
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("週間レポート", systemImage: "calendar")
                            .font(.headline)
                        Spacer()
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            .foregroundStyle(exam.accent)
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(previous ? "先週" : "今週")は\(activeDays)日学習")
                        Spacer()
                        Text(week.practice.rate.map { "正答率 \(Int(($0 * 100).rounded()))%" } ?? "正答率 —")
                            .foregroundStyle(exam.accent)
                    }.font(.subheadline.bold()).monospacedDigit()
                }.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("study.week.open")
            .accessibilityHint(expanded ? "詳細を閉じる" : "今週と先週の記録を見る")
            if expanded {
                Picker("表示する週", selection: $previous) {
                    Text("今週").tag(false)
                    Text("先週").tag(true)
                }.pickerStyle(.segmented)
                if let start = week.days.first, let end = week.days.last {
                    Text("\(dateLabel(start.date))〜\(dateLabel(end.date))")
                        .font(.subheadline.bold())
                }
                HStack(spacing: 4) {
                    ForEach(Array(week.days.enumerated()), id: \.element.id) { index, day in
                        let studied = day.count > 0
                        VStack(spacing: 6) {
                            Text(["月", "火", "水", "木", "金", "土", "日"][index]).font(.caption)
                            Image(systemName: studied ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(studied ? exam.accent : Color.secondary.opacity(0.35))
                        }
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(dateLabel(day.date))　\(day.count)問")
                    }
                }
                Text("演習で\(week.practice.answers)問中\(week.practice.correct)問正解")
                    .font(.subheadline.bold())
                if let change = week.change {
                    let comparison = previous ? "先々週" : "先週"
                    Text(change == 0 ? "\(comparison)と同じ正答率" :
                            "\(comparison)より\(abs(change))ポイント\(change > 0 ? "上昇" : "低下")")
                        .font(.caption.bold()).foregroundStyle(exam.accent)
                }
                Text("復習で正解した回数　\(week.reviews.correct)回")
                    .font(.subheadline)
                if week.hasPartialHistory {
                    Text("正答率は正誤の記録がある演習だけで計算しています。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let weakest = week.weakest(in: exam) {
                    Divider()
                    if isPremium {
                        Text("分野別の正答率").font(.headline)
                        ForEach(AccuracyArea.allCases) { area in
                            let count = week.counts[exam.key(for: area)] ?? LearningCount()
                            VStack(spacing: 5) {
                                HStack {
                                    Text(area.title)
                                    Spacer()
                                    Text(count.rate.map { "\(Int(($0 * 100).rounded()))%（\(count.answers)問）" } ?? "未回答")
                                }.font(.subheadline)
                                ProgressView(value: count.rate ?? 0).tint(exam.accent)
                            }
                            .accessibilityElement(children: .combine)
                        }
                        Button("\(weakest.title)を5問練習") { onPractice(weakest) }
                            .buttonStyle(AnalysisActionButtonStyle(accent: exam.accent))
                    } else {
                        Button(action: onUpgrade) {
                            Label("分野別の正答率をプレミアムで見る", systemImage: "lock.fill")
                        }.buttonStyle(AnalysisActionButtonStyle(accent: exam.accent, prominent: false))
                    }
                } else if activeDays == 0 {
                    Text("この週の学習記録はまだありません。問題を解くとここに表示されます。")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .learningModeGlassSurface(gradient: exam.learningGradient)
        .onAppear {
            if LearningDates.calendar().component(.weekday, from: now) == 2 { previous = true }
        }
    }
}
