import SwiftData
import SwiftUI
import TrackerKit

/// Shows being watched, grouped by when their next episode comes out.
struct WatchingView: View {
    var findShows: () -> Void

    @Environment(ShowLibrary.self) private var library
    @Environment(AppRouter.self) private var router
    @Query(filter: TrackedShow.predicate(for: .watching), sort: \TrackedShow.name)
    private var shows: [TrackedShow]

    var body: some View {
        @Bindable var router = router
        NavigationStack(path: $router.watchingPath) {
            Group {
                if shows.isEmpty {
                    emptyState
                } else {
                    // Re-evaluated every minute so "Today" rolls over at midnight.
                    TimelineView(.everyMinute) { context in
                        scheduleList(formatter: ReleaseFormatter(now: context.date))
                    }
                }
            }
            .navigationTitle("Watching")
            .settingsToolbarItem()
            .navigationDestination(for: TrackedShow.self) { show in
                ShowDetailView(show: show)
            }
        }
    }

    private func scheduleList(formatter: ReleaseFormatter) -> some View {
        let sections = formatter.schedule.sections(for: shows, nextEpisode: \.nextEpisode, name: \.name)
        return List {
            if let error = library.lastRefreshError {
                RefreshErrorRow(error: error)
            }
            ForEach(sections) { section in
                Section(formatter.title(for: section.window)) {
                    ForEach(section.items) { show in
                        NavigationLink(value: show) {
                            row(for: show, formatter: formatter)
                        }
                        .swipeActions(edge: .leading) {
                            Button("Watched", systemImage: "checkmark") {
                                library.setStatus(.watched, for: show)
                            }
                            .tint(.green)
                        }
                        .swipeActions(edge: .trailing) {
                            Button("Remove", systemImage: "trash", role: .destructive) {
                                library.remove(show)
                            }
                        }
                        .showStatusActions(for: show)
                    }
                }
            }
        }
        .animation(.default, value: shows.map(\.showID))
        .refreshable {
            await library.refreshShows(force: true)
        }
    }

    private func row(for show: TrackedShow, formatter: ReleaseFormatter) -> some View {
        if let episode = show.nextEpisode, formatter.schedule.window(for: episode) != .unscheduled {
            ShowRow(show: show, detail: episode.code, trailing: formatter.shortRelease(for: episode))
        } else {
            ShowRow(show: show, detail: show.runStatus.localizedName)
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No Shows Yet", systemImage: "play.tv")
        } description: {
            Text("Add the shows you're watching to see when each new episode comes out, and where.")
        } actions: {
            Button("Find Shows", action: findShows)
                .buttonStyle(.glassProminent)
                .accessibilityIdentifier("findShowsButton")
        }
    }
}

/// An unobtrusive notice that the latest data couldn't be loaded.
struct RefreshErrorRow: View {
    let error: CatalogError

    var body: some View {
        Label {
            Text("Couldn't update episodes. \(error.localizedDescription)")
        } icon: {
            Image(systemName: "exclamationmark.arrow.trianglehead.2.clockwise.rotate.90")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .listRowBackground(Color.clear)
    }
}

#Preview("Watching", traits: .sampleLibrary) {
    WatchingView(findShows: {})
}

#Preview("Empty", traits: .emptyLibrary) {
    WatchingView(findShows: {})
}
