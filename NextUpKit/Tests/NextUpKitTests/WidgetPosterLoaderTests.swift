import Foundation
import Testing
@testable import NextUpKit

struct WidgetPosterLoaderTests {
    private func episode(id: Int, posterPath: String?) -> WidgetEpisode {
        WidgetEpisode(id: id, showName: "Show \(id)", posterPath: posterPath, networkName: nil, seasonNumber: 1, episodeNumber: 1, episodeName: nil, airDate: "2026-08-06")
    }

    @Test func attachesDownloadedPosterBytesPreservingOrder() async {
        let imageBytes = Data([0xFF, 0xD8, 0xFF, 0xE0])
        let session = StubURLProtocol.makeSession { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, imageBytes)
        }

        let snapshot = WidgetSnapshot(generatedAt: Date(), episodes: [
            episode(id: 1, posterPath: "/a.jpg"),
            episode(id: 2, posterPath: "/b.jpg")
        ])

        let result = await WidgetPosterLoader.attachPosters(to: snapshot, session: session)

        #expect(result.episodes.map(\.id) == [1, 2])
        #expect(result.episodes.allSatisfy { $0.posterData == imageBytes })
    }

    @Test func episodeWithoutPosterPathKeepsNilData() async {
        let session = StubURLProtocol.makeSession { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data([0x01]))
        }

        let snapshot = WidgetSnapshot(generatedAt: Date(), episodes: [episode(id: 1, posterPath: nil)])

        let result = await WidgetPosterLoader.attachPosters(to: snapshot, session: session)

        #expect(result.episodes.first?.posterData == nil)
    }

    @Test func failedDownloadFallsBackToNilRatherThanDroppingEpisode() async {
        let session = StubURLProtocol.makeSession { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }

        let snapshot = WidgetSnapshot(generatedAt: Date(), episodes: [episode(id: 7, posterPath: "/a.jpg")])

        let result = await WidgetPosterLoader.attachPosters(to: snapshot, session: session)

        #expect(result.episodes.count == 1)
        #expect(result.episodes.first?.posterData == nil)
    }
}
