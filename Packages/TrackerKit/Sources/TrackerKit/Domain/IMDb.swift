import Foundation

enum IMDb {
    /// The title page for an IMDb identifier such as `tt4574334`, or `nil` if it isn't one.
    static func url(forTitle id: String?) -> URL? {
        guard let id, id.wholeMatch(of: /tt\d{5,}/) != nil else { return nil }
        return URL(string: "https://www.imdb.com/title/\(id)/")
    }
}
