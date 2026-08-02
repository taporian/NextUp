import Foundation

public enum WidgetSnapshotBuilder {
    /// Rows the largest widget family can render. Every per-bucket cap below is
    /// sized against this, since no family shows more than this many episodes.
    public static let maxRows = 6
    /// Most yesterday episodes any family allots rows to.
    public static let maxYesterday = 2

    /// Upper bound on episodes carried in a snapshot.
    public static let defaultLimit = maxYesterday + maxRows * 3

    /// Builds the widget snapshot from cached tracked-show data — no network call.
    ///
    /// Deliberately keeps a slice of *each* day bucket rather than a flat
    /// chronological prefix: a busy yesterday would otherwise consume the whole
    /// snapshot and leave `WidgetRowAllocator` nothing from today or later to
    /// promote. The allocator does the real trimming once the family (and so the
    /// row count) is known at render time.
    public static func build(from trackedShows: [TrackedShow], now: Date = Date(), limit: Int = defaultLimit) -> WidgetSnapshot {
        let sorted = EpisodeTimeline.episodes(for: trackedShows, now: now)

        var yesterday: [UpcomingEpisode] = []
        var rest: [UpcomingEpisode] = []

        for episode in sorted {
            guard let airDate = episode.episode.airDateValue else { continue }
            if DayBucket.bucket(for: airDate, now: now) == .yesterday {
                yesterday.append(episode)
            } else {
                rest.append(episode)
            }
        }

        // Yesterday keeps its *latest* episodes, matching how the allocator trims it,
        // and only the rows it actually uses — an empty yesterday reserves nothing.
        let keptYesterday = Array(yesterday.suffix(maxYesterday))
        let kept = keptYesterday + rest.prefix(max(0, limit - keptYesterday.count))
        return WidgetSnapshot(generatedAt: now, episodes: kept.map(\.widgetEpisode))
    }
}
