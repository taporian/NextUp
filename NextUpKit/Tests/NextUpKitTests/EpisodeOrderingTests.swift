import Foundation
import Testing
@testable import NextUpKit

struct EpisodeOrderingTests {
    private static func show(id: Int, name: String, airDate: String) -> Show {
        Show(
            id: id,
            name: name,
            posterPath: nil,
            status: nil,
            networks: [],
            nextEpisodeToAir: Episode(id: id, name: nil, overview: nil, airDate: airDate, episodeNumber: 1, seasonNumber: 1, runtime: nil, stillPath: nil),
            lastEpisodeToAir: nil
        )
    }

    /// Regression: TMDB air dates have no time component, so same-day episodes compare
    /// equal and Swift's unstable sort reshuffled them on every launch.
    @Test func sameDayEpisodesKeepAStableOrderRegardlessOfInputOrder() {
        let date = "2026-08-06"
        let names = ["Bleach", "Daemons of the Shadow Realm", "One Piece", "Lioness", "Ted Lasso"]
        let shows = names.enumerated().map { Self.show(id: $0.offset + 1, name: $0.element, airDate: date) }

        let forward = EpisodeTimeline.episodes(from: shows).map(\.show.name)
        let reversed = EpisodeTimeline.episodes(from: shows.reversed()).map(\.show.name)
        let shuffled = EpisodeTimeline.episodes(from: shows.shuffled()).map(\.show.name)

        #expect(forward == names.sorted())
        #expect(reversed == forward)
        #expect(shuffled == forward)
    }

    @Test func airDateStillOutranksTheNameTiebreak() {
        let shows = [
            Self.show(id: 1, name: "Zulu", airDate: "2026-08-06"),
            Self.show(id: 2, name: "Alpha", airDate: "2026-08-09")
        ]

        let ordered = EpisodeTimeline.episodes(from: shows).map(\.show.name)

        #expect(ordered == ["Zulu", "Alpha"])
    }

    @Test func widgetEpisodesShareTheSameStableOrdering() {
        let date = "2026-08-06"
        let episodes = ["Silo", "Andor", "Severance"].enumerated().map { index, name in
            WidgetEpisode(id: index + 1, showName: name, posterPath: nil, networkName: nil, seasonNumber: 1, episodeNumber: 1, episodeName: nil, airDate: date)
        }

        let forward = episodes.sorted(by: WidgetEpisode.isOrderedBefore).map(\.showName)
        let reversed = episodes.reversed().sorted(by: WidgetEpisode.isOrderedBefore).map(\.showName)

        #expect(forward == ["Andor", "Severance", "Silo"])
        #expect(reversed == forward)
    }
}
