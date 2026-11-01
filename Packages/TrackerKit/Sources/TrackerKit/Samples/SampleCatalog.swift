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
            ]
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
                    return result
                }
        }

        public func show(id: Int) async throws(CatalogError) -> ShowDetails {
            guard let show = allShows.first(where: { $0.id == id }) else { throw .notFound }
            return show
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
            let nextEpisode: Episode? = daysFromNow.flatMap { days in
                guard let day = calendar.date(byAdding: .day, value: days, to: today) else { return nil }
                // Date-only releases are pinned to noon so the published date is the same everywhere.
                let airstamp = calendar.date(bySettingHour: hour ?? 12, minute: 0, second: 0, of: day) ?? day
                return Episode(
                    id: id * 100 + number,
                    name: "Chapter \(number)",
                    season: season,
                    number: number,
                    airstamp: airstamp,
                    airdate: Self.airdate(for: day, calendar: calendar),
                    hasAirtime: hour != nil,
                    runtimeMinutes: 50
                )
            }
            let previousDay = calendar.date(byAdding: .day, value: (daysFromNow ?? 0) - 7, to: today) ?? today
            let previousEpisode = Episode(
                id: id * 100 + number - 1,
                name: "Chapter \(number - 1)",
                season: season,
                number: number - 1,
                airstamp: calendar.date(bySettingHour: hour ?? 12, minute: 0, second: 0, of: previousDay)
                    ?? previousDay,
                airdate: Self.airdate(for: previousDay, calendar: calendar),
                hasAirtime: hour != nil,
                runtimeMinutes: 50
            )
            let weekday = calendar.component(.weekday, from: nextEpisode?.airstamp ?? previousEpisode.airstamp)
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
                previousEpisode: previousEpisode
            )
        }

        private static func airdate(for day: Date, calendar: Calendar) -> String {
            let components = calendar.dateComponents([.year, .month, .day], from: day)
            return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
        }
    }
#endif
