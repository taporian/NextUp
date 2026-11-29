import Foundation
import Testing
@testable import NextUpKit

struct EpisodeDetailTests {
    // Trimmed from TMDB's real response for Stick S2E4.
    private static let episodeJSON = """
    {"id": 7705044, "air_date": "2026-11-17", "name": "The Boog", "episode_number": 4, "season_number": 2,
     "overview": "Pryce tries everything to recruit a swing coach.", "runtime": 26,
     "still_path": "/still.jpg", "vote_average": 9.4, "vote_count": 5,
     "crew": [
        {"id": 1, "name": "Christopher Moynihan", "job": "Writer", "department": "Writing"},
        {"id": 1, "name": "Christopher Moynihan", "job": "Story", "department": "Writing"},
        {"id": 2, "name": "Jaffar Mahmood", "job": "Director", "department": "Directing"},
        {"id": 3, "name": "Someone Else", "job": "Editor", "department": "Editing"}
     ],
     "guest_stars": [
        {"id": 20, "name": "Rhea Seehorn", "character": "Amanda", "profile_path": "/rhea.jpg", "order": 1},
        {"id": 10, "name": "Owen Wilson", "character": "Pryce Cahill", "profile_path": null, "order": 2}
     ],
     "credits": {"cast": [
        {"id": 10, "name": "Owen Wilson", "character": "Pryce Cahill", "profile_path": "/owen.jpg", "order": 0}
     ], "crew": [], "guest_stars": []}}
    """

    private static let showJSON = """
    {"id": 248830, "name": "Stick", "overview": "Pryce Cahill was headed for golf greatness.",
     "backdrop_path": "/backdrop.jpg", "genres": [{"id": 35, "name": "Comedy"}, {"id": 18, "name": "Drama"}],
     "content_ratings": {"results": [{"iso_3166_1": "ES", "rating": "12"}, {"iso_3166_1": "US", "rating": "TV-MA"}]}}
    """

    private static func decode<T: Decodable>(_ json: String) throws -> T {
        try JSONDecoding.tmdb.decode(T.self, from: Data(json.utf8))
    }

    @Test func decodesEpisodeWithCredits() throws {
        let episode: EpisodeDetails = try Self.decode(Self.episodeJSON)

        #expect(episode.name == "The Boog")
        #expect(episode.runtime == 26)
        #expect(episode.cast.map(\.name) == ["Owen Wilson"])
        #expect(episode.directors == ["Jaffar Mahmood"])
        // Listed twice (Writer + Story), shown once.
        #expect(episode.writers == ["Christopher Moynihan"])
        // Owen Wilson is a regular, so he isn't repeated as a guest.
        #expect(episode.distinctGuestStars.map(\.name) == ["Rhea Seehorn"])
        #expect(episode.displayRating == 9.4)
    }

