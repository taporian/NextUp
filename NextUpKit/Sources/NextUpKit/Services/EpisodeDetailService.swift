import Foundation

/// Loads what the episode detail sheet shows: the episode's own details and credits,
/// plus the show-level context around it.
///
/// Responses are kept on disk as TMDB's own JSON, so details survive a relaunch, and
/// the app can fetch them ahead of time in the background. A click then opens a sheet
/// that is already complete, even offline.
public struct EpisodeDetailService: Sendable {
    public struct Bundle: Sendable, Equatable {
        public let episode: EpisodeDetails?
        public let show: ShowDetails?

        public init(episode: EpisodeDetails?, show: ShowDetails?) {
            self.episode = episode
            self.show = show
        }

        /// The episode's own synopsis. An unannounced one falls back to the show's, so
        /// the sheet never opens with nothing to read.
        public var synopsis: String? {
            if let overview = episode?.overview, !overview.isEmpty { return overview }
            if let overview = show?.overview, !overview.isEmpty { return overview }
            return nil
        }

        public var isShowingShowSynopsis: Bool {
            (episode?.overview ?? "").isEmpty && synopsis != nil
        }

        /// The episode's still, or the show's backdrop for an episode with no still yet.
        public var heroImageURL: URL? {
            TMDBImage.stillURL(path: episode?.stillPath, size: .large) ?? TMDBImage.backdropURL(path: show?.backdropPath)
        }

        /// Every image the sheet will show, in the exact sizes it asks for, so a
        /// prefetch lands in the same cache entries the sheet reads.
        public func imageURLs(castLimit: Int) -> [URL] {
            let people = (episode?.cast.prefix(castLimit) ?? []) + (episode?.distinctGuestStars.prefix(castLimit) ?? [])
            return [heroImageURL].compactMap { $0 } + people.compactMap { TMDBImage.profileURL(path: $0.profilePath) }
        }
    }

    /// One episode, identified the way TMDB addresses it.
    public struct Key: Hashable, Sendable {
        public let tmdbId: Int
        public let season: Int
        public let episode: Int

        public init(tmdbId: Int, season: Int, episode: Int) {
            self.tmdbId = tmdbId
            self.season = season
            self.episode = episode
        }
    }

    /// How long stored details are trusted before being fetched again. Synopses and
    /// cast lists for upcoming episodes do fill in over the days before they air, but
    /// not by the hour.
    public static let freshFor: TimeInterval = 24 * 60 * 60

    private let apiClient: APIClient
    private let store: ResponseStore?

    /// `cacheDirectory` nil keeps nothing on disk (tests).
    public init(apiClient: APIClient, cacheDirectory: URL? = ResponseStore.defaultDirectory) {
        self.apiClient = apiClient
        self.store = cacheDirectory.map(ResponseStore.init(directory:))
    }

    /// Whatever is on disk, however old, with no network call: what the sheet shows the
    /// instant it opens.
    public func stored(_ key: Key) -> Bundle? {
        let episode = store?.read(Self.episodeFile(key)).flatMap { try? JSONDecoding.tmdb.decode(EpisodeDetails.self, from: $0.data) }
        let show = store?.read(Self.showFile(key.tmdbId)).flatMap { try? JSONDecoding.tmdb.decode(ShowDetails.self, from: $0.data) }
        return episode == nil && show == nil ? nil : Bundle(episode: episode, show: show)
    }

    /// Whether the stored copy is missing or older than `freshFor`.
    public func needsFetch(_ key: Key, now: Date = Date()) -> Bool {
        guard let episode = store?.read(Self.episodeFile(key)),
              let show = store?.read(Self.showFile(key.tmdbId)) else { return true }
        return min(episode.savedAt, show.savedAt) < now.addingTimeInterval(-Self.freshFor)
    }

