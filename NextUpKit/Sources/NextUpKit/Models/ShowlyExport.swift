/// Mirrors the subset of a Showly (Android Trakt client) backup export NextUp
/// actually uses: the "My Shows" list, each entry already carrying a TMDB id.
/// Everything else in the export (watchlist, hidden, progress, movies, lists)
/// is out of v1 scope and simply ignored by Codable.
public struct ShowlyExport: Codable, Sendable {
    public let shows: ShowlySection

    public struct ShowlySection: Codable, Sendable {
        public let myShows: [ShowlyTrackedShow]

        enum CodingKeys: String, CodingKey {
            case myShows = "cH"
        }
    }
}

public struct ShowlyTrackedShow: Codable, Sendable {
    public let tmdbId: Int
    public let title: String

    enum CodingKeys: String, CodingKey {
        case tmdbId = "tmId"
        case title = "t"
    }
}
