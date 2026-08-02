import Foundation
import SwiftData
import Testing
@testable import NextUpKit

@MainActor
struct TMDBServiceTests {
    @Test func refreshUpdatesTrackedShowsAndReturnsSortedUpcomingEpisodes() async throws {
        let session = StubURLProtocol.makeSession { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            switch request.url?.path {
            case "/3/tv/125988":
                return (response, Self.showJSON(id: 125988, name: "Silo", airDate: "2026-08-10"))
            case "/3/tv/94997":
                return (response, Self.showJSON(id: 94997, name: "House of the Dragon", airDate: "2026-08-05"))
            default:
                return (response, Self.showJSON(id: 0, name: "Unknown", airDate: nil))
            }
        }

        let container = try ModelContainer(for: TrackedShow.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        let silo = TrackedShow(tmdbId: 125988, title: "Silo")
        let hotd = TrackedShow(tmdbId: 94997, title: "House of the Dragon")
        context.insert(silo)
        context.insert(hotd)

        let client = APIClient(bearerToken: "test-token", session: session)
        let service = TMDBService(apiClient: client)

        let upcoming = await service.refreshUpcomingEpisodes(for: [silo, hotd])

        #expect(upcoming.count == 2)
        // House of the Dragon airs first (2026-08-05), so it should sort ahead of Silo (2026-08-10).
        #expect(upcoming.first?.show.name == "House of the Dragon")
        #expect(upcoming.last?.show.name == "Silo")

        #expect(silo.status == "Returning Series")
        #expect(silo.nextEpisodeAirDate == "2026-08-10")
        #expect(silo.lastRefreshedAt != nil)
    }

    private static func showJSON(id: Int, name: String, airDate: String?) -> Data {
        let nextEpisode: String
        if let airDate {
            nextEpisode = """
            "next_episode_to_air": {"id": \(id)1, "name": "New Episode", "overview": "", "air_date": "\(airDate)", "episode_number": 1, "season_number": 1, "runtime": 45, "still_path": null},
            """
        } else {
            nextEpisode = ""
        }
        let json = """
        {"id": \(id), "name": "\(name)", "poster_path": "/poster.jpg", "status": "Returning Series", "networks": [{"id": 1, "name": "Apple TV+", "logo_path": null, "origin_country": ""}], \(nextEpisode) "last_episode_to_air": null}
        """
        return json.data(using: .utf8)!
    }
}
