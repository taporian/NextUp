import Foundation

public struct Endpoint: Sendable {
    public let path: String
    public let method: HTTPMethod
    public let queryItems: [URLQueryItem]

    public init(path: String, method: HTTPMethod = .get, queryItems: [URLQueryItem] = []) {
        self.path = path
        self.method = method
        self.queryItems = queryItems
    }
}

extension Endpoint {
    /// TMDB `/tv/{id}` — show details including `next_episode_to_air` and `last_episode_to_air`.
    public static func tvShowDetails(tmdbId: Int) -> Endpoint {
        Endpoint(path: "/3/tv/\(tmdbId)")
    }

    /// TMDB `/tv/{id}/external_ids` — used to get the TVDB id, which is how a show is
    /// matched to TVmaze for its air time.
    public static func tvShowExternalIds(tmdbId: Int) -> Endpoint {
        Endpoint(path: "/3/tv/\(tmdbId)/external_ids")
    }

    /// TMDB `/tv/{id}/season/{s}/episode/{e}` with its credits: the episode detail sheet.
    public static func tvEpisodeDetails(tmdbId: Int, season: Int, episode: Int) -> Endpoint {
        Endpoint(path: "/3/tv/\(tmdbId)/season/\(season)/episode/\(episode)", queryItems: [URLQueryItem(name: "append_to_response", value: "credits")])
    }

    /// TMDB `/tv/{id}` with content ratings: show-level context for the episode sheet.
    public static func tvShowSummary(tmdbId: Int) -> Endpoint {
        Endpoint(path: "/3/tv/\(tmdbId)", queryItems: [URLQueryItem(name: "append_to_response", value: "content_ratings")])
    }

    /// TMDB `/person/{id}/external_ids`: a cast member's IMDb id, looked up on click.
    public static func personExternalIds(personId: Int) -> Endpoint {
        Endpoint(path: "/3/person/\(personId)/external_ids")
    }

    /// TMDB `/tv/{id}/season/{n}`: every episode of a season, for history further back
    /// than the single `last_episode_to_air` the show endpoint gives.
    public static func tvSeason(tmdbId: Int, season: Int) -> Endpoint {
        Endpoint(path: "/3/tv/\(tmdbId)/season/\(season)")
    }

    /// TMDB `/tv/{id}/season/{s}/episode/{e}/external_ids`: an episode's IMDb id,
    /// looked up when its rating is clicked.
    public static func tvEpisodeExternalIds(tmdbId: Int, season: Int, episode: Int) -> Endpoint {
        Endpoint(path: "/3/tv/\(tmdbId)/season/\(season)/episode/\(episode)/external_ids")
    }
}
