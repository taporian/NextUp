import Foundation

/// A show's ratings from the sites people actually check, via MDBList, which collects
/// them all behind one free key, keyed by TMDB id. These are show-level: none of
/// these sites rate individual episodes reliably.
///
/// Anime gets IMDb and MyAnimeList, since that's where anime is rated. Everything else
/// gets IMDb and Rotten Tomatoes (critics and audience), as in Plex.
public struct ShowRatings: Sendable, Equatable {
    public struct Score: Sendable, Equatable {
        /// IMDb and MAL: out of 10. Rotten Tomatoes: a percentage.
        public let value: Double
        public let votes: Int?
        public let url: URL?
    }

    public let imdb: Score?
    /// The Tomatometer, from critics.
    public let tomatoes: Score?
    /// Whether the Tomatometer is "Fresh" (60% or more), as RT itself labels it.
    public let isFresh: Bool
    /// The Popcornmeter, from audiences.
    public let popcorn: Score?
    public let myAnimeList: Score?
    /// True when the show has a MyAnimeList entry, which is what makes it anime here.
    public let isAnime: Bool

    /// The scores the sheet shows for this kind of show, in display order. Empty means
    /// no row at all.
    public var isEmpty: Bool {
        isAnime ? (imdb == nil && myAnimeList == nil) : (imdb == nil && tomatoes == nil && popcorn == nil)
    }
}

public struct RatingsService: Sendable {
    /// Ratings move slowly, so three days keeps a library of shows well inside the free
    /// tier's 1,000 requests a day.
    public static let freshFor: TimeInterval = 3 * 24 * 60 * 60

    private let apiKey: String?
    private let baseURL: URL
    private let session: URLSession
    private let store: ResponseStore?

    /// A nil, empty or placeholder key turns ratings off entirely: no requests, no row.
    public init(apiKey: String?, baseURL: URL = URL(string: "https://api.mdblist.com")!, session: URLSession = .shared, cacheDirectory: URL? = ResponseStore.defaultDirectory) {
        let key = apiKey?.trimmingCharacters(in: .whitespaces)
        self.apiKey = (key?.isEmpty ?? true) || key?.hasPrefix("YOUR_") == true ? nil : key
        self.baseURL = baseURL
        self.session = session
        self.store = cacheDirectory.map(ResponseStore.init(directory:))
    }

    public var isEnabled: Bool { apiKey != nil }

    /// Whatever is on disk, however old, with no network call.
    public func stored(tmdbId: Int) -> ShowRatings? {
        guard isEnabled, let saved = store?.read(Self.file(tmdbId)) else { return nil }
        return Self.decode(saved.data)
    }

    public func needsFetch(tmdbId: Int, now: Date = Date()) -> Bool {
        guard isEnabled else { return false }
        guard let saved = store?.read(Self.file(tmdbId)) else { return true }
        return saved.savedAt < now.addingTimeInterval(-Self.freshFor)
    }

    /// Fetches and stores. A failure (rate limit, offline) falls back to the stored
    /// copy rather than losing the ratings.
    public func load(tmdbId: Int) async -> ShowRatings? {
        guard let apiKey else { return nil }
        var components = URLComponents(url: baseURL.appendingPathComponent("tmdb/show/\(tmdbId)"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "apikey", value: apiKey)]

        if let (data, response) = try? await session.data(from: components.url!),
           (response as? HTTPURLResponse)?.statusCode == 200,
           let ratings = Self.decode(data) {
            store?.write(data, to: Self.file(tmdbId))
            return ratings
        }
        return stored(tmdbId: tmdbId)
    }

    /// Refreshes the given shows in the background, skipping any still fresh.
    public func prefetch(tmdbIds: [Int], now: Date = Date(), maxConcurrent: Int = 4) async {
        guard isEnabled else { return }
        let pending = Array(Set(tmdbIds)).filter { needsFetch(tmdbId: $0, now: now) }
        await withTaskGroup(of: Void.self) { group in
            var iterator = pending.makeIterator()
            for _ in 0..<maxConcurrent {
                if let id = iterator.next() { group.addTask { _ = await load(tmdbId: id) } }
            }
            for await _ in group {
                if let id = iterator.next() { group.addTask { _ = await load(tmdbId: id) } }
            }
        }
    }

    // MARK: - Decoding

    private static func file(_ tmdbId: Int) -> String { "ratings-\(tmdbId).json" }

    static func decode(_ data: Data) -> ShowRatings? {
        guard let response = try? JSONDecoder().decode(MDBListShow.self, from: data) else { return nil }
        func rating(_ source: String) -> MDBListShow.Rating? {
            response.ratings.first { $0.source == source && ($0.value ?? 0) > 0 }
        }
        func score(_ rating: MDBListShow.Rating, url: URL?) -> ShowRatings.Score {
            ShowRatings.Score(value: rating.value ?? 0, votes: rating.votes, url: url)
        }

        let imdbId = response.ids?.imdb
        let malId = response.ids?.mal
        let tomatoes = rating("tomatoes")
        let popcorn = rating("popcorn")
        let rtURL = (tomatoes?.url ?? popcorn?.url).flatMap { URL(string: "https://www.rottentomatoes.com\($0)") }

        return ShowRatings(
            imdb: rating("imdb").map { score($0, url: imdbId.flatMap { URL(string: "https://www.imdb.com/title/\($0)/") }) },
            tomatoes: tomatoes.map { score($0, url: rtURL) },
            isFresh: (tomatoes?.fresh ?? 0) == 1,
            popcorn: popcorn.map { score($0, url: rtURL) },
            myAnimeList: rating("myanimelist").map { score($0, url: malId.flatMap { URL(string: "https://myanimelist.net/anime/\($0)") }) },
            isAnime: malId != nil
        )
    }

    /// The slice of MDBList's `/tmdb/show/{id}` response used here.
    private struct MDBListShow: Decodable {
        let ids: IDs?
        let ratings: [Rating]

        struct IDs: Decodable {
            let imdb: String?
            let mal: Int?
        }

        struct Rating: Decodable {
            let source: String
            let value: Double?
            let votes: Int?
            /// A path for Rotten Tomatoes ("/tv/stick"), but a number for IMDb and
            /// null for most others, so anything that isn't a string is ignored.
            let url: String?
            let fresh: Int?

            enum CodingKeys: String, CodingKey { case source, value, votes, url, fresh }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                source = try container.decode(String.self, forKey: .source)
                value = try? container.decodeIfPresent(Double.self, forKey: .value)
                votes = try? container.decodeIfPresent(Int.self, forKey: .votes)
                url = try? container.decodeIfPresent(String.self, forKey: .url)
                fresh = try? container.decodeIfPresent(Int.self, forKey: .fresh)
            }
        }

        enum CodingKeys: String, CodingKey { case ids, ratings }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            ids = try? container.decodeIfPresent(IDs.self, forKey: .ids)
            ratings = (try? container.decodeIfPresent([Rating].self, forKey: .ratings)) ?? []
        }
    }
}
