#if DEBUG
    import Foundation
    import SwiftData

    /// An offline catalog of made-up shows for SwiftUI previews and UI tests.
    ///
    /// Release dates are generated relative to `referenceDate`, so the schedule always has something
    /// airing today, tomorrow, later this week and further out.
    public struct SampleCatalog: ShowCatalog {
        public var referenceDate: Date
        public var calendar: Calendar

        public init(referenceDate: Date = .now, calendar: Calendar = .autoupdatingCurrent) {
            self.referenceDate = referenceDate
            self.calendar = calendar
        }

        public var allShows: [ShowDetails] {
            [
                show(1001, "Northern Lights", "Apple TV", .streaming, daysFromNow: 0, hour: 21, season: 2, number: 4),
                show(1002, "Signal Fire", "HBO", .network, daysFromNow: 1, hour: 21, season: 1, number: 7),
                show(1003, "The Quiet Hours", "Netflix", .streaming, daysFromNow: 3, hour: nil, season: 3, number: 2),
                show(1004, "Harbor City", "Hulu", .streaming, daysFromNow: 5, hour: 20, season: 1, number: 3),
                show(1005, "Paper Moons", "Prime Video", .streaming, daysFromNow: 12, hour: nil, season: 4, number: 1),
                show(1006, "Glass Orchard", "BBC One", .network, daysFromNow: nil, hour: nil, season: 2, number: 8),
                show(1007, "Lantern Street", "Disney+", .streaming, daysFromNow: 2, hour: 18, season: 1, number: 5),
                finishedShow(1008, "Copper Coast", "Netflix", seasons: 3),
                finishedShow(1009, "Ember Falls", "HBO", seasons: 2),
            ]
        }

        /// Fills `context` with every sample show: two finished in different years, one recommended
        /// by a friend, and the rest being watched, some part way through.
        @MainActor
        public func seedLibrary(in context: ModelContext) throws {
            for details in allShows {
                let seed = Self.seed(forShowID: details.id)
                let addedAt = calendar.date(byAdding: .year, value: -seed.yearsAgo, to: referenceDate) ?? referenceDate
                let show = TrackedShow(details: details, status: seed.status, addedAt: addedAt)
                show.recommendedBy = seed.recommendedBy
                show.lastRefreshedAt = referenceDate
                let progress = WatchProgress(episodes: show.knownEpisodes, watchedIDs: [], now: referenceDate)
                if seed.status == .watched {
                    show.watchedEpisodeIDs = progress.airedEpisodes.map(\.id)
                } else if let through = seed.watchedThrough,
                    let episode = progress.episodes.first(where: {
                        $0.season == through.season && $0.number == through.number
                    })
                {
                    show.watchedEpisodeIDs = progress.episodeIDs(through: episode.id)
                }
                if let plan = Self.seedPlan(forShowID: details.id),
                    let next = WatchProgress(
                        episodes: show.knownEpisodes,
                        watchedIDs: Set(show.watchedEpisodeIDs),
                        now: referenceDate
                    ).nextUp,
                    let day = calendar.date(
                        byAdding: .day, value: plan.daysFromNow, to: calendar.startOfDay(for: referenceDate)),
                    let date = calendar.date(bySettingHour: plan.hour, minute: 0, second: 0, of: day)
                {
                    show.watchPlans = [WatchPlan(episode: next, date: date)]
                }
                context.insert(show)
            }
            try context.save()
        }

        /// The URL scheme of sample artwork. Debug builds draw this artwork, so the sample shows
        /// have posters without the network or bundled images.
        public static let artworkScheme = "sample-artwork"

        /// The artwork URL of a sample show, for example `sample-artwork://show/1001`.
        public static func artworkURL(forShowID id: Int) -> URL? {
            URL(string: "\(artworkScheme)://show/\(id)")
        }

        /// The show identifier in a sample artwork URL, or `nil` for all other URLs.
        public static func artworkShowID(from url: URL) -> Int? {
            guard url.scheme == artworkScheme, url.host() == "show" else { return nil }
            return Int(url.lastPathComponent)
        }

        /// Plans to watch the next episode: an older show being caught up on, and a watchlist show.
        static func seedPlan(forShowID id: Int) -> (daysFromNow: Int, hour: Int)? {
            switch id {
            case 1006: (1, 20)
            case 1008: (2, 19)
            default: nil
            }
        }

        static func seed(
            forShowID id: Int
        ) -> (status: WatchStatus, recommendedBy: String?, yearsAgo: Int, watchedThrough: (season: Int, number: Int)?) {
            switch id {
            case 1004: (.watching, nil, 0, (1, 1))
            case 1006: (.watching, nil, 0, (2, 3))
            case 1007: (.watched, nil, 0, nil)
            case 1008: (.wantToWatch, "Sam", 0, nil)
            case 1009: (.watched, nil, 1, nil)
            default: (.watching, nil, 0, nil)
            }
        }

        public func searchShows(matching query: String) async throws(CatalogError) -> [ShowDetails] {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return [] }
            return
                allShows
                .filter { $0.name.localizedStandardContains(trimmed) }
                .map { show in
                    var result = show
                    result.nextEpisode = nil
                    result.previousEpisode = nil
                    result.episodes = []
                    result.seasons = []
                    return result
                }
        }

        public func show(id: Int) async throws(CatalogError) -> ShowDetails {
            guard let show = allShows.first(where: { $0.id == id }) else { throw .notFound }
            return show
        }

        /// Season identifiers encode the show and season number: show 1008's season 2 is 10082.
        public func episodes(inSeason seasonID: Int) async throws(CatalogError) -> [GuideEpisode] {
            let showID = seasonID / 10
            let number = seasonID % 10
            guard let show = allShows.first(where: { $0.id == showID }),
                let season = show.seasons.first(where: { $0.id == seasonID })
            else { throw .notFound }
            let current = show.episodes.filter { $0.season == number }
            if !current.isEmpty {
                return current.map { guideEpisode($0, show: show.name) }
            }
            return generatedSeason(number, showID: show.id, showName: show.name, premiere: season.premiereDate)
        }

        private func guideEpisode(_ episode: Episode, show: String) -> GuideEpisode {
            GuideEpisode(
                id: episode.id,
                name: episode.name,
                season: episode.season,
                number: episode.number,
                airstamp: episode.airstamp,
                airdate: episode.airdate,
                hasAirtime: episode.hasAirtime,
                runtimeMinutes: episode.runtimeMinutes,
                summary: "A sample episode of \(show).",
                imageURL: nil
            )
        }

        /// Eight weekly episodes from the season's premiere.
        private func generatedSeason(_ number: Int, showID: Int, showName: String, premiere: String?) -> [GuideEpisode]
        {
            let start =
                premiere.flatMap(Episode.dateComponents(fromAirdate:)).flatMap(calendar.date(from:)) ?? referenceDate
            return (1...8).compactMap { episode in
                guard let day = calendar.date(byAdding: .day, value: (episode - 1) * 7, to: start) else { return nil }
                let airstamp = calendar.date(bySettingHour: 21, minute: 0, second: 0, of: day) ?? day
                return guideEpisode(
                    Episode(
                        id: showID * 1000 + number * 100 + episode,
                        name: "Chapter \(episode)",
                        season: number,
                        number: episode,
                        airstamp: airstamp,
                        airdate: Self.airdate(for: day, calendar: calendar),
                        hasAirtime: true,
                        runtimeMinutes: 50
                    ),
                    show: showName
                )
            }
        }

        /// Earlier seasons premiered a year apart, with eight episodes each.
        private func seasons(of id: Int, count: Int, currentPremiere: Date?, currentEpisodes: Int?) -> [SeasonSummary] {
            (1...count).map { number in
                let isCurrent = number == count && currentPremiere != nil
                let premiere =
                    isCurrent
                    ? currentPremiere
                    : calendar.date(byAdding: DateComponents(year: number - count, month: -2), to: referenceDate)
                return SeasonSummary(
                    id: id * 10 + number,
                    number: number,
                    episodeCount: isCurrent ? currentEpisodes : 8,
                    premiereDate: premiere.map { Self.airdate(for: $0, calendar: calendar) }
                )
            }
        }

        private func finishedShow(_ id: Int, _ name: String, _ platform: String, seasons count: Int) -> ShowDetails {
            let seasons = seasons(of: id, count: count, currentPremiere: nil, currentEpisodes: nil)
            let episodes = seasons.flatMap { season in
                generatedSeason(season.number ?? 1, showID: id, showName: name, premiere: season.premiereDate)
                    .compactMap(\.scheduled)
            }
            return ShowDetails(
                id: id,
                name: name,
                platform: Platform(name: platform, kind: .streaming),
                runStatus: .ended,
                premieredYear: calendar.component(.year, from: referenceDate) - count,
                genres: ["Drama", "Thriller"],
                summary: "\(name) is a finished sample show with \(count) seasons.",
                posterURL: Self.artworkURL(forShowID: id),
                thumbnailURL: Self.artworkURL(forShowID: id),
                webURL: URL(string: "https://www.tvmaze.com"),
                airingSlot: nil,
                nextEpisode: nil,
                previousEpisode: episodes.last,
                episodes: episodes,
                seasons: seasons,
                imdbID: "tt\(9_900_000 + id)"
            )
        }

        private func show(
            _ id: Int,
            _ name: String,
            _ platform: String,
            _ kind: Platform.Kind,
            daysFromNow: Int?,
            hour: Int?,
            season: Int,
            number: Int
        ) -> ShowDetails {
            let today = calendar.startOfDay(for: referenceDate)
            // The current season is weekly. A show with a next release has five more episodes after it;
            // a show without one last aired a week ago.
            let anchor = calendar.date(byAdding: .day, value: daysFromNow ?? -7, to: today) ?? today
            let anchorNumber = daysFromNow == nil ? number - 1 : number
            let lastNumber = daysFromNow == nil ? number - 1 : number + 5
            let current = (1...max(1, lastNumber)).compactMap { episodeNumber -> Episode? in
                guard let day = calendar.date(byAdding: .day, value: (episodeNumber - anchorNumber) * 7, to: anchor)
                else { return nil }
                // Date-only releases are pinned to noon so the published date is the same everywhere.
                let airstamp = calendar.date(bySettingHour: hour ?? 12, minute: 0, second: 0, of: day) ?? day
                return Episode(
                    id: id * 100 + episodeNumber,
                    name: "Chapter \(episodeNumber)",
                    season: season,
                    number: episodeNumber,
                    airstamp: airstamp,
                    airdate: Self.airdate(for: day, calendar: calendar),
                    hasAirtime: hour != nil,
                    runtimeMinutes: 50
                )
            }
            let seasons = seasons(
                of: id,
                count: season,
                currentPremiere: current.first?.airstamp,
                currentEpisodes: current.last?.number
            )
            let earlier = seasons.dropLast().flatMap { past in
                generatedSeason(past.number ?? 1, showID: id, showName: name, premiere: past.premiereDate)
                    .compactMap(\.scheduled)
            }
            let episodes = earlier + current
            let nextEpisode = daysFromNow == nil ? nil : current.first { $0.number == number }
            let previousEpisode = episodes.last { $0.airstamp < (nextEpisode?.airstamp ?? .distantFuture) }
            let weekday = calendar.component(.weekday, from: anchor)
            return ShowDetails(
                id: id,
                name: name,
                platform: Platform(name: platform, kind: kind),
                runStatus: daysFromNow == nil ? .toBeDetermined : .running,
                premieredYear: 2026 - season,
                genres: ["Drama", "Mystery"],
                summary: "\(name) is a sample show used for previews and tests.",
                posterURL: Self.artworkURL(forShowID: id),
                thumbnailURL: Self.artworkURL(forShowID: id),
                webURL: URL(string: "https://www.tvmaze.com"),
                airingSlot: AiringSlot(
                    weekdays: [weekday],
                    time: hour.map { String(format: "%02d:00", $0) },
                    timeZoneIdentifier: calendar.timeZone.identifier
                ),
                nextEpisode: nextEpisode,
                previousEpisode: previousEpisode,
                episodes: episodes,
                seasons: seasons,
                imdbID: "tt\(9_900_000 + id)"
            )
        }

        private static func airdate(for day: Date, calendar: Calendar) -> String {
            let components = calendar.dateComponents([.year, .month, .day], from: day)
            return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
        }
    }
