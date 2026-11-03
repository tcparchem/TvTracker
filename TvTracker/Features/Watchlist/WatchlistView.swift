import SwiftData
import SwiftUI
import TrackerKit

/// Shows saved for later, such as ones friends recommended, newest first.
struct WatchlistView: View {
    var findShows: () -> Void

    @Environment(ShowLibrary.self) private var library
    @Query(
        filter: TrackedShow.predicate(for: .wantToWatch),
        sort: [SortDescriptor(\TrackedShow.statusChangedAt, order: .reverse)]
    )
    private var shows: [TrackedShow]

    var body: some View {
        NavigationStack {
            Group {
                if shows.isEmpty {
                    ContentUnavailableView {
                        Label("Your Watchlist Is Empty", systemImage: "bookmark")
                    } description: {
                        Text(
                            "When a friend recommends a show, add it to your watchlist from Search so you don't forget."
                        )
                    } actions: {
                        Button("Find Shows", action: findShows)
                            .buttonStyle(.glassProminent)
                    }
                } else {
                    list
                }
            }
            .navigationTitle("Watchlist")
            .settingsToolbarItem()
            .navigationDestination(for: TrackedShow.self) { show in
                ShowDetailView(show: show)
            }
        }
    }

    private var list: some View {
        List(shows) { show in
            NavigationLink(value: show) {
                ShowRow(show: show, detail: detail(for: show))
            }
            .swipeActions(edge: .leading) {
                Button("Start Watching", systemImage: "play") {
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
        .animation(.default, value: shows.map(\.showID))
        .refreshable {
            await library.refreshShows(force: true)
        }
    }

    private func detail(for show: TrackedShow) -> String {
        if let friend = show.recommendedBy {
            return String(localized: "From \(friend)")
        }
        return show.runStatus.localizedName
    }
}

#Preview(traits: .sampleLibrary) {
    WatchlistView(findShows: {})
}
