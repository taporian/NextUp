/// TMDB's `/tv/{id}/external_ids` response. Only the TVDB id matters here — it is the
/// key that matches a show to its TVmaze entry exactly, without name guessing.
public struct ExternalIds: Codable, Sendable {
    public let tvdbId: Int?

    public init(tvdbId: Int?) {
        self.tvdbId = tvdbId
    }
}
