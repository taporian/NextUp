import Foundation

/// Lets the widget refresh itself, so it stays current on days the app is never opened.
///
/// The widget used to only re-read whatever the app last wrote. Once an episode aired,
/// the show's *following* episode was unknown until someone opened the app, and the
/// "Updated" time sat on the last launch. This runs the app's own refresh steps on
/// unsaved copies of the tracked shows, so the two can never disagree about what airs
/// when.
public struct WidgetRefresher: Sendable {
    /// A snapshot younger than this is trusted as-is. It sits a little under the
    /// widget's hourly reload, so every scheduled reload fetches. An extra reload, such
    /// as the one the app asks for right after writing a fresh snapshot, doesn't.
    public static let staleAfter: TimeInterval = 50 * 60

    private let tmdbService: TMDBService
    private let airScheduleService: AirScheduleService
    private let posterSession: URLSession

    public init(tmdbService: TMDBService, airScheduleService: AirScheduleService, posterSession: URLSession = .shared) {
        self.tmdbService = tmdbService
        self.airScheduleService = airScheduleService
        self.posterSession = posterSession
    }

    public static func needsRefresh(_ snapshot: WidgetSnapshot?, now: Date = Date()) -> Bool {
        guard let snapshot else { return true }
        return now.timeIntervalSince(snapshot.generatedAt) >= staleAfter
    }

    public struct Result: Sendable {
        public let snapshot: WidgetSnapshot
        public let trackedShows: [TrackedShowRecord]
    }

    /// Returns nil when not a single show could be fetched (offline, TMDB down), so the
    /// caller keeps the snapshot it has. Writing a "fresh" one would stamp a new
    /// "Updated" time on old data. Shows whose fetch alone failed keep their cached
    /// episodes.
    @MainActor
    public func refresh(records: [TrackedShowRecord], previous: WidgetSnapshot?, now: Date = Date()) async -> Result? {
        guard !records.isEmpty else { return nil }
        let shows = records.map(TrackedShow.init(record:))
        let before = Dictionary(records.map { ($0.tmdbId, $0.lastRefreshedAt) }, uniquingKeysWith: { first, _ in first })
        // Every show still goes into the snapshot, since one that just ended can have
        // aired yesterday. Only those that can still get a new episode are fetched.
        let active = shows.filter(Self.canGetNewEpisodes)

        await airScheduleService.refreshSchedules(for: active, now: now)
        await tmdbService.refreshUpcomingEpisodes(for: active)

        let anyFetched = active.contains { $0.lastRefreshedAt != before[$0.tmdbId] ?? nil }
        guard anyFetched else { return nil }

        await airScheduleService.refreshEpisodeTimes(for: active, now: now)

        let snapshot = WidgetSnapshotBuilder.build(from: shows, now: now)
        let withPosters = await WidgetPosterLoader.attachPosters(to: snapshot, reusing: previous, session: posterSession)
        return Result(snapshot: withPosters, trackedShows: shows.map(\.record))
    }

    /// Ended and canceled shows never get another episode, so the hourly widget
    /// refresh skips them. That's about a quarter of a typical library. The app
    /// still checks them on launch, which catches a show that gets revived.
    static func canGetNewEpisodes(_ show: TrackedShow) -> Bool {
        show.status != "Ended" && show.status != "Canceled"
    }
}

/// When the widget's labels change on their own, without new data.
///
/// Every label ("Today", "Tomorrow", "In 3 days", which day an episode is grouped
/// under) is a whole-day comparison, so the only moments the picture can change are
/// local midnights. Supplying an entry for each lets WidgetKit flip them on time
/// instead of waiting for the next reload.
public enum WidgetTimelineSchedule {
    public static func entryDates(now: Date, days: Int = 2, calendar: Calendar = .current) -> [Date] {
        let startOfToday = calendar.startOfDay(for: now)
        let midnights = (1...max(1, days)).compactMap { calendar.date(byAdding: .day, value: $0, to: startOfToday) }
        return [now] + midnights
    }

    /// The next reload. Hourly keeps a newly announced episode, or a schedule change,
    /// at most about an hour late, which is well inside WidgetKit's daily budget.
    public static func nextReload(after now: Date) -> Date {
        now.addingTimeInterval(60 * 60)
    }
}
