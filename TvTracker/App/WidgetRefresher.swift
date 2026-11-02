import Foundation
import TrackerKit
import WidgetKit

/// Keeps the widgets' snapshot current and applies changes the user made in a widget.
final class WidgetRefresher {
    private let library: ShowLibrary
    private let store: WidgetStore?
    private var pendingUpdate: Task<Void, Never>?

    init(library: ShowLibrary, store: WidgetStore?) {
        self.library = library
        self.store = store
    }

    /// Updates shortly, coalescing bursts of changes into one write.
    func setNeedsUpdate() {
        pendingUpdate?.cancel()
        pendingUpdate = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.update()
        }
    }

    /// Applies episodes marked watched in a widget. Call when the app becomes active.
    func applyWidgetChanges() {
        guard let store else { return }
        for command in store.takeCommands() {
            switch command {
            case .markWatched(let showID, let episodeID):
                if let show = library.trackedShow(id: showID) {
                    library.setEpisode(episodeID, watched: true, for: show)
                }
            }
        }
    }

    /// Writes the snapshot and asks WidgetKit to redraw.
    func update() {
        guard let store else { return }
        let snapshot = library.widgetSnapshot(now: .now)
        try? store.write(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

extension ShowLibrary {
    /// What the widgets show: releases of shows being watched, and plans for every show.
    func widgetSnapshot(now: Date) -> WidgetSnapshot {
        WidgetSnapshot.make(
            shows: allShows(),
            showID: \.showID,
            name: \.name,
            platform: \.displayPlatformName,
            releases: { $0.watchStatus == .watching ? $0.knownEpisodes : [] },
            plans: \.watchPlans,
            watchedIDs: { Set($0.watchedEpisodeIDs) },
            calendar: .current,
            now: now
        )
    }
}
