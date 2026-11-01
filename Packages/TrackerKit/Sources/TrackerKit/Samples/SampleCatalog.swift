#if DEBUG
    import Foundation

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

        /// How the sample library starts out: two shows finished in different years, one recommended
        /// by a friend, and the rest being watched.
        public static func seededStatus(
            forShowID id: Int
        ) -> (status: WatchStatus, recommendedBy: String?, yearsAgo: Int) {
            switch id {
            case 1007: (.watched, nil, 0)
            case 1008: (.wantToWatch, "Sam", 0)
            case 1009: (.watched, nil, 1)
            default: (.watching, nil, 0)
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
            let finale = generatedSeason(count, showID: id, showName: name, premiere: seasons.last?.premiereDate)
                .last?.scheduled
            return ShowDetails(
                id: id,
                name: name,
                platform: Platform(name: platform, kind: .streaming),
                runStatus: .ended,
                premieredYear: calendar.component(.year, from: referenceDate) - count,
                genres: ["Drama", "Thriller"],
                summary: "\(name) is a finished sample show with \(count) seasons.",
                posterURL: nil,
                thumbnailURL: nil,
                webURL: URL(string: "https://www.tvmaze.com"),
                airingSlot: nil,
                nextEpisode: nil,
                previousEpisode: finale,
                episodes: [],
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
            // A weekly season around the next release: three aired episodes and five upcoming.
            // Shows without a next release only have the episode that aired last week.
            let anchor = calendar.date(byAdding: .day, value: daysFromNow ?? -7, to: today) ?? today
            let offsets = daysFromNow == nil ? [0] : Array(-3...5)
            let episodes = offsets.compactMap { weeks -> Episode? in
                let episodeNumber = number + (daysFromNow == nil ? -1 : weeks)
                guard episodeNumber >= 1,
                    let day = calendar.date(byAdding: .day, value: weeks * 7, to: anchor)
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
            let nextEpisode = daysFromNow == nil ? nil : episodes.first { $0.number == number }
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
                posterURL: nil,
                thumbnailURL: nil,
                webURL: URL(string: "https://www.tvmaze.com"),
                airingSlot: AiringSlot(
                    weekdays: [weekday],
                    time: hour.map { String(format: "%02d:00", $0) },
                    timeZoneIdentifier: calendar.timeZone.identifier
                ),
                nextEpisode: nextEpisode,
                previousEpisode: previousEpisode,
                episodes: episodes,
                seasons: seasons(
                    of: id,
                    count: season,
                    currentPremiere: episodes.first?.airstamp,
                    currentEpisodes: episodes.last?.number
                ),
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
