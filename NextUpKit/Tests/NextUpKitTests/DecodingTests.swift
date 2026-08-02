import Foundation
import Testing
@testable import NextUpKit

struct DecodingTests {
    @Test func decodesShowDetailsWithNextEpisode() throws {
        let url = Bundle.module.url(forResource: "show_details", withExtension: "json", subdirectory: "Fixtures")!
        let data = try Data(contentsOf: url)

        let show = try JSONDecoding.tmdb.decode(Show.self, from: data)

        #expect(show.id == 125988)
        #expect(show.name == "Silo")
        #expect(show.posterPath == "/dABgh9m8Ath3rTbcyoOnwmuUAKR.jpg")
        #expect(show.networks.first?.name == "Apple TV+")

        let next = try #require(show.nextEpisodeToAir)
        #expect(next.seasonNumber == 3)
        #expect(next.episodeNumber == 5)
        #expect(next.airDate == "2026-08-06")
    }

    @Test func parsesTMDBDateOnlyAirDate() throws {
        let episode = Episode(id: 1, name: "Ep", overview: nil, airDate: "2026-08-06", episodeNumber: 5, seasonNumber: 3, runtime: 52, stillPath: nil)
        let date = try #require(episode.airDateValue)

        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)

        #expect(components.year == 2026)
        #expect(components.month == 8)
        #expect(components.day == 6)
    }

    @Test func missingNextEpisodeDecodesAsNil() throws {
        let json = """
        {"id": 1, "name": "Ended Show", "poster_path": null, "status": "Ended", "networks": []}
        """.data(using: .utf8)!

        let show = try JSONDecoding.tmdb.decode(Show.self, from: json)

        #expect(show.nextEpisodeToAir == nil)
        #expect(show.status == "Ended")
    }
}
