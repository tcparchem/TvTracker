import SwiftUI
import TrackerKit

/// Touch and hold a show to mark its next episode watched, mark the whole show watched, move it to
/// another list, or remove it.
private struct ShowStatusActions: ViewModifier {
    let show: TrackedShow
    /// An episode the row is about, such as in the calendar.
    let episode: Episode?

    @Environment(ShowLibrary.self) private var library
    @Environment(\.planEpisode) private var planEpisode

    func body(content: Content) -> some View {
        content.contextMenu {
            episodeActions
            ForEach(WatchStatus.allCases.filter { $0 != show.watchStatus }) { status in
                Button(title(for: status), systemImage: systemImage(for: status)) {
                    library.setStatus(status, for: show)
                }
            }
            Divider()
            Button("Remove", systemImage: "trash", role: .destructive) {
                library.remove(show)
            }
        }
    }

    @ViewBuilder
    private var episodeActions: some View {
        let watched = Set(show.watchedEpisodeIDs)
        if let episode {
            let isWatched = watched.contains(episode.id)
            Button(
                isWatched ? "Mark \(episode.code ?? "Episode") Unwatched" : "Mark \(episode.code ?? "Episode") Watched",
                systemImage: isWatched ? "circle" : "checkmark.circle"
            ) {
                library.setEpisode(episode.id, watched: !isWatched, for: show)
            }
            .disabled(!isWatched && episode.airstamp > .now)
            planButton(for: episode)
            Divider()
        } else if let next = library.progress(for: show).nextAiredUp {
            Button("Mark \(next.code ?? "Episode") Watched", systemImage: "checkmark.circle") {
                library.markNextEpisodeWatched(for: show)
            }
            planButton(for: next)
            Divider()
        }
    }

    @ViewBuilder
    private func planButton(for episode: Episode) -> some View {
        if let planEpisode {
            Button("Plan to Watch \(episode.code ?? "Episode")…", systemImage: "calendar.badge.clock") {
                planEpisode(show: show, episode: episode, plan: show.watchPlan(forEpisode: episode.id))
            }
        }
    }

    private func title(for status: WatchStatus) -> LocalizedStringKey {
        switch status {
        case .watched: "Mark Show as Watched"
        case .watching: show.watchStatus == .wantToWatch ? "Start Watching" : "Move to Watching"
        case .wantToWatch: "Move to Watchlist"
        }
    }

    private func systemImage(for status: WatchStatus) -> String {
        switch status {
        case .watched: "checkmark.circle"
        case .watching: "play.circle"
        case .wantToWatch: "bookmark"
        }
    }
}

extension View {
    /// Adds a long-press menu that marks the next episode (or `episode`) watched and changes the
    /// show's list.
    func showStatusActions(for show: TrackedShow, episode: Episode? = nil) -> some View {
        modifier(ShowStatusActions(show: show, episode: episode))
    }
}
