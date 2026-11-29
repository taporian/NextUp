import Foundation

/// TMDB's `/tv/{id}/season/{s}/episode/{e}?append_to_response=credits`: everything the
/// episode detail sheet shows about the episode itself.
///
/// Arrays default to empty rather than failing the decode: unaired episodes routinely
/// arrive with no crew or guest stars yet, and that should still render.
public struct EpisodeDetails: Decodable, Sendable, Equatable {
    public let id: Int
    public let name: String?
    public let overview: String?
    public let airDate: String?
    public let runtime: Int?
    public let stillPath: String?
    public let voteAverage: Double?
    public let voteCount: Int?
    public let crew: [CrewMember]
    public let guestStars: [CastMember]
    /// The series regulars who appear in this episode, in billing order.
    public let cast: [CastMember]

    private enum CodingKeys: String, CodingKey {
        case id, name, overview, airDate, runtime, stillPath, voteAverage, voteCount, crew, guestStars, credits
    }

    private struct Credits: Decodable {
        let cast: [CastMember]?
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name)
        overview = try container.decodeIfPresent(String.self, forKey: .overview)
        airDate = try container.decodeIfPresent(String.self, forKey: .airDate)
        runtime = try container.decodeIfPresent(Int.self, forKey: .runtime)
        stillPath = try container.decodeIfPresent(String.self, forKey: .stillPath)
        voteAverage = try container.decodeIfPresent(Double.self, forKey: .voteAverage)
        voteCount = try container.decodeIfPresent(Int.self, forKey: .voteCount)
        crew = try container.decodeIfPresent([CrewMember].self, forKey: .crew) ?? []
        guestStars = try container.decodeIfPresent([CastMember].self, forKey: .guestStars) ?? []
        cast = try container.decodeIfPresent(Credits.self, forKey: .credits)?.cast ?? []
    }

    public var directors: [String] { names(forJobs: ["Director"]) }
    public var writers: [String] { names(forJobs: ["Writer", "Screenplay", "Teleplay", "Story"]) }

    /// A rating from only a vote or two is noise rather than a signal. Below this many
    /// votes the sheet doesn't show one.
    public static let minimumVotesForRating = 3

    public var displayRating: Double? {
        guard let voteAverage, voteAverage > 0, (voteCount ?? 0) >= Self.minimumVotesForRating else { return nil }
        return voteAverage
    }

    /// Guest stars who aren't already listed among the regulars. TMDB sometimes
    /// lists someone in both.
    public var distinctGuestStars: [CastMember] {
        let regulars = Set(cast.map(\.id))
        return guestStars.filter { !regulars.contains($0.id) }
    }

    /// Keeps the first occurrence of each name. TMDB lists a writer once per credit
    /// ("Writer" and "Story" can both name the same person).
    private func names(forJobs jobs: Set<String>) -> [String] {
        var seen: Set<String> = []
        return crew.filter { jobs.contains($0.job) }.map(\.name).filter { seen.insert($0).inserted }
    }
}

public struct CastMember: Decodable, Identifiable, Hashable, Sendable {
    public let id: Int
    public let name: String
    public let character: String?
    public let profilePath: String?

    public init(id: Int, name: String, character: String?, profilePath: String?) {
        self.id = id
        self.name = name
        self.character = character
        self.profilePath = profilePath
    }
}

public struct CrewMember: Decodable, Hashable, Sendable {
    public let id: Int
    public let name: String
    public let job: String
}

/// TMDB's `/tv/{id}?append_to_response=content_ratings`: the show-level context the
/// sheet needs. That is a backdrop for episodes with no still yet, the show's own
/// synopsis when the episode has none, genres, and the content rating.
public struct ShowDetails: Decodable, Sendable, Equatable {
    public let id: Int
    public let name: String
    public let overview: String?
    public let backdropPath: String?
    public let genres: [Genre]
    private let contentRatings: ContentRatings?

    public struct Genre: Decodable, Sendable, Equatable {
        public let name: String
    }

    private struct ContentRatings: Decodable, Sendable, Equatable {
        let results: [Rating]

        struct Rating: Decodable, Sendable, Equatable {
            // `iso_3166_1`, after TMDB's snake_case conversion.
            let iso31661: String
            let rating: String
        }
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, overview, backdropPath, genres, contentRatings
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        overview = try container.decodeIfPresent(String.self, forKey: .overview)
        backdropPath = try container.decodeIfPresent(String.self, forKey: .backdropPath)
        genres = try container.decodeIfPresent([Genre].self, forKey: .genres) ?? []
        contentRatings = try container.decodeIfPresent(ContentRatings.self, forKey: .contentRatings)
    }

    /// The rating for the first region in `regions` that has one, e.g. "TV-MA". The
    /// default prefers the US, since that is where most of these shows are rated and
    /// what TMDB fills in most reliably, then the viewer's own region.
    public func contentRating(regions: [String] = ["US", Locale.current.region?.identifier].compactMap { $0 }) -> String? {
        let ratings = (contentRatings?.results ?? []).filter { !$0.rating.isEmpty }
        for region in regions {
            if let match = ratings.first(where: { $0.iso31661 == region }) { return match.rating }
        }
        return nil
    }
}