    /// Fetches both halves and stores them. Both requests run at once, and each may
    /// fail on its own: TMDB often has no episode record yet for something weeks out,
    /// and the show context alone still makes a useful sheet. A failed half falls back
    /// to its stored copy. Returns nil only when nothing is available at all.
    public func load(_ key: Key) async -> Bundle? {
        async let episodeData = try? apiClient.data(for: .tvEpisodeDetails(tmdbId: key.tmdbId, season: key.season, episode: key.episode))
        async let showData = try? apiClient.data(for: .tvShowSummary(tmdbId: key.tmdbId))

        let (fetchedEpisode, fetchedShow) = await (episodeData, showData)
        let episode = fetchedEpisode.flatMap { try? JSONDecoding.tmdb.decode(EpisodeDetails.self, from: $0) }
        let show = fetchedShow.flatMap { try? JSONDecoding.tmdb.decode(ShowDetails.self, from: $0) }
        // Only a response that decodes is worth keeping.
        if episode != nil, let fetchedEpisode { store?.write(fetchedEpisode, to: Self.episodeFile(key)) }
        if show != nil, let fetchedShow { store?.write(fetchedShow, to: Self.showFile(key.tmdbId)) }

        let stored = stored(key)
        let bundle = Bundle(episode: episode ?? stored?.episode, show: show ?? stored?.show)
        return bundle.episode == nil && bundle.show == nil ? nil : bundle
    }

    public func load(tmdbId: Int, season: Int, episode: Int) async -> Bundle? {
        await load(Key(tmdbId: tmdbId, season: season, episode: episode))
    }

    /// Brings every given episode's details up to date in the background, skipping
    /// any still fresh on disk. Returns the bundles it ends up holding, so the caller
    /// can prefetch their images too.
    ///
    /// At most `maxConcurrent` requests are in flight at a time. The list only covers
    /// a couple of weeks, but a burst of eighty requests at once would be rude to TMDB
    /// for no gain.
    public func prefetch(_ keys: [Key], now: Date = Date(), maxConcurrent: Int = 6) async -> [Bundle] {
        let unique = Array(Set(keys))
        return await withTaskGroup(of: Bundle?.self) { group in
            var results: [Bundle] = []
            var iterator = unique.makeIterator()

            func enqueue() {
                guard let key = iterator.next() else { return }
                group.addTask {
                    needsFetch(key, now: now) ? await load(key) : stored(key)
                }
            }

            for _ in 0..<maxConcurrent { enqueue() }
            for await bundle in group {
                if let bundle { results.append(bundle) }
                enqueue()
            }
            return results
        }
    }

    // MARK: - People

    /// Where a cast member's name should lead: their IMDb page when TMDB knows it,
    /// otherwise their TMDB page, which always exists.
    public func profileURL(forPersonId personId: Int) async -> URL {
        if let ids: PersonExternalIds = try? await apiClient.send(.personExternalIds(personId: personId)),
           let imdbId = ids.imdbId, !imdbId.isEmpty,
           let url = URL(string: "https://www.imdb.com/name/\(imdbId)/") {
            return url
        }
        return URL(string: "https://www.themoviedb.org/person/\(personId)")!
    }

    /// Where the episode's rating should lead: the episode's own IMDb page when TMDB
    /// knows it, otherwise the episode's TMDB page, which always exists.
    public func episodePageURL(for key: Key) async -> URL {
        if let ids: PersonExternalIds = try? await apiClient.send(.tvEpisodeExternalIds(tmdbId: key.tmdbId, season: key.season, episode: key.episode)),
           let imdbId = ids.imdbId, !imdbId.isEmpty,
           let url = URL(string: "https://www.imdb.com/title/\(imdbId)/") {
            return url
        }
        return URL(string: "https://www.themoviedb.org/tv/\(key.tmdbId)/season/\(key.season)/episode/\(key.episode)")!
    }

    /// Only the IMDb id is read; people and episodes share the shape.
    private struct PersonExternalIds: Decodable {
        let imdbId: String?
    }

    // MARK: - Files

    private static func episodeFile(_ key: Key) -> String { "episode-\(key.tmdbId)-\(key.season)-\(key.episode).json" }
    private static func showFile(_ tmdbId: Int) -> String { "show-\(tmdbId).json" }
}

/// TMDB responses kept as files, each dated by its modification time. Plain files in
/// the app's Caches folder: macOS may clear them under disk pressure, and that only
/// costs a re-download.
public struct ResponseStore: Sendable {
    public static var defaultDirectory: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("EpisodeDetails", isDirectory: true)
    }

    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    func read(_ name: String) -> (data: Data, savedAt: Date)? {
        let url = directory.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: url),
              let savedAt = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate else { return nil }
        return (data, savedAt)
    }

    func write(_ data: Data, to name: String) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: directory.appendingPathComponent(name), options: .atomic)
    }
}
