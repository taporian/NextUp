import Testing
@testable import NextUpKit

@MainActor
struct TrackedShowUpcomingEpisodeTests {
    @Test func buildsUpcomingEpisodeFromCachedFields() throws {
        let show = TrackedShow(tmdbId: 125988, title: "Silo")
        show.posterPath = "/poster.jpg"
        show.status = "Returning Series"
        show.networkName = "Apple TV+"
        show.nextEpisodeName = "Episode 5"
        show.nextEpisodeAirDate = "2026-08-06"
        show.nextEpisodeSeason = 3
        show.nextEpisodeNumber = 5
        show.nextEpisodeStillPath = "/still.jpg"

        let upcoming = try #require(show.cachedUpcomingEpisode)

        #expect(upcoming.show.name == "Silo")
        #expect(upcoming.show.networks.first?.name == "Apple TV+")
        #expect(upcoming.episode.seasonNumber == 3)
        #expect(upcoming.episode.episodeNumber == 5)
        #expect(upcoming.episode.airDate == "2026-08-06")
    }

    @Test func missingNextEpisodeFieldsReturnsNil() {
        let show = TrackedShow(tmdbId: 1, title: "Ended Show")
        show.status = "Ended"

        #expect(show.cachedUpcomingEpisode == nil)
    }
}
