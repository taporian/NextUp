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
}
