import AppIntents
import SwiftUI
import TrackerKit
import TrackerWidgetUI
import WidgetKit

@main
struct TvTrackerWidgetsBundle: WidgetBundle {
    var body: some Widget {
        UpNextWidget()
    }
}

/// Today's and this week's new episodes and plans, with a button to mark the next one watched.
struct UpNextWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "UpNext", provider: UpNextProvider()) { entry in
            UpNextWidgetView(entry: entry)
        }
        .configurationDisplayName("Up Next")
        .description("New episodes and your watch plans for today and this week.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct UpNextEntry: TimelineEntry {
    let date: Date
    let items: [WidgetSnapshot.Item]
}

/// Reads the snapshot the app writes; the widget never opens the synced database.
struct UpNextProvider: TimelineProvider {
    func placeholder(in context: Context) -> UpNextEntry {
        UpNextEntry(date: .now, items: Self.placeholderItems)
    }

    func getSnapshot(in context: Context, completion: @escaping (UpNextEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(at: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UpNextEntry>) -> Void) {
        let now = Date.now
        let calendar = Calendar.current
        let snapshot = WidgetStore.shared()?.readSnapshot()
        let midnight =
            snapshot?.nextRefresh(after: now, calendar: calendar)
            ?? calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
            ?? now.addingTimeInterval(86_400)
        let entries = [entry(at: now), entry(at: midnight)]
        completion(Timeline(entries: entries, policy: .after(midnight)))
    }

    private func entry(at date: Date) -> UpNextEntry {
        let items = WidgetStore.shared()?.readSnapshot()?.items(at: date, calendar: .current) ?? []
        return UpNextEntry(date: date, items: items)
    }

    static let placeholderItems = [
        WidgetSnapshot.Item(
            id: "placeholder",
            kind: .release,
            showID: 0,
            showName: "Your Show",
            platform: "Streaming",
            episodeID: 0,
            code: "S1 E1",
            time: .now,
            hasTime: true,
            isReleased: true
        )
    ]
}

struct UpNextWidgetView: View {
    let entry: UpNextEntry

    @Environment(\.widgetFamily) private var family

    var body: some View {
        UpNextView(items: entry.items, now: entry.date, layout: layout) { item in
            Button(intent: MarkEpisodeWatchedIntent(showID: item.showID, episodeID: item.episodeID)) {
                Image(systemName: "checkmark.circle")
                    .font(.title3)
                    .accessibilityLabel(Text("Mark \(item.showName) \(item.code ?? "") watched"))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
        }
        .containerBackground(.background, for: .widget)
        .widgetURL(entry.items.first.flatMap { URL(string: "tvtracker://show/\($0.showID)") })
    }

    private var layout: UpNextLayout {
        switch family {
        case .systemMedium, .systemLarge, .systemExtraLarge: .medium
        case .accessoryRectangular: .rectangular
        case .accessoryInline: .inline
        default: .small
        }
    }
}

/// Marks an episode watched from the widget. The app applies the change to the library the next time
/// it runs; the widget hides the episode right away.
struct MarkEpisodeWatchedIntent: AppIntent {
    static var title: LocalizedStringResource { "Mark Episode Watched" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Show") var showID: Int
    @Parameter(title: "Episode") var episodeID: Int

    init() {}

    init(showID: Int, episodeID: Int) {
        self.showID = showID
        self.episodeID = episodeID
    }

    func perform() async throws -> some IntentResult {
        try WidgetStore.shared()?.markWatched(showID: showID, episodeID: episodeID)
        return .result()
    }
}
