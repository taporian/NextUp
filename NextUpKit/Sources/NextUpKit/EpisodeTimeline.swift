import Foundation

/// Builds the episode list the Home screen and widget both render.
///
/// TMDB's `next_episode_to_air` is strictly in the future, so an episode disappears
/// the instant it airs. Pairing it with `last_episode_to_air` lets the timeline reach
/// backwards — but only within `lookbackDays`, so a show that last aired months ago
/// contributes nothing and the list never leads with stale history.
///
/// Note the ceiling on history: TMDB's show endpoint exposes only the single most
/// recent episode per show, so a wider window surfaces at most one past episode per
/// show. That covers weekly shows, which is nearly all of them.
public enum EpisodeTimeline {
    /// The widget can't scroll, so it reaches back only to yesterday.
    public static let widgetLookbackDays = 1
    /// The Home screen scrolls, so it keeps the past week within reach.
    public static let appLookbackDays = 7

    public static func episodes(
        for trackedShows: [TrackedShow],
        now: Date = Date(),
        calendar: Calendar = .current,
        lookbackDays: Int = widgetLookbackDays
    ) -> [UpcomingEpisode] {
        let recent = trackedShows.compactMap(\.cachedRecentEpisode)
        let upcoming = trackedShows.compactMap(\.cachedUpcomingEpisode)
        return merge(recent: recent, upcoming: upcoming, now: now, calendar: calendar, lookbackDays: lookbackDays)
    }

    public static func episodes(
        from shows: [Show],
        now: Date = Date(),
        calendar: Calendar = .current,
        lookbackDays: Int = widgetLookbackDays
    ) -> [UpcomingEpisode] {
        let recent = shows.compactMap { show in
            show.lastEpisodeToAir.map { UpcomingEpisode(show: show, episode: $0) }
        }
        let upcoming = shows.compactMap { show in
            show.nextEpisodeToAir.map { UpcomingEpisode(show: show, episode: $0) }
        }
        return merge(recent: recent, upcoming: upcoming, now: now, calendar: calendar, lookbackDays: lookbackDays)
    }

    private static func merge(
        recent: [UpcomingEpisode],
        upcoming: [UpcomingEpisode],
        now: Date,
        calendar: Calendar,
        lookbackDays: Int
    ) -> [UpcomingEpisode] {
        let inWindow = recent.filter { episode in
            guard let airDate = episode.episode.airDateValue else { return false }
            return dayOffset(of: airDate, from: now, calendar: calendar) >= -lookbackDays
        }

        // A show can surface the same episode as both "last aired" and "next to air"
        // around its air moment; keep one entry per show/season/episode.
        var seen: Set<String> = []
        return (inWindow + upcoming)
            .filter { seen.insert("\($0.show.id)-\($0.episode.seasonNumber)-\($0.episode.episodeNumber)").inserted }
            .sorted(by: UpcomingEpisode.isOrderedBefore)
    }

    private static func dayOffset(of date: Date, from now: Date, calendar: Calendar) -> Int {
        let startOfToday = calendar.startOfDay(for: now)
        let startOfDate = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: startOfToday, to: startOfDate).day ?? Int.min
    }
}
