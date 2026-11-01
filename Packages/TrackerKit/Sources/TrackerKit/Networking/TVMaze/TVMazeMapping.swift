import Foundation

extension ShowDetails {
    init(_ show: TVMazeShow) {
        // Prefer the streaming service when TVmaze lists one, since that's where people watch.
        let platform: Platform? =
            if let webChannel = show.webChannel {
                Platform(name: webChannel.name, kind: .streaming)
            } else if let network = show.network {
                Platform(name: network.name, kind: .network)
            } else {
                nil
            }

        self.init(
            id: show.id,
            name: show.name,
            platform: platform,
            runStatus: RunStatus(catalogValue: show.status),
            premieredYear: show.premiered.flatMap { Int($0.prefix(4)) },
            genres: show.genres ?? [],
            summary: show.summary.map(HTMLText.plainText(from:)).flatMap { $0.isEmpty ? nil : $0 },
            posterURL: (show.image?.original ?? show.image?.medium).flatMap(URL.secure(_:)),
            thumbnailURL: (show.image?.medium ?? show.image?.original).flatMap(URL.secure(_:)),
            webURL: show.url.flatMap(URL.secure(_:)),
            airingSlot: AiringSlot(
                show.schedule,
                timeZoneIdentifier: (show.network ?? show.webChannel)?.country?.timezone
            ),
            nextEpisode: show.embedded?.nextepisode.flatMap(Episode.init),
            previousEpisode: show.embedded?.previousepisode.flatMap(Episode.init)
        )
    }
}

extension AiringSlot {
    init?(_ schedule: TVMazeShow.Schedule?, timeZoneIdentifier: String?) {
        let weekdays = (schedule?.days ?? []).compactMap(Self.weekdayNumber(forEnglishName:))
        guard !weekdays.isEmpty else { return nil }
        let time = schedule?.time.flatMap { $0.isEmpty ? nil : $0 }
        self.init(weekdays: weekdays.sorted(), time: time, timeZoneIdentifier: timeZoneIdentifier)
    }

    static func weekdayNumber(forEnglishName name: String) -> Int? {
        let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        return names.firstIndex(of: name.lowercased()).map { $0 + 1 }
    }
}

extension Episode {
    init?(_ episode: TVMazeEpisode) {
        guard let airstamp = episode.airstamp.flatMap(Self.parseAirstamp) else { return nil }
        let airdate = episode.airdate ?? ""
        self.init(
            id: episode.id,
            name: episode.name ?? "",
            season: episode.season,
            number: episode.number,
            airstamp: airstamp,
            airdate: airdate,
            hasAirtime: !(episode.airtime ?? "").isEmpty,
            runtimeMinutes: episode.runtime
        )
    }

    static func parseAirstamp(_ value: String) -> Date? {
        try? Date(value, strategy: .iso8601)
    }
}

extension URL {
    /// TVmaze occasionally returns `http` links for resources that are served over HTTPS.
    /// Upgrading keeps App Transport Security happy without weakening it.
    static func secure(_ string: String) -> URL? {
        guard var components = URLComponents(string: string), components.host != nil else { return nil }
        if components.scheme == "http" { components.scheme = "https" }
        return components.url
    }
}

enum HTMLText {
    /// Converts the small HTML fragments TVmaze uses for summaries into plain text.
    static func plainText(from html: String) -> String {
        let withoutTags = html.replacing(/<[^>]+>/, with: "")
        // `&amp;` is decoded last so an escaped entity such as `&amp;lt;` becomes `&lt;`, not `<`.
        let entities = [
            ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"),
            ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " "), ("&amp;", "&"),
        ]
        let decoded = entities.reduce(withoutTags) { text, entity in
            text.replacing(entity.0, with: entity.1)
        }
        return decoded.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
