import Foundation
import SwiftData

/// The local, on-device list of shows the user tracks. Since there is no free
/// write-sync API to any tracker, this is the app's actual source of truth —
/// seeded by importing a Showly export and maintained manually afterward.
@Model
public final class TrackedShow {
    @Attribute(.unique) public var tmdbId: Int
    public var title: String
    public var dateAdded: Date

    public var posterPath: String?
    public var status: String?
    public var networkName: String?
    public var lastRefreshedAt: Date?

    /// Broadcast slot, from TVmaze — the air time TMDB never provides. Both are nil for
    /// shows with no real broadcast time (most streaming), in which case air dates stay
    /// plain calendar days. `airScheduleCheckedAt` records the last lookup attempt,
    /// successful or not, so a show without a time isn't re-queried on every refresh.
    public var tvdbId: Int?
    /// TVmaze's own id, needed to ask for a single episode's air time.
    public var tvmazeId: Int?
    public var airTime: String?
    public var airTimeZone: String?
    public var airScheduleCheckedAt: Date?

    public var nextEpisodeName: String?
    public var nextEpisodeAirDate: String?
    public var nextEpisodeSeason: Int?
    public var nextEpisodeNumber: Int?
    public var nextEpisodeStillPath: String?
    /// The next episode's *own* broadcast time, when it differs from (or confirms) the
    /// show's usual slot — a special or a schedule move. Cleared whenever the episode
    /// it belongs to changes, so it can never be applied to the wrong episode.
    public var nextEpisodeAirTime: String?

    /// The most recently aired episode. Kept so the timeline can reach back a day —
    /// TMDB's `next_episode_to_air` is strictly future, so without this an episode
    /// vanishes the moment it airs.
    public var lastEpisodeName: String?
    public var lastEpisodeAirDate: String?
    public var lastEpisodeSeason: Int?
    public var lastEpisodeNumber: Int?
    public var lastEpisodeStillPath: String?
    public var lastEpisodeAirTime: String?

    public init(tmdbId: Int, title: String, dateAdded: Date = Date()) {
        self.tmdbId = tmdbId
        self.title = title
        self.dateAdded = dateAdded
    }
}
