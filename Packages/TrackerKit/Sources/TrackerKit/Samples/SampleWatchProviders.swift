#if DEBUG
    import Foundation

    /// Made-up streaming offers for the sample shows, for previews and UI tests.
    public struct SampleWatchProviders: WatchProviderCatalog {
        public init() {}

        public func availability(imdbID: String, region: String) async throws(CatalogError) -> WatchAvailability? {
            let appleTV = WatchProvider(id: 350, name: "Apple TV+")
            let netflix = WatchProvider(id: 8, name: "Netflix")
            let tubi = WatchProvider(id: 73, name: "Tubi")
            let amazon = WatchProvider(id: 10, name: "Amazon Video")
            let itunes = WatchProvider(id: 2, name: "Apple TV Store")
            let link = URL(string: "https://www.themoviedb.org/tv/\(imdbID)/watch?locale=\(region)")
            return switch imdbID {
            case "tt9901001":
                WatchAvailability(region: region, link: link, stream: [appleTV], buy: [itunes])
            case "tt9901004":
                WatchAvailability(region: region, link: link)
            default:
                WatchAvailability(
                    region: region,
                    link: link,
                    stream: [netflix],
                    free: [tubi],
                    buy: [amazon, itunes],
                    rent: [amazon]
                )
            }
        }
    }
#endif
