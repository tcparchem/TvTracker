import Foundation
import Observation

/// The episode guide for one show: its seasons, and each season's episodes loaded on demand.
@MainActor
@Observable
public final class EpisodeGuide {
    public enum SeasonState: Equatable {
        case loading
        case loaded([GuideEpisode])
        case failed(CatalogError)
    }

    public let seasons: [SeasonSummary]
    public var selectedSeasonID: Int?
    public private(set) var states: [Int: SeasonState] = [:]

    @ObservationIgnored private let catalog: any ShowCatalog

    /// - Parameter preferredSeason: The season number to start on, such as the one airing now.
    ///   Defaults to the latest season.
    public init(catalog: any ShowCatalog, seasons: [SeasonSummary], preferredSeason: Int? = nil) {
        self.catalog = catalog
        self.seasons = seasons
        selectedSeasonID =
            seasons.first { $0.number != nil && $0.number == preferredSeason }?.id
            ?? seasons.last { $0.number != nil }?.id
            ?? seasons.last?.id
    }

    public var selectedSeason: SeasonSummary? {
        seasons.first { $0.id == selectedSeasonID }
    }

    public var selectedState: SeasonState? {
        selectedSeasonID.flatMap { states[$0] }
    }

    /// Loads the selected season unless it's already loaded or loading.
    public func loadSelectedSeason() async {
        guard let seasonID = selectedSeasonID else { return }
        switch states[seasonID] {
        case .loaded, .loading: return
        case .failed, nil: await load(seasonID)
        }
    }

    private func load(_ seasonID: Int) async {
        states[seasonID] = .loading
        do {
            let episodes = try await catalog.episodes(inSeason: seasonID)
            states[seasonID] = .loaded(
                episodes.sorted { ($0.number ?? .max, $0.airdate, $0.id) < ($1.number ?? .max, $1.airdate, $1.id) }
            )
        } catch .cancelled {
            // Leaving the screen cancels the request; load again next time instead of showing an error.
            states[seasonID] = nil
        } catch {
            states[seasonID] = .failed(error)
        }
    }
}
