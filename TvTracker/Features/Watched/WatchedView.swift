import SwiftData
import SwiftUI
import TrackerKit

/// Shows the user has finished, most recently finished first.
struct WatchedView: View {
    var findShows: () -> Void

    @Environment(ShowLibrary.self) private var library
    @Query(
        filter: TrackedShow.predicate(for: .watched),
        sort: [SortDescriptor(\TrackedShow.statusChangedAt, order: .reverse)]
    )
    private var shows: [TrackedShow]

    var body: some View {
        NavigationStack {
            Group {
                if shows.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing Watched Yet", systemImage: "checkmark.circle")
                    } description: {
                        Text("Shows you finish appear here. Swipe right on a show in Watching to mark it watched.")
                    }
                } else {
                    list
                }
            }
            .navigationTitle("Watched")
            .settingsToolbarItem()
            .navigationDestination(for: TrackedShow.self) { show in
                ShowDetailView(show: show)
            }
        }
    }

    private var list: some View {
        let formatter = ReleaseFormatter()
        return List(shows) { show in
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
        }
        .animation(.default, value: shows.map(\.showID))
        .refreshable {
            await library.refreshShows(force: true)
        }
    }

    private func newEpisodeDate(_ episode: Episode, formatter: ReleaseFormatter) -> String {
        episode.releaseDay(in: formatter.calendar).formatted(.dateTime.month(.abbreviated).day())
    }
}

#Preview(traits: .sampleLibrary) {
    WatchedView(findShows: {})
}
