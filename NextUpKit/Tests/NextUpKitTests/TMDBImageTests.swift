import Testing
@testable import NextUpKit

struct TMDBImageTests {
    @Test func buildsPosterURLFromPath() {
        let url = TMDBImage.posterURL(path: "/dABgh9m8Ath3rTbcyoOnwmuUAKR.jpg")
        #expect(url?.absoluteString == "https://image.tmdb.org/t/p/w500/dABgh9m8Ath3rTbcyoOnwmuUAKR.jpg")
    }

    @Test func nilOrEmptyPathReturnsNilURL() {
        #expect(TMDBImage.posterURL(path: nil) == nil)
        #expect(TMDBImage.posterURL(path: "") == nil)
    }
}
