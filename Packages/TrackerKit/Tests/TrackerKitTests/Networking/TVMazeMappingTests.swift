import Foundation
import Testing

@testable import TrackerKit

@Suite("TVmaze mapping")
struct TVMazeMappingTests {
    private func decodeShow(_ fixture: String) throws -> ShowDetails {
        ShowDetails(try JSONDecoder().decode(TVMazeShow.self, from: Fixture.data(fixture)))
    }

    @Test func streamingShowWithOnlyAPreviousEpisode() throws {
        let show = try decodeShow("show-severance")

        #expect(show.id == 44933)
        #expect(show.name == "Severance")
        #expect(show.platform == Platform(name: "Apple TV", kind: .streaming))
        #expect(show.runStatus == .running)
        #expect(show.premieredYear == 2022)
        #expect(show.genres == ["Drama", "Science-Fiction", "Mystery"])
        #expect(show.posterURL?.absoluteString.contains("original_untouched") == true)
        #expect(show.thumbnailURL?.absoluteString.contains("medium_portrait") == true)
        #expect(show.posterURL?.scheme == "https")
        #expect(show.webURL == URL(string: "https://www.tvmaze.com/shows/44933/severance"))
        #expect(show.summary?.hasPrefix("Mark Scout leads a team") == true)
        #expect(show.summary?.contains("<p>") == false)
        #expect(show.airingSlot == AiringSlot(weekdays: [6], time: nil, timeZoneIdentifier: nil))
        #expect(show.nextEpisode == nil)

        let previous = try #require(show.previousEpisode)
        #expect(previous.code == "S2 E10")
        #expect(previous.name == "Cold Harbor")
        #expect(previous.airdate == "2025-03-21")
        #expect(previous.airstamp == .iso("2025-03-21T12:00:00Z"))
        #expect(!previous.hasAirtime)
        #expect(previous.runtimeMinutes == 75)
    }

    @Test func showWithAnUpcomingEpisode() throws {
        let show = try decodeShow("show-kardashians")

        #expect(show.platform == Platform(name: "Hulu", kind: .streaming))
        #expect(show.airingSlot?.timeZoneIdentifier == "America/New_York")
        let next = try #require(show.nextEpisode)
        #expect(next.code == "S8 E5")
        #expect(next.airdate == "2026-11-05")
        #expect(next.airstamp == .iso("2026-11-05T17:00:00Z"))
        #expect(show.previousEpisode != nil)
    }

    @Test func searchResultsPreferNetworkWhenThereIsNoStreamingService() throws {
        let results = try JSONDecoder().decode(
            [TVMazeSearchResult].self,
            from: Fixture.data("search-the-last-of-us")
        )
        let shows = results.map { ShowDetails($0.show) }

        #expect(shows.map(\.name) == ["The Last of Us", "Making of: The Last of Us"])
        #expect(shows[0].platform == Platform(name: "HBO", kind: .network))
        #expect(shows[1].platform == Platform(name: "HBO Max", kind: .streaming))
    }

    @Test func finishedShowListsEverySeasonAndItsIMDbID() throws {
        let show = try decodeShow("show-stranger-things-seasons")

        #expect(show.runStatus == .ended)
        #expect(show.imdbID == "tt4574334")
        #expect(show.imdbURL == URL(string: "https://www.imdb.com/title/tt4574334/"))
        #expect(show.seasons.map(\.number) == [1, 2, 3, 4, 5])
        #expect(
            show.seasons.first
                == SeasonSummary(
                    id: 9601,
                    number: 1,
                    name: "Stranger Things",
                    episodeCount: 8,
                    premiereDate: "2016-07-15",
                    endDate: "2016-07-15"
                ))
        #expect(show.nextEpisode == nil)
    }

    @Test func seasonEpisodesMapForTheGuide() throws {
        let episodes = try JSONDecoder().decode([TVMazeEpisode].self, from: Fixture.data("season-9601-episodes"))
            .map(GuideEpisode.init)

        #expect(episodes.count == 8)
        let first = try #require(episodes.first)
        #expect(first.name == "Chapter One: The Vanishing of Will Byers")
        #expect(first.season == 1)
        #expect(first.number == 1)
        #expect(first.airdate == "2016-07-15")
        #expect(first.airstamp != nil)
        #expect(first.summary?.contains("<p>") == false)
        #expect(first.summary?.isEmpty == false)
        #expect(first.imageURL?.scheme == "https")
        #expect(first.shortCode == "E1")
        #expect(first.scheduled?.code == "S1 E1")
    }

    @Test(arguments: [
        (String?.some("tt0903747"), true),
        ("tt12", false),
        ("nm0000123", false),
        ("tt0903747/reviews", false),
        (nil, false),
    ])
    func imdbIdentifiersAreValidated(id: String?, isValid: Bool) {
        #expect((IMDb.url(forTitle: id) != nil) == isValid)
    }

    @Test func specialsHaveNoNumber() {
        let special = GuideEpisode.sample(id: 1, number: nil)
        #expect(special.shortCode == "Special")
        #expect(SeasonSummary(id: 1, number: nil, name: "Holiday Specials").title == "Holiday Specials")
        #expect(SeasonSummary(id: 1, number: 3).title == "Season 3")
    }

    @Test func sparseShowDecodes() throws {
        let json = Data(#"{"id": 7, "name": "Mystery"}"#.utf8)
        let show = ShowDetails(try JSONDecoder().decode(TVMazeShow.self, from: json))

        #expect(show.id == 7)
        #expect(show.platform == nil)
        #expect(show.runStatus == .unknown)
        #expect(show.airingSlot == nil)
        #expect(show.posterURL == nil)
        #expect(show.summary == nil)
    }

    @Test func episodeWithoutAirstampIsDropped() {
        let episode = TVMazeEpisode(id: 1, name: "TBA", season: 1, number: 1, airdate: nil, airtime: nil, airstamp: nil)
        #expect(Episode(episode) == nil)
    }

    @Test(arguments: [
        ("RUNNING", RunStatus.running),
        ("Ended", .ended),
        ("To Be Determined", .toBeDetermined),
        ("In Development", .inDevelopment),
        ("Something New", .unknown),
    ])
    func runStatus(catalogValue: String, expected: RunStatus) {
        #expect(RunStatus(catalogValue: catalogValue) == expected)
    }

    @Test func insecureURLsAreUpgraded() {
        #expect(URL.secure("http://static.tvmaze.com/a.jpg")?.absoluteString == "https://static.tvmaze.com/a.jpg")
        #expect(URL.secure("not a url") == nil)
    }
}

@Suite("HTML text")
struct HTMLTextTests {
    @Test func stripsTagsAndDecodesEntities() {
        let html = "<p>Tom &amp; Jerry&#39;s <b>big</b> &quot;day&quot;&nbsp;out</p>\n"
        #expect(HTMLText.plainText(from: html) == #"Tom & Jerry's big "day" out"#)
    }

    @Test func doesNotDoubleDecode() {
        #expect(HTMLText.plainText(from: "a &amp;lt; b") == "a &lt; b")
    }
}
