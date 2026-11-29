import Foundation
import Testing
@testable import NextUpKit

struct RatingsServiceTests {
    // Trimmed from MDBList's real `/tmdb/show/{id}` responses. Note the mixed `url`
    // types: a number for IMDb, a path for Rotten Tomatoes, null elsewhere.
    static let stickJSON = """
    {"title": "Stick", "ids": {"imdb": "tt31710249", "tmdb": 248830, "mal": null},
     "ratings": [
        {"source": "imdb", "value": 7.3, "score": 73, "votes": 22090, "url": 39},
        {"source": "metacritic", "value": 64, "score": 64, "votes": 31, "url": "/stick"},
        {"source": "tomatoes", "value": 90, "score": 90, "votes": 76, "url": "/tv/stick", "fresh": 1},
        {"source": "popcorn", "value": 82, "score": 82, "votes": 500, "url": "/tv/stick"},
        {"source": "myanimelist", "value": null, "score": null, "votes": null, "url": null}
     ]}
    """

    static let blackCloverJSON = """
    {"title": "Black Clover", "ids": {"imdb": "tt7441658", "tmdb": 73223, "mal": 34572},
     "ratings": [
        {"source": "imdb", "value": 8.3, "score": 83, "votes": 69992, "url": 17},
        {"source": "tomatoes", "value": null, "score": null, "votes": null, "url": "/tv/black_clover", "fresh": 0},
        {"source": "popcorn", "value": 89, "score": 89, "votes": 250, "url": "/tv/black_clover"},
        {"source": "myanimelist", "value": 8.1, "score": 81, "votes": 1016468, "url": null}
     ]}
    """

    @Test func regularShowGetsImdbAndRottenTomatoes() throws {
        let ratings = try #require(RatingsService.decode(Data(Self.stickJSON.utf8)))

        #expect(!ratings.isAnime)
        #expect(ratings.imdb?.value == 7.3)
        #expect(ratings.imdb?.votes == 22090)
        #expect(ratings.imdb?.url?.absoluteString == "https://www.imdb.com/title/tt31710249/")
        #expect(ratings.tomatoes?.value == 90)
        #expect(ratings.isFresh)
        #expect(ratings.popcorn?.value == 82)
        #expect(ratings.tomatoes?.url?.absoluteString == "https://www.rottentomatoes.com/tv/stick")
        #expect(ratings.myAnimeList == nil)
        #expect(!ratings.isEmpty)
    }

    @Test func animeGetsImdbAndMyAnimeList() throws {
        let ratings = try #require(RatingsService.decode(Data(Self.blackCloverJSON.utf8)))

        #expect(ratings.isAnime)
        #expect(ratings.myAnimeList?.value == 8.1)
        #expect(ratings.myAnimeList?.url?.absoluteString == "https://myanimelist.net/anime/34572")
        // A null Tomatometer is no score, not a 0%.
        #expect(ratings.tomatoes == nil)
    }

    @Test func placeholderKeyTurnsRatingsOff() async {
        let service = RatingsService(apiKey: "YOUR_MDBLIST_API_KEY", cacheDirectory: nil)

        #expect(!service.isEnabled)
        #expect(!service.needsFetch(tmdbId: 1))
        #expect(await service.load(tmdbId: 1) == nil)
    }

    @Test func ratingsAreKeptOnDiskAndSurviveAFailure() async {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let ok = StubURLProtocol.makeSession { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(Self.stickJSON.utf8))
        }
        let limited = StubURLProtocol.makeSession { request in
            (HTTPURLResponse(url: request.url!, statusCode: 429, httpVersion: nil, headerFields: nil)!, Data())
        }

        _ = await RatingsService(apiKey: "k", session: ok, cacheDirectory: directory).load(tmdbId: 248830)
        let afterRelaunch = RatingsService(apiKey: "k", session: limited, cacheDirectory: directory)

        #expect(!afterRelaunch.needsFetch(tmdbId: 248830))
        #expect(afterRelaunch.stored(tmdbId: 248830)?.imdb?.value == 7.3)
        #expect(await afterRelaunch.load(tmdbId: 248830)?.imdb?.value == 7.3)
    }

    @Test func requestUsesTheKeyAndTmdbId() async {
        let seen = URLBox()
        let session = StubURLProtocol.makeSession { request in
            seen.set(request.url!)
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(Self.stickJSON.utf8))
        }

        _ = await RatingsService(apiKey: "secret", session: session, cacheDirectory: nil).load(tmdbId: 248830)

        #expect(seen.value?.path == "/tmdb/show/248830")
        #expect(seen.value?.query == "apikey=secret")
    }
}

private final class URLBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: URL?
    func set(_ url: URL) { lock.lock(); stored = url; lock.unlock() }
    var value: URL? { lock.lock(); defer { lock.unlock() }; return stored }
}
