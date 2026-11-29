import Foundation

/// A show's episode flattened with its parent show, for display in a single aggregated
/// list (Home screen and widget).
///
/// Carries the show's broadcast slot alongside the episode so `airDateValue` can be a
/// real instant rather than a bare calendar day. Both are optional: when unknown, the
/// air date stays a plain local day, which sorts ahead of timed episodes on the same day.
public struct UpcomingEpisode: Identifiable, Hashable, Sendable {
    public let show: Show
    public let episode: Episode
    public let airTime: String?
    public let airTimeZone: String?

    public init(show: Show, episode: Episode, airTime: String? = nil, airTimeZone: String? = nil) {
        self.show = show
        self.episode = episode
        self.airTime = airTime
        self.airTimeZone = airTimeZone
    }

    /// Show, season and episode together. `episode.id` alone isn't unique here: an
    /// episode rebuilt from a show's cache carries the show's id, so it could collide
    /// with a real episode id from another show's history.
    public var id: String { "\(show.id)-\(episode.seasonNumber)-\(episode.episodeNumber)" }

    /// Prefer this over `episode.airDateValue` — it accounts for the show's air time and
    /// timezone, so every downstream rule works in the viewer's local time.
    public var airDateValue: Date? {
        guard let airDate = episode.airDate else { return nil }
        return AirDateResolver.resolve(airDate: airDate, airTime: airTime, timeZoneIdentifier: airTimeZone)
    }

    /// Whether a real broadcast time is known, as opposed to a bare calendar day.
    public var hasKnownAirTime: Bool {
        airTime.map { !$0.isEmpty } ?? false
    }

    /// The air time in the viewer's own timezone, e.g. "4:00 AM" — or nil when no real
    /// time is known, in which case the UI shows nothing rather than a made-up time.
    public var airTimeText: String? {
        guard hasKnownAirTime, let airDateValue else { return nil }
        return airDateValue.formatted(date: .omitted, time: .shortened)
    }
}
