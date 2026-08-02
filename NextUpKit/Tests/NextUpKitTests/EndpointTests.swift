import Testing
@testable import NextUpKit

struct EndpointTests {
    @Test func tvShowDetailsBuildsExpectedPath() {
        let endpoint = Endpoint.tvShowDetails(tmdbId: 125988)

        #expect(endpoint.path == "/3/tv/125988")
        #expect(endpoint.method == .get)
        #expect(endpoint.queryItems.isEmpty)
    }
}
