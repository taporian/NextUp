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
            if let result = results[show.tmdbId] {
                show.tvdbId = result.tvdbId
                show.airTime = result.schedule?.time
                show.airTimeZone = result.schedule?.timeZoneIdentifier
            }
            // Stamped even when the lookup found nothing, so it isn't retried on every
            // refresh. A genuine network failure simply waits for the next interval.
            show.airScheduleCheckedAt = now
        }
    }

    private func needsLookup(_ show: TrackedShow, now: Date) -> Bool {
        guard let checkedAt = show.airScheduleCheckedAt else { return true }
        return now.timeIntervalSince(checkedAt) > Self.recheckInterval
    }

    private struct Lookup: Sendable {
        let tvdbId: Int?
        let schedule: TVMazeService.AirSchedule?
    }

    private func lookUp(tmdbIds: [Int]) async -> [Int: Lookup] {
        await withTaskGroup(of: (Int, Lookup?).self) { group in
            for tmdbId in tmdbIds {
                group.addTask {
                    guard let externalIds = try? await apiClient.send(Endpoint.tvShowExternalIds(tmdbId: tmdbId)) as ExternalIds,
                          let tvdbId = externalIds.tvdbId else {
                        return (tmdbId, nil)
                    }
                    let schedule = try? await tvMazeService.airSchedule(tvdbId: tvdbId)
                    return (tmdbId, Lookup(tvdbId: tvdbId, schedule: schedule))
                }
            }

            var results: [Int: Lookup] = [:]
            for await (tmdbId, lookup) in group {
                if let lookup { results[tmdbId] = lookup }
            }
            return results
        }
    }
}
