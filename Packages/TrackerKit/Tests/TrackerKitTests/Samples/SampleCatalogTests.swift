#if DEBUG
    import Foundation
    import Testing

    @testable import TrackerKit

    @Suite("Sample catalog")
    struct SampleCatalogTests {
        private let catalog = SampleCatalog(
            referenceDate: .iso("2026-11-03T12:00:00Z"),
            calendar: .gregorian(timeZone: "America/New_York")
        )

        @Test func everySampleShowHasArtwork() {
            for show in catalog.allShows {
                #expect(show.posterURL.flatMap(SampleCatalog.artworkShowID(from:)) == show.id)
                #expect(show.thumbnailURL.flatMap(SampleCatalog.artworkShowID(from:)) == show.id)
            }
        }

        @Test func artworkURLsRoundTrip() throws {
            let url = try #require(SampleCatalog.artworkURL(forShowID: 1001))
            #expect(url.absoluteString == "sample-artwork://show/1001")
            #expect(SampleCatalog.artworkShowID(from: url) == 1001)
        }

        @Test func otherURLsAreNotSampleArtwork() throws {
            let poster = try #require(
                URL(string: "https://static.tvmaze.com/uploads/images/medium_portrait/1/1001.jpg"))
            #expect(SampleCatalog.artworkShowID(from: poster) == nil)
            let otherHost = try #require(URL(string: "sample-artwork://episode/1001"))
            #expect(SampleCatalog.artworkShowID(from: otherHost) == nil)
        }
    }
#endif
