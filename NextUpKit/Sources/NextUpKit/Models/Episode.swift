import Foundation

/// Mirrors TMDB's episode summary shape (as embedded in `next_episode_to_air` /
/// `last_episode_to_air`). TMDB only provides a date, never a time of day.
public struct Episode: Codable, Identifiable, Hashable, Sendable {
    public let id: Int
    public let name: String?
    public let overview: String?
    public let airDate: String?
    public let episodeNumber: Int
    public let seasonNumber: Int
    public let runtime: Int?
    public let stillPath: String?

    public init(id: Int, name: String?, overview: String?, airDate: String?, episodeNumber: Int, seasonNumber: Int, runtime: Int?, stillPath: String?) {
        self.id = id
        self.name = name
        self.overview = overview
        self.airDate = airDate
        self.episodeNumber = episodeNumber
        self.seasonNumber = seasonNumber
        self.runtime = runtime
        self.stillPath = stillPath
    }

    public var airDateValue: Date? {
        guard let airDate else { return nil }
        return JSONDecoding.tmdbDateOnly.date(from: airDate)
    }
}
