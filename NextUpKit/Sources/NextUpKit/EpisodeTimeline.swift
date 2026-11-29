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
        history: [Int: [Episode]] = [:],
        now: Date = Date(),
        calendar: Calendar = .current,
        lookbackDays: Int = widgetLookbackDays
    ) -> [UpcomingEpisode] {
        let upcoming = trackedShows.compactMap(\.cachedUpcomingEpisode)
        // The cached last episode comes before its copy in the season history: it can
        // carry that episode's own air time, which the season list doesn't.
        let recent = trackedShows.compactMap(\.cachedRecentEpisode)
        let past = trackedShows.flatMap { show in
            (history[show.tmdbId] ?? []).compactMap { show.historyEpisode($0) }
        }
        return merge(recent: recent, history: past, upcoming: upcoming, now: now, calendar: calendar, lookbackDays: lookbackDays)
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
        history: [UpcomingEpisode] = [],
        upcoming: [UpcomingEpisode],
        now: Date,
        calendar: Calendar,
        lookbackDays: Int
    ) -> [UpcomingEpisode] {
        let inWindow = recent.filter { episode in
            guard let airDate = episode.airDateValue else { return false }
            return dayOffset(of: airDate, from: now, calendar: calendar) >= -lookbackDays
        }
        // Season history is past episodes only. Anything from today on is already
        // covered by the show's "next" episode, which knows more about it. (The cached
        // "last" episode is exempt: a US show's latest can land tomorrow, local time.)
        let historyInWindow = history.filter { episode in
            guard let airDate = episode.airDateValue else { return false }
            let offset = dayOffset(of: airDate, from: now, calendar: calendar)
            return offset >= -lookbackDays && offset <= 0
        }

        // A show can surface the same episode as "next to air", "last aired" and in its
        // season history around its air moment. Keep the first, most specific one.
        var seen: Set<String> = []
        return (upcoming + inWindow + historyInWindow)
            .filter { seen.insert("\($0.show.id)-\($0.episode.seasonNumber)-\($0.episode.episodeNumber)").inserted }
            .sorted(by: UpcomingEpisode.isOrderedBefore)
    }

    private static func dayOffset(of date: Date, from now: Date, calendar: Calendar) -> Int {
        let startOfToday = calendar.startOfDay(for: now)
        let startOfDate = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: startOfToday, to: startOfDate).day ?? Int.min
    }
}
