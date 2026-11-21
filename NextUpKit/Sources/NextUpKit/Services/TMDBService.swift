import Foundation

/// Refreshes tracked shows against TMDB and builds the aggregated upcoming-episodes list.
///
/// Network fetches run concurrently off the main actor (`Show` is a plain `Sendable`
/// struct), but every `TrackedShow` mutation happens back on the main actor — SwiftData
/// model objects are tied to their `ModelContext` and are not safe to touch from a
/// background task.
public struct TMDBService: Sendable {
    private let apiClient: APIClient

    public init(apiClient: APIClient) {
        self.apiClient = apiClient
    }

    @MainActor
    @discardableResult
    public func refreshUpcomingEpisodes(for trackedShows: [TrackedShow]) async -> [UpcomingEpisode] {
        let fetched = await fetchShowDetails(for: trackedShows.map(\.tmdbId))

        var upcoming: [UpcomingEpisode] = []
        for tracked in trackedShows {
            guard let show = fetched[tracked.tmdbId] else { continue }
            apply(show, to: tracked)
            if let next = show.nextEpisodeToAir {
                upcoming.append(UpcomingEpisode(show: show, episode: next, airTime: tracked.airTime, airTimeZone: tracked.airTimeZone))
            }
        }

        return upcoming.sorted(by: UpcomingEpisode.isOrderedBefore)
    }

    private func fetchShowDetails(for tmdbIds: [Int]) async -> [Int: Show] {
        await withTaskGroup(of: (Int, Show?).self) { group in
            for id in tmdbIds {
                group.addTask {
                    let show = try? await self.apiClient.send(Endpoint.tvShowDetails(tmdbId: id)) as Show
                    return (id, show)
                }
            }
            var results: [Int: Show] = [:]
            for await (id, show) in group {
                if let show { results[id] = show }
            }
            return results
        }
    }

    @MainActor
    private func apply(_ show: Show, to tracked: TrackedShow) {
        tracked.posterPath = show.posterPath
        tracked.status = show.status
        tracked.networkName = show.networks.first?.name
        tracked.lastRefreshedAt = Date()

        // An episode's own air time belongs to the episode it was looked up for. Once
        // TMDB moves on to a different episode, drop it rather than apply it to the
        // wrong one; the next air-time pass fills it back in.
        let next = show.nextEpisodeToAir
        if !Self.isSameEpisode(next, airDate: tracked.nextEpisodeAirDate, season: tracked.nextEpisodeSeason, number: tracked.nextEpisodeNumber) {
            tracked.nextEpisodeAirTime = nil
        }
        let last = show.lastEpisodeToAir
        if !Self.isSameEpisode(last, airDate: tracked.lastEpisodeAirDate, season: tracked.lastEpisodeSeason, number: tracked.lastEpisodeNumber) {
            tracked.lastEpisodeAirTime = nil
        }

        tracked.nextEpisodeName = next?.name
        tracked.nextEpisodeAirDate = next?.airDate
        tracked.nextEpisodeSeason = next?.seasonNumber
        tracked.nextEpisodeNumber = next?.episodeNumber
        tracked.nextEpisodeStillPath = next?.stillPath

        tracked.lastEpisodeName = last?.name
        tracked.lastEpisodeAirDate = last?.airDate
        tracked.lastEpisodeSeason = last?.seasonNumber
        tracked.lastEpisodeNumber = last?.episodeNumber
        tracked.lastEpisodeStillPath = last?.stillPath
    }

    private static func isSameEpisode(_ episode: Episode?, airDate: String?, season: Int?, number: Int?) -> Bool {
        episode?.airDate == airDate && episode?.seasonNumber == season && episode?.episodeNumber == number
    }
}
