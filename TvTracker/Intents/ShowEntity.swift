import AppIntents
import CoreSpotlight
import TrackerKit

/// A tracked show, as Siri, Shortcuts and Spotlight see it.
struct ShowEntity: AppEntity, IndexedEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Show" }
    static var defaultQuery: ShowEntityQuery { ShowEntityQuery() }

    let id: Int
    let name: String
    let platform: String?

    init(id: Int, name: String, platform: String?) {
        self.id = id
        self.name = name
        self.platform = platform
    }

    @MainActor
    init(_ show: TrackedShow) {
        self.init(id: show.showID, name: show.name, platform: show.displayPlatformName)
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: platform.map { "\($0)" })
    }
}

struct ShowEntityQuery: EntityStringQuery {
    @Dependency private var library: ShowLibrary

    @MainActor
    func entities(for identifiers: [Int]) async throws -> [ShowEntity] {
        identifiers.compactMap { library.trackedShow(id: $0).map(ShowEntity.init) }
    }

    @MainActor
    func entities(matching string: String) async throws -> [ShowEntity] {
        library.allShows().filter { $0.name.localizedStandardContains(string) }.map(ShowEntity.init)
    }

    /// Shows being watched first, as they're the likeliest answer.
    @MainActor
    func suggestedEntities() async throws -> [ShowEntity] {
        library.allShows()
            .sorted { ($0.watchStatus == .watching ? 0 : 1, $0.name) < ($1.watchStatus == .watching ? 0 : 1, $1.name) }
            .map(ShowEntity.init)
    }
}

/// Keeps Spotlight's copy of the shows and Siri's show names current.
enum ShowIndexing {
    @MainActor
    static func update(with library: ShowLibrary) async {
        let entities = library.allShows().map(ShowEntity.init)
        let index = CSSearchableIndex.default()
        do {
            try await index.deleteAppEntities(ofType: ShowEntity.self)
            try await index.indexAppEntities(entities)
        } catch {
            // Spotlight is a convenience; the app works without it.
        }
        TvTrackerShortcuts.updateAppShortcutParameters()
    }
}
