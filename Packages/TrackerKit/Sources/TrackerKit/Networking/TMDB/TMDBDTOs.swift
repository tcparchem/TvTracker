import Foundation

// Wire types for the parts of the TMDB API the app reads.
// https://developer.themoviedb.org/reference/find-by-id
// https://developer.themoviedb.org/reference/tv-series-watch-providers

struct TMDBFindResponse: Decodable {
    struct Show: Decodable {
        var id: Int
    }

    var tvResults: [Show]

    enum CodingKeys: String, CodingKey {
        case tvResults = "tv_results"
    }
}

struct TMDBWatchProvidersResponse: Decodable {
    struct Region: Decodable {
        var link: String?
        var flatrate: [TMDBProvider]?
        var free: [TMDBProvider]?
        var ads: [TMDBProvider]?
        var buy: [TMDBProvider]?
        var rent: [TMDBProvider]?
    }

    var results: [String: Region]
}

struct TMDBProvider: Decodable {
    var providerID: Int
    var providerName: String
    var logoPath: String?
    var displayPriority: Int?

    enum CodingKeys: String, CodingKey {
        case providerID = "provider_id"
        case providerName = "provider_name"
        case logoPath = "logo_path"
        case displayPriority = "display_priority"
    }
}
