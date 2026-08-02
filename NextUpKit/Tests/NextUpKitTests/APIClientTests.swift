import Foundation
import Testing
@testable import NextUpKit

struct APIClientTests {
    @Test func sendAttachesBearerTokenAndDecodesResponse() async throws {
        let fixtureURL = Bundle.module.url(forResource: "show_details", withExtension: "json", subdirectory: "Fixtures")!
        let fixtureData = try Data(contentsOf: fixtureURL)

        let session = StubURLProtocol.makeSession { request in
            #expect(request.url?.path == "/3/tv/125988")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, fixtureData)
        }

        let client = APIClient(bearerToken: "test-token", session: session)
        let show: Show = try await client.send(.tvShowDetails(tmdbId: 125988))

        #expect(show.name == "Silo")
    }

    @Test func nonSuccessStatusCodeThrowsServerError() async throws {
        let session = StubURLProtocol.makeSession { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }

        let client = APIClient(bearerToken: "test-token", session: session)

        await #expect(throws: APIError.self) {
            let _: Show = try await client.send(.tvShowDetails(tmdbId: 1))
        }
    }
}
