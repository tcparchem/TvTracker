import SwiftData
import SwiftUI
import TrackerKit

/// Shows the user has finished, most recently finished first, optionally for one year.
struct WatchedView: View {
    var findShows: () -> Void

    @Environment(ShowLibrary.self) private var library
    @Query(
        filter: TrackedShow.predicate(for: .watched),
        sort: [SortDescriptor(\TrackedShow.statusChangedAt, order: .reverse)]
    )
    private var shows: [TrackedShow]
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
                    ToolbarItem(placement: .topBarTrailing) { yearFilter }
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
        let visibleShows = shows.filter { WatchHistory.date($0.statusChangedAt, isIn: year) }
        return List(visibleShows) { show in
            NavigationLink(value: show) {
                if let episode = show.nextEpisode, formatter.schedule.window(for: episode) != .unscheduled {
                    // A finished show that's coming back is worth calling out.
                    ShowRow(
                        show: show,
                        detail: String(localized: "New episode \(newEpisodeDate(episode, formatter: formatter))"),
                        emphasizesDetail: true
                    )
                } else {
                    ShowRow(show: show, detail: show.runStatus.localizedName)
                }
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

    private var yearFilter: some View {
        Menu {
            Picker("Year", selection: $selectedYear.animation()) {
                Text("All Years").tag(Int?.none)
                ForEach(years, id: \.self) { year in
                    Text(String(year)).tag(Int?.some(year))
                }
            }
        } label: {
            Label(
                "Filter by Year",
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
