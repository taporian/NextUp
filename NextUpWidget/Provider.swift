import WidgetKit
import NextUpKit

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> NextUpEntry {
        NextUpEntry(date: Date(), episodes: Self.placeholderEpisodes)
    }

    func getSnapshot(in context: Context, completion: @escaping (NextUpEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : currentEntry())
    }

    /// The widget's own refresh, so it stays current on days the app isn't opened.
    /// Same TMDB token, same services and same steps as the app's refresh.
    private static let refresher: WidgetRefresher = {
        let apiClient = APIClient(bearerToken: Secrets.tmdbAPIReadAccessToken)
        return WidgetRefresher(
            tmdbService: TMDBService(apiClient: apiClient),
            airScheduleService: AirScheduleService(apiClient: apiClient)
        )
    }()

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextUpEntry>) -> Void) {
        Task { @MainActor in
            let now = Date()
            let snapshot = await Self.freshSnapshot(now: now)

            // One entry now and one at each coming midnight, so "Today", "Tomorrow" and
            // the day groups turn over on time rather than at the next reload.
            let entries = WidgetTimelineSchedule.entryDates(now: now).map { date in
                NextUpEntry(date: date, episodes: snapshot?.episodes ?? [], generatedAt: snapshot?.generatedAt)
            }
            completion(Timeline(entries: entries, policy: .after(WidgetTimelineSchedule.nextReload(after: now))))
        }
    }

    /// The stored snapshot, refreshed from the network first when it's stale. Any
    /// failure falls back to the stored one, so a bad connection never blanks the widget.
    @MainActor
    private static func freshSnapshot(now: Date) async -> WidgetSnapshot? {
        let stored = WidgetSnapshotStore.read()
        guard WidgetRefresher.needsRefresh(stored, now: now),
              // Absent until the app has run once with this version.
              let records = WidgetSnapshotStore.readTrackedShows(),
              let result = await refresher.refresh(records: records, previous: stored, now: now) else {
            return stored
        }

        // The app may have written its own snapshot while this one was fetching. Its
        // copy reflects any shows just added or removed, so it wins.
        if let latest = WidgetSnapshotStore.read(), latest.generatedAt > (stored?.generatedAt ?? .distantPast) {
            return latest
        }
        WidgetSnapshotStore.write(result.snapshot)
        WidgetSnapshotStore.writeTrackedShows(result.trackedShows)
        return result.snapshot
    }

    /// Reads the snapshot the main app (or the widget's own last refresh) shared via
    /// App Group defaults. No network call, for the gallery preview and placeholder.
    private func currentEntry() -> NextUpEntry {
        let snapshot = WidgetSnapshotStore.read()
        return NextUpEntry(date: Date(), episodes: snapshot?.episodes ?? [], generatedAt: snapshot?.generatedAt)
    }

    private static let placeholderEpisodes: [WidgetEpisode] = [
        WidgetEpisode(id: 1, showName: "Show Title", posterPath: nil, networkName: "Network", seasonNumber: 1, episodeNumber: 1, episodeName: "Episode Name", airDate: "2026-01-01")
    ]
}
