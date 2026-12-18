import SwiftUI
import WidgetKit
import ActivityKit
import AppIntents
import OSLog

private struct LimeEntry: TimelineEntry {
    let date: Date
    var snapshot: LimeStreakSnapshot
    var presentation: LimeStreakPresentation { snapshot.presentation(at: date) }
}

private enum LimeTimeline {
    static var placeholder: LimeEntry {
        .init(date: Date(), snapshot: .init(ownerID: "preview", count: 7,
              lastClaimAt: Calendar.current.date(byAdding: .day, value: -1, to: Date()),
              costume: .wizard, updatedAt: Date()))
    }

    static func make(costume: LimeCostume? = nil) -> Timeline<LimeEntry> {
        var snapshot = LimeStreakStorage.load()
        if let costume { snapshot.costume = costume }
#if DEBUG
        Logger(subsystem: "itquest.streak.widget", category: "timeline").notice("Resolved artwork: \(snapshot.costume.rawValue, privacy: .public)")
#endif
        let dates = snapshot.timelineDates(from: Date())
        return Timeline(entries: dates.map { .init(date: $0, snapshot: snapshot) },
                        policy: .after(dates.last ?? Date().addingTimeInterval(3600)))
    }
}

private struct LimeProvider: TimelineProvider {
    func placeholder(in context: Context) -> LimeEntry { LimeTimeline.placeholder }
    func getSnapshot(in context: Context, completion: @escaping (LimeEntry) -> Void) {
        completion(context.isPreview ? LimeTimeline.placeholder : .init(date: Date(), snapshot: LimeStreakStorage.load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LimeEntry>) -> Void) {
        completion(LimeTimeline.make())
    }
}

@available(iOS 17.0, *)
struct LimeCostumeOptions: DynamicOptionsProvider {
    func results() async throws -> IntentItemCollection<String> {
        let items = [IntentItem("appDefault", title: "アプリの設定を使う")] + LimeCostume.allCases.map {
            IntentItem($0.rawValue, title: LocalizedStringResource(stringLiteral: $0.title))
        }
        return IntentItemCollection(sections: [IntentItemSection(items: items)])
    }
}

@available(iOS 17.0, *)
struct LimeWidgetConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "ライムの連続記録"
    static var description = IntentDescription("選んだ衣装のライムが、時間帯や記録に合わせて表情を変えます。")
    // Stable string IDs also resolve on runtimes that drop custom AppEnum parameters.
    @Parameter(title: "ライムの衣装", optionsProvider: LimeCostumeOptions())
    var costume: String?

    var selectedCostume: LimeCostume? {
        guard let costume else { return nil }
        return LimeCostume(rawValue: costume)
    }
}

@available(iOS 17.0, *)
private struct LimeIntentProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> LimeEntry { LimeTimeline.placeholder }
    func snapshot(for configuration: LimeWidgetConfiguration, in context: Context) async -> LimeEntry {
        var entry = context.isPreview ? LimeTimeline.placeholder : LimeEntry(date: Date(), snapshot: LimeStreakStorage.load())
        if let costume = configuration.selectedCostume { entry.snapshot.costume = costume }
        return entry
    }
    func timeline(for configuration: LimeWidgetConfiguration, in context: Context) async -> Timeline<LimeEntry> {
#if DEBUG
        Logger(subsystem: "itquest.streak.widget", category: "timeline").notice("Selected costume: \((configuration.costume ?? "appDefault"), privacy: .public)")
#endif
        return LimeTimeline.make(costume: configuration.selectedCostume)
    }
}

private struct LimeEntryView: View {
    let entry: LimeEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if #available(iOS 17.0, *) {
                content.containerBackground(for: .widget) { background }
            } else {
                content.background(background)
            }
        }
        .widgetURL(LimeStreakStorage.deepLink)
    }

    @ViewBuilder private var background: some View {
        if family == .systemSmall { LimeStreakPalette(costume: entry.snapshot.costume).background }
        else if family == .systemMedium { LimeStreakPalette(phase: entry.presentation.phase).background }
        else { Color.clear }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .systemSmall:
            LimeStreakSmallTile(presentation: entry.presentation)
        case .systemMedium:
            LimeStreakBanner(presentation: entry.presentation)
        case .accessoryCircular:
            LimeStreakAccessory(presentation: entry.presentation, circular: true)
        case .accessoryRectangular:
            LimeStreakAccessory(presentation: entry.presentation)
        case .accessoryInline:
            Label("\(entry.presentation.count)日連続", systemImage: "flame.fill")
        default:
            LimeStreakSmallTile(presentation: entry.presentation)
        }
    }
}