    @Test func unairedEpisodeWithNoCreditsStillDecodes() throws {
        let episode: EpisodeDetails = try Self.decode(#"{"id": 1, "name": "TBA", "overview": "", "vote_average": 0, "vote_count": 0}"#)

        #expect(episode.cast.isEmpty)
        #expect(episode.crew.isEmpty)
        #expect(episode.displayRating == nil)
    }

    @Test func ratingFromTooFewVotesIsHidden() throws {
        let episode: EpisodeDetails = try Self.decode(#"{"id": 1, "vote_average": 10, "vote_count": 2}"#)
        #expect(episode.displayRating == nil)
    }

    @Test func contentRatingPrefersTheFirstListedRegion() throws {
        let show: ShowDetails = try Self.decode(Self.showJSON)

        #expect(show.contentRating(regions: ["US"]) == "TV-MA")
        #expect(show.contentRating(regions: ["LB", "ES"]) == "12")
        #expect(show.contentRating(regions: ["LB"]) == nil)
        #expect(show.genres.map(\.name) == ["Comedy", "Drama"])
    }

    @Test func bundleFallsBackToShowSynopsisAndBackdrop() throws {
        let unannounced: EpisodeDetails = try Self.decode(#"{"id": 1, "overview": "", "still_path": null}"#)
        let show: ShowDetails = try Self.decode(Self.showJSON)
        let bundle = EpisodeDetailService.Bundle(episode: unannounced, show: show)

        #expect(bundle.synopsis == "Pryce Cahill was headed for golf greatness.")
        #expect(bundle.isShowingShowSynopsis)
        #expect(bundle.heroImageURL?.absoluteString == "https://image.tmdb.org/t/p/w1280/backdrop.jpg")
    }

    @Test func bundlePrefersTheEpisodesOwnSynopsisAndStill() throws {
        let bundle = EpisodeDetailService.Bundle(episode: try Self.decode(Self.episodeJSON), show: try Self.decode(Self.showJSON))

        #expect(bundle.synopsis == "Pryce tries everything to recruit a swing coach.")
        #expect(!bundle.isShowingShowSynopsis)
        #expect(bundle.heroImageURL?.absoluteString == "https://image.tmdb.org/t/p/w780/still.jpg")
    }

    @Test func serviceKeepsWhicheverHalfLoaded() async throws {
        let session = StubURLProtocol.makeSession { request in
            let isEpisode = request.url!.path.contains("/episode/")
            let response = HTTPURLResponse(url: request.url!, statusCode: isEpisode ? 404 : 200, httpVersion: nil, headerFields: nil)!
            return (response, isEpisode ? Data() : Data(Self.showJSON.utf8))
        }
        let service = EpisodeDetailService(apiClient: APIClient(bearerToken: "t", session: session), cacheDirectory: nil)

        let bundle = try #require(await service.load(tmdbId: 248830, season: 2, episode: 9))

        #expect(bundle.episode == nil)
        #expect(bundle.show?.name == "Stick")
    }

    @Test func serviceReturnsNilWhenNothingLoaded() async {
        let session = StubURLProtocol.makeSession { request in
            (HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!, Data())
        }
        let service = EpisodeDetailService(apiClient: APIClient(bearerToken: "t", session: session), cacheDirectory: nil)

        #expect(await service.load(tmdbId: 1, season: 1, episode: 1) == nil)
    }

    @Test func episodeEndpointAsksForCredits() {
        let endpoint = Endpoint.tvEpisodeDetails(tmdbId: 248830, season: 2, episode: 4)
        #expect(endpoint.path == "/3/tv/248830/season/2/episode/4")
        #expect(endpoint.queryItems == [URLQueryItem(name: "append_to_response", value: "credits")])
    }

    // MARK: - Disk cache and prefetch

    private static func tempDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    /// TMDB stub that answers every episode and show request, counting them.
    private static func countingService(directory: URL?, log: RequestCounter, failing: Bool = false) -> EpisodeDetailService {
        let session = StubURLProtocol.makeSession { request in
            log.increment()
            guard !failing else {
                return (HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!, Data())
            }
            let body = request.url!.path.contains("/episode/") ? episodeJSON : showJSON
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
        }
        return EpisodeDetailService(apiClient: APIClient(bearerToken: "t", session: session), cacheDirectory: directory)
    }

    @Test func detailsSurviveARelaunchAndWorkOffline() async throws {
        let directory = Self.tempDirectory()
        let key = EpisodeDetailService.Key(tmdbId: 248830, season: 2, episode: 4)
        _ = await Self.countingService(directory: directory, log: RequestCounter()).load(key)

        // A new service on the same folder, as after a relaunch, with no network.
        let offline = Self.countingService(directory: directory, log: RequestCounter(), failing: true)

        #expect(offline.stored(key)?.episode?.name == "The Boog")
        #expect(!offline.needsFetch(key))
        #expect(await offline.load(key)?.show?.name == "Stick")
    }

    @Test func prefetchSkipsWhatIsStillFresh() async {
        let directory = Self.tempDirectory()
        let log = RequestCounter()
        let service = Self.countingService(directory: directory, log: log)
        let keys = [EpisodeDetailService.Key(tmdbId: 248830, season: 2, episode: 4), EpisodeDetailService.Key(tmdbId: 248830, season: 2, episode: 5)]

        let first = await service.prefetch(keys)
        let afterFirst = log.count
        let second = await service.prefetch(keys)

        #expect(first.count == 2)
        #expect(afterFirst == 4)          // an episode and a show request for each
        #expect(second.count == 2)
        #expect(log.count == afterFirst)  // nothing fetched the second time
    }

    @Test func staleDetailsAreFetchedAgain() async {
        let directory = Self.tempDirectory()
        let key = EpisodeDetailService.Key(tmdbId: 248830, season: 2, episode: 4)
        let service = Self.countingService(directory: directory, log: RequestCounter())
        _ = await service.load(key)

        #expect(service.needsFetch(key, now: Date().addingTimeInterval(EpisodeDetailService.freshFor + 60)))
    }

    @Test func prefetchListsEveryImageTheSheetShows() throws {
        let bundle = EpisodeDetailService.Bundle(episode: try Self.decode(Self.episodeJSON), show: try Self.decode(Self.showJSON))
        let urls = bundle.imageURLs(castLimit: 20).map(\.absoluteString)

        #expect(urls == [
            "https://image.tmdb.org/t/p/w780/still.jpg",
            "https://image.tmdb.org/t/p/w185/owen.jpg",
            "https://image.tmdb.org/t/p/w185/rhea.jpg"
        ])
    }

    @Test func castMemberLinksToImdbWhenKnownAndTmdbOtherwise() async {
        let session = StubURLProtocol.makeSession { request in
            let body = request.url!.path.contains("/person/10/") ? #"{"id": 10, "imdb_id": "nm0005562"}"# : #"{"id": 20, "imdb_id": null}"#
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
        }
        let service = EpisodeDetailService(apiClient: APIClient(bearerToken: "t", session: session), cacheDirectory: nil)

        #expect(await service.profileURL(forPersonId: 10).absoluteString == "https://www.imdb.com/name/nm0005562/")
        #expect(await service.profileURL(forPersonId: 20).absoluteString == "https://www.themoviedb.org/person/20")
    }

    @Test func episodeRatingLinksToTheEpisodeOnImdb() async {
        let session = StubURLProtocol.makeSession { request in
            let known = request.url!.path == "/3/tv/259909/season/2/episode/5/external_ids"
            let body = known ? #"{"id": 7784664, "imdb_id": "tt40729211"}"# : #"{"id": 1, "imdb_id": null}"#
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
        }
        let service = EpisodeDetailService(apiClient: APIClient(bearerToken: "t", session: session), cacheDirectory: nil)

        let known = await service.episodePageURL(for: .init(tmdbId: 259909, season: 2, episode: 5))
        let unknown = await service.episodePageURL(for: .init(tmdbId: 259909, season: 2, episode: 6))

        #expect(known.absoluteString == "https://www.imdb.com/title/tt40729211/")
        #expect(unknown.absoluteString == "https://www.themoviedb.org/tv/259909/season/2/episode/6")
    }
}

private final class RequestCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func increment() { lock.lock(); value += 1; lock.unlock() }
    var count: Int { lock.lock(); defer { lock.unlock() }; return value }
}
