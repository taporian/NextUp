/// Mirrors the subset of TMDB's `/tv/{id}` response NextUp actually needs.
/// `Codable` ignores the many TMDB fields we don't care about.
public struct Show: Codable, Identifiable, Hashable, Sendable {
    public let id: Int
    public let name: String
    public let posterPath: String?
    public let status: String?
    public let networks: [Network]
    public let nextEpisodeToAir: Episode?
    public let lastEpisodeToAir: Episode?

    public init(id: Int, name: String, posterPath: String?, status: String?, networks: [Network], nextEpisodeToAir: Episode?, lastEpisodeToAir: Episode?) {
        self.id = id
        self.name = name
        self.posterPath = posterPath
        self.status = status
        self.networks = networks
        self.nextEpisodeToAir = nextEpisodeToAir
        self.lastEpisodeToAir = lastEpisodeToAir
    }
}
