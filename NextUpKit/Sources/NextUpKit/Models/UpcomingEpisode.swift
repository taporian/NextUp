/// A show's `next_episode_to_air` flattened with its parent show, for display
/// in a single aggregated upcoming-episodes list (Home screen and widget).
public struct UpcomingEpisode: Identifiable, Hashable, Sendable {
    public let show: Show
    public let episode: Episode

    public init(show: Show, episode: Episode) {
        self.show = show
        self.episode = episode
    }

    public var id: Int { episode.id }
}
