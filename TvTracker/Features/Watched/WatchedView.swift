import SwiftData
import SwiftUI
import TrackerKit

/// Shows the user has finished, most recently finished first or by name, optionally for one year.
struct WatchedView: View {
    var findShows: () -> Void

    @Environment(ShowLibrary.self) private var library
    @Query(filter: TrackedShow.predicate(for: .watched))
    private var shows: [TrackedShow]
    @AppStorage("watched.sortOrder") private var order = WatchedOrder.recentlyFinished
    /// The year to show, by when shows were marked watched; `nil` shows every year.
    @State private var selectedYear: Int?

    var body: some View {
        NavigationStack {
            Group {
                if shows.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing Watched Yet", systemImage: "checkmark.circle")
                    } description: {
                        Text(
                            "Shows you finish appear here. Touch and hold a show in Watching, then choose Mark as Watched."
                        )
                    }
                } else {
                    list
                }
            }
            .navigationTitle("Watched")
            .navigationSubtitle(yearSubtitle)
            .toolbar {
                if !shows.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) { sortAndFilterMenu }
                }
            }
            .settingsToolbarItem()
            .navigationDestination(for: TrackedShow.self) { show in
                ShowDetailView(show: show)
            }
        }
    }

    private var list: some View {
        let formatter = ReleaseFormatter()
        let year = effectiveYear
        let visibleShows = WatchHistory.sorted(
            shows.filter { WatchHistory.date($0.statusChangedAt, isIn: year) },
            by: order,
            finishedAt: \.statusChangedAt,
            name: \.name
        )
        return List(visibleShows) { show in
            NavigationLink(value: show) {
                row(for: show, formatter: formatter)
            }
            .swipeActions(edge: .leading) {
                Button("Watching", systemImage: "play") {
                    library.setStatus(.watching, for: show)
                }
                .tint(.blue)
            }
            .swipeActions(edge: .trailing) {
                Button("Remove", systemImage: "trash", role: .destructive) {
                    library.remove(show)
                }
            }
            .showStatusActions(for: show)
        }
        .readableColumn()
        .animation(.default, value: visibleShows.map(\.showID))
        .refreshable {
            await library.refreshShows(force: true)
        }
    }

    /// A finished show that's coming back is worth calling out, with a button to watch it again.
    private func row(for show: TrackedShow, formatter: ReleaseFormatter) -> some View {
        let comeback = library.comeback(of: show)
        let news = news(for: show, comeback: comeback, formatter: formatter)
        return HStack {
            ShowRow(
                show: show,
                detail: news ?? show.runStatus.localizedName,
                emphasizesDetail: news != nil,
                footnote: String(localized: "Finished \(formatter.finishDate(show.statusChangedAt))")
            )
            if comeback != nil {
                MoveShowButton(show: show, status: .watching)
            }
        }
    }

    private func news(for show: TrackedShow, comeback: ShowComeback?, formatter: ReleaseFormatter) -> String? {
        if let episode = show.nextEpisode, formatter.schedule.window(for: episode) != .unscheduled {
            return String(localized: "New episode \(newEpisodeDate(episode, formatter: formatter))")
        }
        switch comeback {
        case .episodes: return String(localized: "New episodes to watch")
        case .season(let number): return String(localized: "Season \(String(number)) announced")
        case nil: return nil
        }
    }

    private var years: [Int] {
        WatchHistory.years(of: shows.map(\.statusChangedAt))
    }

    /// The selected year, or `nil` once no watched show is left in it.
    private var effectiveYear: Int? {
        selectedYear.flatMap { years.contains($0) ? $0 : nil }
    }

    private var yearSubtitle: String {
        effectiveYear.map { String(localized: "Finished in \(String($0))") } ?? ""
    }

    private var sortAndFilterMenu: some View {
        Menu {
            Picker("Sort By", selection: $order.animation()) {
                Text("Recently Finished").tag(WatchedOrder.recentlyFinished)
                Text("Name").tag(WatchedOrder.name)
            }
            Picker("Year", selection: $selectedYear.animation()) {
                Text("All Years").tag(Int?.none)
                ForEach(years, id: \.self) { year in
                    Text(String(year)).tag(Int?.some(year))
                }
            }
        } label: {
            Label(
                "Sort and Filter",
                systemImage: effectiveYear == nil
                    ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill"
            )
        }
        .accessibilityIdentifier("yearFilter")
        .accessibilityValue(effectiveYear.map { String($0) } ?? String(localized: "All Years"))
    }

    private func newEpisodeDate(_ episode: Episode, formatter: ReleaseFormatter) -> String {
        episode.releaseDay(in: formatter.calendar).formatted(.dateTime.month(.abbreviated).day())
    }
}

#Preview(traits: .sampleLibrary) {
    WatchedView(findShows: {})
}