@available(iOS 17.0, *)
private struct LimeConfiguredWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: LimeStreakStorage.widgetKind, intent: LimeWidgetConfiguration.self, provider: LimeIntentProvider()) { entry in
            LimeEntryView(entry: entry)
        }
        .configurationDisplayName("ライムの連続記録")
        .description("大きな炎と日数で、今日の記録をつなごう。ライムの衣装も選べます。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

private struct LimeLegacyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LimeStreakStorage.widgetKind, provider: LimeProvider()) { entry in
            LimeEntryView(entry: entry)
        }
        .configurationDisplayName("ライムの連続記録")
        .description("大きな炎と日数で、今日の記録をつなごう。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

@available(iOS 16.1, *)
private struct LimeLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LimeStreakAttributes.self) { context in
            LimeStreakBanner(presentation: presentation(context))
                .frame(height: 150)
                .activityBackgroundTint(LimeStreakPalette(phase: presentation(context).phase).background)
                .activitySystemActionForegroundColor(LimeStreakPalette(phase: presentation(context).phase).ink)
                .widgetURL(LimeStreakStorage.deepLink)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("\(context.state.streakCount)日連続", systemImage: "flame.fill")
                        .font(.system(.headline, design: .rounded)).foregroundStyle(.orange)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Image(systemName: context.state.phase == .done ? "checkmark.seal.fill" : "flame.fill")
                        .foregroundStyle(context.state.phase == .done ? .green : .orange)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        VStack(alignment: .leading) {
                            if context.state.phase == .done {
                                Text("記録更新！").font(.title2.bold())
                            } else {
                                Text(timerInterval: Date.distantPast...Date(timeIntervalSince1970: context.state.deadlineEpoch), countsDown: true, showsHours: true)
                                    .font(.title2.bold()).monospacedDigit()
                            }
                            Text(presentation(context).nudge).font(.caption)
                        }
                        Spacer(minLength: 3)
                        LimeStreakArt(costume: context.state.costume, phase: presentation(context).phase)
                            .frame(width: 66, height: 66)
                    }
                }
            } compactLeading: {
                Image(systemName: "flame.fill").foregroundStyle(.orange)
            } compactTrailing: {
                Text("\(context.state.streakCount)").monospacedDigit()
            } minimal: {
                Image(systemName: context.state.phase == .done ? "checkmark.seal.fill" : "flame.fill")
                    .foregroundStyle(context.state.phase == .done ? .green : .orange)
            }
            .widgetURL(LimeStreakStorage.deepLink)
            .keylineTint(.orange)
        }
    }

    private func presentation(_ context: ActivityViewContext<LimeStreakAttributes>) -> LimeStreakPresentation {
        var value = context.state.presentation
        if #available(iOS 16.2, *), context.isStale && [.evening, .night].contains(value.phase) { value.phase = .urgent }
        return value
    }
}

@main
@available(iOS 16.1, *)
struct LimeStreakWidgetBundle: WidgetBundle {
    @WidgetBundleBuilder var body: some Widget {
        homeWidget()
        LimeLiveActivityWidget()
    }

    // buildOptional provides a common erased type; WidgetBundleBuilder has no buildEither.
    private func homeWidget() -> some Widget {
        if #available(iOS 17.0, *) {
            return WidgetBundleBuilder.buildOptional(WidgetBundleBuilder.buildLimitedAvailability(LimeConfiguredWidget()))
        } else {
            return WidgetBundleBuilder.buildOptional(WidgetBundleBuilder.buildLimitedAvailability(LimeLegacyWidget()))
        }
    }
}
