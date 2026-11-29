import Foundation

/// Episodes a show aired in the past, further back than TMDB's show endpoint reaches.
///
/// `/tv/{id}` only names the single most recent episode, so on its own the Home list
/// can go back one episode per show. This reads whole seasons instead, from the latest
/// aired one backwards until it covers the requested history, and keeps them on disk.
/// Past episodes almost never change, so after the first download only the current
/// season is fetched again, and only once a new episode has aired.
public struct EpisodeHistoryService: Sendable {
    /// What a show's history needs to be found: its latest aired season and when that
    /// episode aired. Both come from the show's cached TMDB data.
    public struct ShowRef: Sendable, Hashable {
        public let tmdbId: Int
        public let latestSeason: Int
        public let latestAirDate: String

        public init(tmdbId: Int, latestSeason: Int, latestAirDate: String) {
            self.tmdbId = tmdbId
            self.latestSeason = latestSeason
            self.latestAirDate = latestAirDate
        }
    }

    /// How far back history is kept. The Home list lets you reach back this far.
    public static let maxLookbackDays = 365
    /// A show's current season is re-checked this often even when nothing new aired,
    /// to pick up corrected titles and stills.
    static let currentSeasonFreshFor: TimeInterval = 7 * 24 * 60 * 60
    /// Seasons walked back per show at most. A year rarely spans more than two, but a
    /// show with short seasons could otherwise send many requests.
    static let maxSeasonsPerShow = 4

    private let apiClient: APIClient
    private let store: ResponseStore?

    public init(apiClient: APIClient, cacheDirectory: URL? = ResponseStore.defaultDirectory) {
        self.apiClient = apiClient
        self.store = cacheDirectory.map(ResponseStore.init(directory:))
    }

    /// Reads, from disk only, the episodes that aired on or after `cutoff`. Stops at the
    /// first season that already starts before the cutoff, so a short window reads one
    /// small file per show.
    public func storedEpisodes(for show: ShowRef, since cutoff: Date) -> [Episode] {
        var result: [Episode] = []
        var season = show.latestSeason
        while season >= 1, show.latestSeason - season < Self.maxSeasonsPerShow,
              let episodes = storedSeason(show.tmdbId, season) {
            result += episodes.filter { ($0.airDateValue.map { $0 >= cutoff }) ?? false }
            guard Self.startsAfter(episodes, cutoff) else { break }
            season -= 1
        }
        return result
    }

    /// Brings stored history up to date for every show whose latest episode aired
    /// within `maxLookbackDays`. Shows that ended longer ago than that have nothing to
    /// show and are skipped.
    public func refresh(_ shows: [ShowRef], now: Date = Date(), maxConcurrent: Int = 6) async {
        let cutoff = Self.cutoff(from: now)
        let active = shows.filter { (JSONDecoding.tmdbDateOnly.date(from: $0.latestAirDate) ?? .distantPast) >= cutoff }

        await withTaskGroup(of: Void.self) { group in
            var iterator = active.makeIterator()
            for _ in 0..<maxConcurrent {
                if let show = iterator.next() { group.addTask { await refresh(show, cutoff: cutoff, now: now) } }
            }
            for await _ in group {
                if let show = iterator.next() { group.addTask { await refresh(show, cutoff: cutoff, now: now) } }
            }
        }
    }

    public static func cutoff(from now: Date, lookbackDays: Int = maxLookbackDays, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: -lookbackDays, to: calendar.startOfDay(for: now)) ?? now
    }

    // MARK: - Internals

    private func refresh(_ show: ShowRef, cutoff: Date, now: Date) async {
        var season = show.latestSeason
        while season >= 1, show.latestSeason - season < Self.maxSeasonsPerShow {
            let isCurrent = season == show.latestSeason
            let saved = store?.read(Self.file(show.tmdbId, season))
            let needsFetch: Bool
            if let saved {
                // The current season changes whenever an episode airs; earlier ones
                // are finished and never need fetching again.
                let aired = JSONDecoding.tmdbDateOnly.date(from: show.latestAirDate) ?? .distantPast
                needsFetch = isCurrent && (saved.savedAt < aired || saved.savedAt < now.addingTimeInterval(-Self.currentSeasonFreshFor))
            } else {
                needsFetch = true
            }

            if needsFetch, let data = try? await apiClient.data(for: .tvSeason(tmdbId: show.tmdbId, season: season)),
               (try? JSONDecoding.tmdb.decode(SeasonDetails.self, from: data)) != nil {
                store?.write(data, to: Self.file(show.tmdbId, season))
            }

            guard let episodes = storedSeason(show.tmdbId, season), Self.startsAfter(episodes, cutoff) else { return }
            season -= 1
        }
    }

    private func storedSeason(_ tmdbId: Int, _ season: Int) -> [Episode]? {
        store?.read(Self.file(tmdbId, season)).flatMap { try? JSONDecoding.tmdb.decode(SeasonDetails.self, from: $0.data).episodes }
    }

    /// True when every dated episode of the season is after the cutoff, meaning the
    /// window reaches into the season before it.
    private static func startsAfter(_ episodes: [Episode], _ cutoff: Date) -> Bool {
        guard let first = episodes.compactMap(\.airDateValue).min() else { return false }
        return first > cutoff
    }

    private static func file(_ tmdbId: Int, _ season: Int) -> String { "season-\(tmdbId)-\(season).json" }

    private struct SeasonDetails: Decodable {
        let episodes: [Episode]
    }
}
