import SwiftUI
import ActivityKit

struct LimeStreakSettingsView: View {
    @ObservedObject private var service = LimeStreakService.shared
    @State private var previewPhase: LimeStreakPhase = .night
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)
    private let previewPhases: [LimeStreakPhase] = [.evening, .night, .urgent, .done]
    private let names = ["お誘い", "心配", "大慌て", "達成"]

    private var presentation: LimeStreakPresentation {
        var value = service.snapshot.presentation(at: Date())
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-LimeStreakPreview") {
            value.count = 7
        }
#endif
        value.phase = previewPhase
        return value
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("ライムと、今日の記録をつなごう")
                    .font(.title3.bold())
                VStack(alignment: .leading, spacing: 12) {
                    Text("表示例").font(.caption).foregroundStyle(.secondary)
                    LimeStreakBanner(presentation: presentation, isPreview: true,
                        previewSeconds: previewPhase == .urgent ? 899 : previewPhase == .evening ? 20400 : 4424)
                        .frame(height: 156)
                        .clipShape(RoundedRectangle(cornerRadius: 25))
                    HStack(spacing: 14) {
                        LimeStreakSmallTile(presentation: presentation)
                            .frame(width: 140, height: 140).clipShape(RoundedRectangle(cornerRadius: 25))
                        VStack(alignment: .leading, spacing: 8) {
                            Text("同じ衣装のまま、表情が変わります。")
                                .font(.subheadline.bold())
                            Text("締切間近は大慌て。達成したら、ライムも大喜び。")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Picker("表示例の状態", selection: $previewPhase) {
                        ForEach(Array(zip(previewPhases, names)), id: \.0) { phase, name in
                            Text(name).tag(phase)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("streak.preview.phase")
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("ライムの衣装").font(.headline)
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(LimeCostume.allCases) { costume in
                            Button {
                                service.selectCostume(costume)
                            } label: {
                                VStack(spacing: 6) {
                                    LimeStreakArt(costume: costume, phase: previewPhase)
                                        .padding(3).aspectRatio(1, contentMode: .fit)
                                        .background(LimeStreakPalette(costume: costume).background, in: RoundedRectangle(cornerRadius: 17))
                                        .overlay(RoundedRectangle(cornerRadius: 17).stroke(
                                            costume == service.snapshot.costume ? Color.accentColor : .clear, lineWidth: 3))
                                    Text(costume.title).font(.caption2).lineLimit(2)
                                }
                                .frame(maxWidth: .infinity, minHeight: 80)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(costume.title)のライム")
                            .accessibilityAddTraits(costume == service.snapshot.costume ? .isSelected : [])
                            .accessibilityIdentifier("streak.costume.\(costume.rawValue)")
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    if #available(iOS 16.1, *) {
                        Toggle("連続記録をロック画面に表示", isOn: Binding(
                            get: { service.isEnabled },
                            set: { enabled in Task { await service.setEnabled(enabled) } }
                        ))
                        .disabled(service.isSaving || service.snapshot.ownerID == nil)
                        .accessibilityIdentifier("streak.liveActivity.enabled")
                        Text("今日のログインがまだの日は、夕方から締切まで表示します。ログインするとお祝いの表示に変わります。")
                            .font(.caption).foregroundStyle(.secondary)
                        if service.isEnabled {
                            Button("いまの記録をロック画面に表示") {
                                Task { await service.showOnLockScreen() }
                            }
                            .buttonStyle(.bordered)
                            .disabled(service.isSaving)
                        }
                    } else {
                        Text("締切までのカウントダウン表示はiOS 16.1以降で利用できます。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if let error = service.lastError {
                        Text(error).font(.caption).foregroundStyle(.secondary)
                        Button("もう一度同期する") { Task { await service.refresh() } }
                    }
                }
                .padding(16)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))

                VStack(alignment: .leading, spacing: 8) {
                    Text("ウィジェットを追加する").font(.headline)
                    if #available(iOS 16.1, *) {
                        Text("ホーム画面を長押ししてウィジェット一覧から「ITクエスト」を選び、「ライムの連続記録」を追加してください。")
                    } else {
                        Text("ウィジェットを追加するにはiOS 16.1以降へアップデートしてください。")
                    }
                    Text("ロック画面にも、時計の下に横長・円形、時計の上に日数の表示を追加できます。")
                    Text("日数はログインボーナスの連続記録と共通です。日付の切り替わりは端末の時間帯に従います。")
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("ライムのウィジェット")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await service.refresh()
#if DEBUG
            await updateIsolatedActivityPreview()
#endif
        }
#if DEBUG
        .onChange(of: previewPhase) { _ in Task { await updateIsolatedActivityPreview() } }
        .onChange(of: service.snapshot.costume) { _ in Task { await updateIsolatedActivityPreview() } }
#endif
    }

#if DEBUG
    /// Explicit offline simulator fixture; never registers tokens or changes a real streak.
    @MainActor private func updateIsolatedActivityPreview() async {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-LimeStreakPreview"),
              arguments.contains("-LimeStreakActivityQA") || arguments.contains("-LimeStreakEndActivityQA"),
              #available(iOS 16.1, *) else { return }
        let existing = Activity<LimeStreakAttributes>.activities.filter { $0.attributes.accountKey == "isolated-streak-preview" }
        if arguments.contains("-LimeStreakEndActivityQA") {
            for activity in existing { await activity.end(using: nil, dismissalPolicy: .immediate) }
            return
        }
        var value = presentation
        value.deadline = Date().addingTimeInterval(previewPhase == .urgent ? 899 : 4424)
        let state = LimeStreakAttributes.ContentState(value)
        do {
            if let activity = existing.first { await activity.update(using: state) }
            else {
                _ = try Activity.request(attributes: LimeStreakAttributes(accountKey: "isolated-streak-preview"),
                    contentState: state, pushType: nil)
            }
        } catch { print("Isolated streak activity preview failed: \(error.localizedDescription)") }
    }
#endif
}
