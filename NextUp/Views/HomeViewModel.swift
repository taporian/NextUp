import Foundation
import NextUpKit

@Observable
@MainActor
final class HomeViewModel {
    private(set) var dayGroups: [DayGroup] = []
    private(set) var isLoading = false
    /// Persisted across launches: without this, the toolbar's "Updated …" text is nil
    /// (and so invisible) on every open until the silent launch refresh completes —
    /// it should instead keep showing the previous time until a new one replaces it.
    private(set) var lastRefreshedAt: Date? {
        didSet { UserDefaults.standard.set(lastRefreshedAt, forKey: Self.lastRefreshedAtKey) }
    }
    /// False until the cache has been read once. Without it the first frame renders
    /// with empty groups and no load in flight, flashing "Nothing Upcoming" before
    /// the real list appears.
    private(set) var hasLoadedCache = false

    private let tmdbService: TMDBService
    private let airScheduleService: AirScheduleService
    private static let lastRefreshedAtKey = "homeLastRefreshedAt"

    init(tmdbService: TMDBService, airScheduleService: AirScheduleService) {
        self.tmdbService = tmdbService
        self.airScheduleService = airScheduleService
        self.lastRefreshedAt = UserDefaults.standard.object(forKey: Self.lastRefreshedAtKey) as? Date
    }

    /// Paints instantly from each show's last-cached TMDB data, no network call.
    func loadCached(trackedShows: [TrackedShow]) {
        rebuildDayGroups(from: trackedShows)
        hasLoadedCache = true
    }

    /// Refreshes every tracked show against TMDB, then rebuilds from the (now
    /// updated) cache — so a show whose fetch failed simply keeps showing its
    /// last known data instead of the whole list going blank.
    ///
    /// `showsProgress` is false for the automatic refresh on launch: the list is
    /// already painted from cache by then, so flashing the toolbar spinner every time
    /// the app opens is noise. An explicit tap passes true and does show it.
    func refresh(trackedShows: [TrackedShow], showsProgress: Bool = true) async {
        guard !trackedShows.isEmpty else {
            dayGroups = []
            return
        }
        if showsProgress { isLoading = true }
        // Broadcast slots first: they decide which local day an episode lands on, so
        // resolving them before the TMDB pass keeps grouping right on the same refresh.
        // Cached per show and rarely re-checked, so this is usually a no-op.
        await airScheduleService.refreshSchedules(for: trackedShows)
        _ = await tmdbService.refreshUpcomingEpisodes(for: trackedShows)
        // Then each nearby episode's own time, which needs the dates TMDB just stored:
        // a special or a moved slot otherwise shows the show's usual time.
        await airScheduleService.refreshEpisodeTimes(for: trackedShows)
        rebuildDayGroups(from: trackedShows)
        await WidgetService.refreshSnapshot(from: trackedShows)
        lastRefreshedAt = Date()
        if showsProgress { isLoading = false }
    }

    /// The group the list should open at: today's, or the next one after it if
    /// nothing airs today. Everything before it is past week, reachable by scrolling up.
    var focusGroupId: String? {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: Date())
        let firstCurrentOrFuture = dayGroups.first { group in
            guard let airDate = group.episodes.first?.airDateValue else { return false }
            return calendar.startOfDay(for: airDate) >= startOfToday
        }
        return (firstCurrentOrFuture ?? dayGroups.first)?.id
    }

    private func rebuildDayGroups(from trackedShows: [TrackedShow]) {
        let episodes = EpisodeTimeline.episodes(for: trackedShows, lookbackDays: EpisodeTimeline.appLookbackDays)
        dayGroups = DayGrouping.group(episodes)
    }
}
