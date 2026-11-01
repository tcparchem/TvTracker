import Foundation

// Wire formats for https://www.tvmaze.com/api. Only the fields the app uses are decoded, and
// everything not guaranteed by the API is optional so a sparse record never fails a whole response.

struct TVMazeSearchResult: Decodable {
    var show: TVMazeShow
}

struct TVMazeShow: Decodable {
    struct Schedule: Decodable {
        var time: String?
        var days: [String]?
    }

    struct Channel: Decodable {
        var name: String
        var country: Country?
    }

    struct Country: Decodable {
        var timezone: String?
    }

    struct Image: Decodable {
        var medium: String?
        var original: String?
    }

    struct Externals: Decodable {
        var imdb: String?
    }

    struct Embedded: Decodable {
        var nextepisode: TVMazeEpisode?
        var previousepisode: TVMazeEpisode?
        var seasons: [TVMazeSeason]?
    }

    var id: Int
    var name: String
    var url: String?
    var status: String?
    var premiered: String?
    var genres: [String]?
    var summary: String?
    var schedule: Schedule?
    var network: Channel?
    var webChannel: Channel?
    var image: Image?
    var externals: Externals?
    var embedded: Embedded?

    enum CodingKeys: String, CodingKey {
        case id, name, url, status, premiered, genres, summary, schedule, network, webChannel, image, externals
        case embedded = "_embedded"
    }
}

struct TVMazeEpisode: Decodable {
    var id: Int
    var name: String?
    var season: Int?
    var number: Int?
    var airdate: String?
    var airtime: String?
    var airstamp: String?
    var runtime: Int?
    var summary: String?
    var image: TVMazeShow.Image?
}

struct TVMazeSeason: Decodable {
    var id: Int
    var number: Int?
    var name: String?
    var episodeOrder: Int?
    var premiereDate: String?
    var endDate: String?
}
