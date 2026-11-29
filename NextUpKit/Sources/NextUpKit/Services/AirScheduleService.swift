import Foundation
import SwiftData

/// Fills in each tracked show's broadcast slot: TMDB id → TVDB id (TMDB) → air time and
/// timezone (TVmaze).
///
/// A show's slot almost never changes, so results are cached on `TrackedShow` and only
/// re-checked occasionally. Failures and "TVmaze has no time for this one" are cached
/// too — otherwise every launch would re-query every streaming show forever.
public struct AirScheduleService: Sendable {
    /// How long a looked-up slot is trusted before checking again.
    private static let recheckInterval: TimeInterval = 30 * 24 * 60 * 60

    private let apiClient: APIClient
    private let tvMazeService: TVMazeService

    public init(apiClient: APIClient, tvMazeService: TVMazeService = TVMazeService()) {
        self.apiClient = apiClient
        self.tvMazeService = tvMazeService
    }

    /// Looks up any show whose slot has never been fetched or has gone stale, and writes
    /// the results back. Network work happens off the main actor; the `TrackedShow`
    /// mutations happen on it, since SwiftData models belong to their context.
    @MainActor
    public func refreshSchedules(for trackedShows: [TrackedShow], now: Date = Date()) async {
        let pending = trackedShows.filter { needsLookup($0, now: now) }
        guard !pending.isEmpty else { return }

        let results = await lookUp(tmdbIds: pending.map(\.tmdbId))

        for show in pending {
            // No result means the lookup failed (offline, or TVmaze's rate limit when
            // many shows are added at once). Left unstamped, so the next refresh tries
            // again rather than leaving a new show without its air time for a month.
            guard let result = results[show.tmdbId] else { continue }
            show.tvdbId = result.tvdbId
            show.tvmazeId = result.match?.tvmazeId
            show.airTime = result.match?.schedule?.time
            show.airTimeZone = result.match?.schedule?.timeZoneIdentifier
            // Stamped even when there was nothing to find (most streaming shows), so a
            // show without a time isn't asked about again on every refresh.
            show.airScheduleCheckedAt = now
        }
    }

    private func needsLookup(_ show: TrackedShow, now: Date) -> Bool {
        guard let checkedAt = show.airScheduleCheckedAt else { return true }
        // A timed show looked up before TVmaze ids were stored has no way to fetch its
        // episodes' own times. Look it up again once rather than wait out the interval.
        if show.tvmazeId == nil, let airTime = show.airTime, !airTime.isEmpty { return true }
        return now.timeIntervalSince(checkedAt) > Self.recheckInterval
    }

    private struct Lookup: Sendable {
        let tvdbId: Int?
        let match: TVMazeService.ShowMatch?
    }

    private func lookUp(tmdbIds: [Int]) async -> [Int: Lookup] {
        await withTaskGroup(of: (Int, Lookup?).self) { group in
            for tmdbId in tmdbIds {
                group.addTask {
                    guard let externalIds = try? await apiClient.send(Endpoint.tvShowExternalIds(tmdbId: tmdbId)) as ExternalIds else {
                        return (tmdbId, nil)  // failed: retried next refresh
                    }
                    // No TVDB id is a real answer: there's nothing to match on TVmaze.
                    guard let tvdbId = externalIds.tvdbId else {
                        return (tmdbId, Lookup(tvdbId: nil, match: nil))
                    }
                    // A failed request (rate limit, offline) is not "no air time". Report
                    // nothing, so the show keeps the slot it had instead of losing it.
                    let match: TVMazeService.ShowMatch?
                    do {
                        match = try await tvMazeService.lookUpShow(tvdbId: tvdbId)
                    } catch {
                        return (tmdbId, nil)
                    }
                    return (tmdbId, Lookup(tvdbId: tvdbId, match: match))
                }
            }

            var results: [Int: Lookup] = [:]
            for await (tmdbId, lookup) in group {
                if let lookup { results[tmdbId] = lookup }
            }
            return results
        }
    }

    // MARK: - Per-episode times

    /// Episodes this many days either side of today get their own time checked.
    /// Anything further out isn't on any screen as a time yet, and leaving it out keeps
    /// each refresh well inside TVmaze's limit of 20 requests per 10 seconds.
    static let episodeTimeWindowDays = (past: 2, future: 10)

    /// Most shows asked about in one refresh, nearest episodes first. A cap on top of
    /// the window, in case a busy week has more timed shows than the rate limit allows.
    static let maxEpisodeTimeLookups = 15

    /// Replaces each nearby episode's time with the one TVmaze lists for *that
    /// episode*, so a special, a double bill or a moved slot shows its real time
    /// rather than the show's usual one.
    ///
    /// Run it after the TMDB refresh, because it matches on the dates TMDB just
    /// stored. Episodes are matched by date, not by season and episode number: anime in
    /// particular is numbered differently on the two services. Streaming shows are
    /// skipped, since TVmaze has no real times for them either.
    @MainActor
    public func refreshEpisodeTimes(for trackedShows: [TrackedShow], now: Date = Date(), calendar: Calendar = .current) async {
        let candidates = trackedShows
            .compactMap { show -> (TrackedShow, Int, Int)? in
                guard let tvmazeId = show.tvmazeId,
                      let airTime = show.airTime, !airTime.isEmpty,
                      let distance = nearestEpisodeDistance(show, now: now, calendar: calendar) else { return nil }
                return (show, tvmazeId, distance)
            }
            .sorted { $0.2 < $1.2 }
            .prefix(Self.maxEpisodeTimeLookups)
        guard !candidates.isEmpty else { return }

        let lookups = candidates.map { ($0.0.tmdbId, $0.1) }
        let results = await withTaskGroup(of: (Int, [TVMazeService.EpisodeAirTime]?).self) { group in
            for (tmdbId, tvmazeId) in lookups {
                group.addTask {
                    (tmdbId, try? await tvMazeService.episodeAirTimes(tvmazeId: tvmazeId))
                }
            }
            var results: [Int: [TVMazeService.EpisodeAirTime]] = [:]
            for await (tmdbId, times) in group {
                if let times { results[tmdbId] = times }
            }
            return results
        }

        for (show, _, _) in candidates {
            // A failed request keeps whatever time was there; only a real answer
            // replaces it. No match on a date means "use the usual slot" (nil).
            guard let times = results[show.tmdbId] else { continue }
            show.nextEpisodeAirTime = show.nextEpisodeAirDate.flatMap { date in times.first { $0.airDate == date }?.time }
            show.lastEpisodeAirTime = show.lastEpisodeAirDate.flatMap { date in times.first { $0.airDate == date }?.time }
        }
    }

    /// Days from today to whichever of the show's next and last episodes is nearer,
    /// or nil when neither falls inside the window.
    private func nearestEpisodeDistance(_ show: TrackedShow, now: Date, calendar: Calendar) -> Int? {
        let startOfToday = calendar.startOfDay(for: now)
        let window = Self.episodeTimeWindowDays
        return [show.nextEpisodeAirDate, show.lastEpisodeAirDate]
            .compactMap { $0.flatMap(JSONDecoding.tmdbDateOnly.date(from:)) }
            .compactMap { calendar.dateComponents([.day], from: startOfToday, to: calendar.startOfDay(for: $0)).day }
            .filter { $0 >= -window.past && $0 <= window.future }
            .map(abs)
            .min()
    }
}
