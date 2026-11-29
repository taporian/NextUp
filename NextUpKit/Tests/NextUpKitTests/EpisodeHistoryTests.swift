import Foundation
import Testing
@testable import NextUpKit

@MainActor
struct EpisodeHistoryTests {
    private static let calendar = Calendar.current
    private static let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 12))!

    private static func day(_ offset: Int) -> String {
        JSONDecoding.tmdbDateOnly.string(from: calendar.date(byAdding: .day, value: offset, to: now)!)
    }

    nonisolated private static func seasonJSON(_ season: Int, airDates: [String]) -> Data {
        let episodes = airDates.enumerated().map { index, date in
            #"{"id": \#(season * 1000 + index + 1), "name": "Ep \#(index + 1)", "air_date": "\#(date)", "episode_number": \#(index + 1), "season_number": \#(season)}"#
        }
        return Data(#"{"id": 1, "season_number": \#(season), "episodes": [\#(episodes.joined(separator: ","))]}"#.utf8)
    }

    /// A TMDB stub serving the given seasons, counting requests per path.
    private static func service(seasons: [Int: [String]], directory: URL, log: PathLog) -> EpisodeHistoryService {
        let session = StubURLProtocol.makeSession { request in
            log.append(request.url!.path)
            let season = Int(request.url!.lastPathComponent) ?? -1
            guard let dates = seasons[season] else {
                return (HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!, Data())
            }
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, seasonJSON(season, airDates: dates))
        }
        return EpisodeHistoryService(apiClient: APIClient(bearerToken: "t", session: session), cacheDirectory: directory)
    }

    private static func tempDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    @Test func walksBackAcrossSeasonsToCoverTheYear() async {
        // Season 2 started 100 days ago, so a year back needs season 1 too, but not
        // season 0 (specials) or anything older.
        let seasons = [1: [Self.day(-400), Self.day(-300)], 2: [Self.day(-100), Self.day(-7)]]
        let log = PathLog()
        let directory = Self.tempDirectory()
        let service = Self.service(seasons: seasons, directory: directory, log: log)
        let show = EpisodeHistoryService.ShowRef(tmdbId: 9, latestSeason: 2, latestAirDate: Self.day(-7))

        await service.refresh([show], now: Self.now)

        #expect(Set(log.paths) == ["/3/tv/9/season/2", "/3/tv/9/season/1"])
        let year = service.storedEpisodes(for: show, since: EpisodeHistoryService.cutoff(from: Self.now))
        #expect(year.map(\.airDate) == [Self.day(-100), Self.day(-7), Self.day(-300)])
    }

    @Test func aShortWindowReadsOnlyTheCurrentSeason() async {
        let seasons = [1: [Self.day(-400)], 2: [Self.day(-100), Self.day(-7)]]
        let directory = Self.tempDirectory()
        let service = Self.service(seasons: seasons, directory: directory, log: PathLog())
        let show = EpisodeHistoryService.ShowRef(tmdbId: 9, latestSeason: 2, latestAirDate: Self.day(-7))
        await service.refresh([show], now: Self.now)

        let week = service.storedEpisodes(for: show, since: EpisodeHistoryService.cutoff(from: Self.now, lookbackDays: 30))

        #expect(week.map(\.airDate) == [Self.day(-7)])
    }

    @Test func finishedSeasonsAreNeverFetchedTwice() async {
        let seasons = [1: [Self.day(-300)], 2: [Self.day(-100), Self.day(-7)]]
        let log = PathLog()
        let directory = Self.tempDirectory()
        let show = EpisodeHistoryService.ShowRef(tmdbId: 9, latestSeason: 2, latestAirDate: Self.day(-7))
        await Self.service(seasons: seasons, directory: directory, log: log).refresh([show], now: Self.now)
        let afterFirst = log.paths.count

        // Same folder, as after a relaunch, and nothing new has aired.
        await Self.service(seasons: seasons, directory: directory, log: log).refresh([show], now: Self.now)

        #expect(log.paths.count == afterFirst)
    }

    @Test func showsThatEndedOverAYearAgoAreSkipped() async {
        let log = PathLog()
        let service = Self.service(seasons: [1: [Self.day(-500)]], directory: Self.tempDirectory(), log: log)

        await service.refresh([EpisodeHistoryService.ShowRef(tmdbId: 9, latestSeason: 1, latestAirDate: Self.day(-500))], now: Self.now)

        #expect(log.paths.isEmpty)
    }

    @Test func timelineAddsHistoryWithinTheLookbackOnly() {
        let show = TrackedShow(tmdbId: 9, title: "Weekly")
        show.lastEpisodeAirDate = Self.day(-7)
        show.lastEpisodeSeason = 2
        show.lastEpisodeNumber = 9
        show.nextEpisodeAirDate = Self.day(0)
        show.nextEpisodeSeason = 2
        show.nextEpisodeNumber = 10

        let history: [Episode] = [-63, -14, -7, 0].enumerated().map { index, offset in
            Episode(id: 100 + index, name: nil, overview: nil, airDate: Self.day(offset), episodeNumber: 7 + index, seasonNumber: 2, runtime: nil, stillPath: nil)
        }

        let month = EpisodeTimeline.episodes(for: [show], history: [9: history], now: Self.now, lookbackDays: 30)

        // -63 is outside the month. -7 and today appear once each, though history,
        // "last" and "next" all name them.
        #expect(month.map(\.episode.episodeNumber) == [8, 9, 10])
        #expect(Set(month.map(\.id)).count == month.count)
    }

    @Test func aSeasonDroppedInOneDayReadsInEpisodeOrder() {
        let show = Show(id: 1, name: "Blade Runner 2099", posterPath: nil, status: nil, networks: [], nextEpisodeToAir: nil, lastEpisodeToAir: nil)
        let episodes = [8, 1, 2].map { number in
            UpcomingEpisode(show: show, episode: Episode(id: number, name: nil, overview: nil, airDate: "2026-11-24", episodeNumber: number, seasonNumber: 1, runtime: nil, stillPath: nil))
        }
        #expect(episodes.sorted(by: UpcomingEpisode.isOrderedBefore).map(\.episode.episodeNumber) == [1, 2, 8])
    }

    @Test func distantDatesCarryTheirYear() {
        let lastYear = Self.calendar.date(byAdding: .day, value: -300, to: Self.now)!
        let label = DayBucket.bucket(for: lastYear, now: Self.now, calendar: Self.calendar).label
        #expect(label.hasSuffix("2026") || label.hasSuffix("2025"))
        #expect(label.contains(","))
    }
}

private final class PathLog: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []
    func append(_ path: String) { lock.lock(); storage.append(path); lock.unlock() }
    var paths: [String] { lock.lock(); defer { lock.unlock() }; return storage }
}
