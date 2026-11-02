import Foundation
import Testing

@testable import TrackerKit

@Suite("Widget snapshot")
struct WidgetSnapshotTests {
    // Sunday 1 November 2026, 10:00 in New York.
    private let now = Date.iso("2026-11-01T15:00:00Z")
    private let calendar = Calendar.gregorian(timeZone: "America/New_York")

    private struct Show {
        var id: Int
        var name: String
        var episodes: [Episode] = []
        var plans: [WatchPlan] = []
        var watched: Set<Int> = []
    }

    private func snapshot(_ shows: [Show]) -> WidgetSnapshot {
        WidgetSnapshot.make(
            shows: shows,
            showID: \.id,
            name: \.name,
            platform: { _ in "Hulu" },
            releases: \.episodes,
            plans: \.plans,
            watchedIDs: \.watched,
            calendar: calendar,
            now: now
        )
    }

    @Test func includesTheWeekAheadWithoutWatchedEpisodes() {
        let tonight = Episode.sample(id: 1, season: 1, number: 2, airstamp: .iso("2026-11-02T02:00:00Z"))
        let watched = Episode.sample(id: 2, airstamp: .iso("2026-11-02T03:00:00Z"))
        let nextWeek = Episode.sample(id: 3, airstamp: .iso("2026-11-07T02:00:00Z"))
        let tooFar = Episode.sample(id: 4, airstamp: .iso("2026-11-20T02:00:00Z"))
        let old = Episode.sample(id: 5, season: 1, number: 1, airstamp: .iso("2026-10-01T02:00:00Z"))
        let plan = WatchPlan(episode: old, date: .iso("2026-11-01T23:00:00Z"))

        let result = snapshot([
            Show(id: 1, name: "Harbor City", episodes: [tonight, watched, nextWeek, tooFar], watched: [2]),
            Show(id: 2, name: "Copper Coast", episodes: [old], plans: [plan]),
        ])

        #expect(result.items.map(\.episodeID) == [5, 1, 3], "Plan at 6 PM, release at 9 PM, then Friday")
        #expect(result.items.first?.kind == .plan)
        #expect(result.items.first?.isReleased == true)
        #expect(result.items[1].code == "S1 E2")
        #expect(result.items[1].isReleased == false, "Airs tonight, not yet")
        #expect(result.generatedAt == now)
    }

    @Test func keepsAtMostTheMaximumItems() {
        let episodes = (0..<20).map { Episode.sample(id: $0, airstamp: now.addingTimeInterval(Double($0) * 3600)) }

        #expect(snapshot([Show(id: 1, name: "Daily", episodes: episodes)]).items.count == WidgetSnapshot.maximumItems)
    }

    @Test func itemsAtADateDropEarlierDays() {
        let today = Episode.sample(id: 1, airstamp: .iso("2026-11-01T20:00:00Z"))
        let tomorrow = Episode.sample(id: 2, airstamp: .iso("2026-11-02T20:00:00Z"))
        let result = snapshot([Show(id: 1, name: "Show", episodes: [today, tomorrow])])

        #expect(result.items(at: now, calendar: calendar).map(\.episodeID) == [1, 2])
        #expect(result.items(at: .iso("2026-11-02T06:00:00Z"), calendar: calendar).map(\.episodeID) == [2])
        #expect(
            result.nextRefresh(after: now, calendar: calendar) == .iso("2026-11-02T05:00:00Z"), "Midnight in New York")
    }

    @Test func timeLabels() {
        func item(_ time: Date, hasTime: Bool = true) -> WidgetSnapshot.Item {
            WidgetSnapshot.Item(
                id: "x", kind: .release, showID: 1, showName: "Show", platform: nil, episodeID: 1, code: nil,
                time: time, hasTime: hasTime, isReleased: false)
        }
        let locale = Locale(identifier: "en_US")
        func label(_ item: WidgetSnapshot.Item) -> String {
            item.timeLabel(now: now, calendar: calendar, locale: locale).replacing("\u{202F}", with: " ")
        }

        #expect(label(item(.iso("2026-11-02T02:00:00Z"))) == "9:00 PM")
        #expect(label(item(.iso("2026-11-01T12:00:00Z"), hasTime: false)) == "Today")
        #expect(label(item(.iso("2026-11-03T02:00:00Z"))) == "Tomorrow, 9:00 PM")
        #expect(label(item(.iso("2026-11-06T02:00:00Z"))) == "Thu, 9:00 PM")
    }
}

@Suite("Widget store")
struct WidgetStoreTests {
    private let directory: URL
    private let store: WidgetStore

    init() throws {
        directory = URL.temporaryDirectory.appending(path: "WidgetStoreTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = WidgetStore(directory: directory)
    }

    private func item(show: Int, episode: Int) -> WidgetSnapshot.Item {
        WidgetSnapshot.Item(
            id: "\(episode)", kind: .release, showID: show, showName: "Show", platform: nil, episodeID: episode,
            code: "S1 E\(episode)", time: .now, hasTime: true, isReleased: true)
    }

    @Test func snapshotsRoundTrip() throws {
        let snapshot = WidgetSnapshot(generatedAt: .iso("2026-11-01T12:00:00Z"), items: [item(show: 1, episode: 1)])

        try store.write(snapshot)

        #expect(store.readSnapshot() == snapshot)
    }

    @Test func markingWatchedHidesTheItemAndQueuesTheChange() throws {
        try store.write(
            WidgetSnapshot(generatedAt: .now, items: [item(show: 1, episode: 1), item(show: 1, episode: 2)]))

        try store.markWatched(showID: 1, episodeID: 1)
        try store.markWatched(showID: 2, episodeID: 9)

        #expect(store.readSnapshot()?.items.map(\.episodeID) == [2])
        #expect(store.takeCommands() == [.markWatched(showID: 1, episodeID: 1), .markWatched(showID: 2, episodeID: 9)])
        #expect(store.takeCommands().isEmpty, "Taking commands empties the queue")
    }

    @Test func missingFilesReadAsEmpty() {
        #expect(store.readSnapshot() == nil)
        #expect(store.takeCommands().isEmpty)
    }
}