#endif

#if DEBUG
    import Synchronization

    /// A notification center that grants permission and keeps alerts in memory, for previews and
    /// UI tests, so no system permission prompt appears.
    public final class InMemoryNotificationCenter: NotificationCenterClient {
        private let state: Mutex<(authorization: NotificationAuthorization, pending: [String: PlannedNotification])>

        public init(authorization: NotificationAuthorization = .authorized) {
            state = Mutex((authorization, [:]))
        }

        public var pending: [PlannedNotification] {
            state.withLock { Array($0.pending.values) }.sorted { $0.fireDate < $1.fireDate }
        }

        public func authorization() async -> NotificationAuthorization {
            state.withLock { $0.authorization }
        }

        public func requestAuthorization() async -> Bool {
            state.withLock { state in
                if state.authorization == .notDetermined { state.authorization = .authorized }
                return state.authorization == .authorized
            }
        }

        public func pendingIdentifiers() async -> [String] {
            state.withLock { Array($0.pending.keys) }
        }

        public func add(_ notification: PlannedNotification) async throws {
            state.withLock { $0.pending[notification.id] = notification }
        }

        public func removePending(identifiers: [String]) {
            state.withLock { state in
                for identifier in identifiers { state.pending[identifier] = nil }
            }
        }
    }
#endif
