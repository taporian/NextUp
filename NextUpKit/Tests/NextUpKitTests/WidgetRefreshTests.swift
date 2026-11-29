import Foundation
import Testing
@testable import NextUpKit

/// Covers the widget refreshing on its own and per-episode air times. Every show here
/// is an unsaved `TrackedShow` built from a record, exactly as the widget extension
/// builds them. No `ModelContainer` exists in these tests, as in the extension.
@MainActor
struct WidgetRefreshTests {
    nonisolated private static let tokyo = "Asia/Tokyo"

    // MARK: - Per-episode air times

    @Test func episodeOwnTimeReplacesTheShowsUsualSlot() async {
        // Black Clover's slot is 18:25, but this particular episode aired at 23:00.
        let show = TrackedShow(record: Self.record(tmdbId: 1, airTime: "18:25", tvmazeId: 31396, next: "2026-11-21"))
        let service = AirScheduleService(apiClient: Self.client { _ in nil }, tvMazeService: Self.tvMaze(times: [31396: [("2026-11-21", "23:00")]]))

        await service.refreshEpisodeTimes(for: [show], now: Self.date("2026-11-20"))

        #expect(show.nextEpisodeAirTime == "23:00")
        #expect(show.cachedUpcomingEpisode?.airTime == "23:00")
        #expect(show.cachedUpcomingEpisode?.airTimeZone == Self.tokyo)
    }

    @Test func noMatchingDateFallsBackToTheUsualSlot() async {
        let show = TrackedShow(record: Self.record(tmdbId: 1, airTime: "18:25", tvmazeId: 31396, next: "2026-11-21", nextAirTime: "23:00"))
        let service = AirScheduleService(apiClient: Self.client { _ in nil }, tvMazeService: Self.tvMaze(times: [31396: [("2026-11-28", "18:25")]]))

        await service.refreshEpisodeTimes(for: [show], now: Self.date("2026-11-20"))

        #expect(show.nextEpisodeAirTime == nil)
        #expect(show.cachedUpcomingEpisode?.airTime == "18:25")
    }

    @Test func failedLookupKeepsTheTimeItHad() async {
        let show = TrackedShow(record: Self.record(tmdbId: 1, airTime: "18:25", tvmazeId: 31396, next: "2026-11-21", nextAirTime: "23:00"))
        let failing = TVMazeService(session: StubURLProtocol.makeSession { request in
            (HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!, Data())
        })
        let service = AirScheduleService(apiClient: Self.client { _ in nil }, tvMazeService: failing)

        await service.refreshEpisodeTimes(for: [show], now: Self.date("2026-11-20"))

        #expect(show.nextEpisodeAirTime == "23:00")
    }

    @Test func streamingAndFarOffShowsAreNotLookedUp() async {
        let streaming = TrackedShow(record: Self.record(tmdbId: 1, airTime: nil, tvmazeId: 10, next: "2026-11-21"))
        let farOff = TrackedShow(record: Self.record(tmdbId: 2, airTime: "21:00", tvmazeId: 20, next: "2027-03-01"))
        let requested = RequestLog()
        let tvMaze = TVMazeService(session: StubURLProtocol.makeSession { request in
            requested.append(request.url!.path)
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data("{\"id\": 0}".utf8))
        })
        let service = AirScheduleService(apiClient: Self.client { _ in nil }, tvMazeService: tvMaze)

        await service.refreshEpisodeTimes(for: [streaming, farOff], now: Self.date("2026-11-20"))

        #expect(requested.paths.isEmpty)
    }

    @Test func tmdbMovingToANewEpisodeDropsTheOldEpisodesTime() async {
        let show = TrackedShow(record: Self.record(tmdbId: 7, airTime: "18:25", tvmazeId: 31396, next: "2026-11-21", nextAirTime: "23:00"))
        let tmdb = TMDBService(apiClient: Self.client { id in
            id == 7 ? Self.showJSON(id: 7, next: "2026-11-28", last: "2026-11-21") : nil
        })

        await tmdb.refreshUpcomingEpisodes(for: [show])

        #expect(show.nextEpisodeAirDate == "2026-11-28")
        #expect(show.nextEpisodeAirTime == nil)
    }

    // MARK: - Widget self-refresh

    @Test func refreshPicksUpTheFollowingEpisodeWithoutTheApp() async throws {
        // The cached "next" aired last night; TMDB now knows about the one after it.
        let stale = Self.record(tmdbId: 7, airTime: nil, tvmazeId: nil, next: "2026-11-20")
        let refresher = WidgetRefresher(
            tmdbService: TMDBService(apiClient: Self.client { id in
                id == 7 ? Self.showJSON(id: 7, next: "2026-11-27", last: "2026-11-20") : nil
            }),
            airScheduleService: AirScheduleService(apiClient: Self.client { _ in nil }, tvMazeService: Self.tvMaze(times: [:])),
            posterSession: Self.noPosters
        )

        let result = try #require(await refresher.refresh(records: [stale], previous: nil, now: Self.date("2026-11-21")))

        #expect(result.snapshot.episodes.map(\.airDate).contains("2026-11-27"))
        #expect(result.trackedShows.first?.nextEpisodeAirDate == "2026-11-27")
        #expect(result.trackedShows.first?.lastRefreshedAt != nil)
    }

    @Test func refreshReturnsNilWhenNothingCouldBeFetched() async {
        let refresher = WidgetRefresher(
            tmdbService: TMDBService(apiClient: Self.client { _ in nil }),
            airScheduleService: AirScheduleService(apiClient: Self.client { _ in nil }, tvMazeService: Self.tvMaze(times: [:])),
            posterSession: Self.noPosters
        )

        let result = await refresher.refresh(records: [Self.record(tmdbId: 7, airTime: nil, tvmazeId: nil, next: "2026-11-27")], previous: nil, now: Self.date("2026-11-21"))

        #expect(result == nil)
    }

    @Test func endedShowsAreKeptButNotFetched() async throws {
        let requested = RequestLog()
        var ended = Self.record(tmdbId: 8, airTime: nil, tvmazeId: nil, next: nil)
        ended.status = "Ended"
        let active = Self.record(tmdbId: 7, airTime: nil, tvmazeId: nil, next: "2026-11-20")
        let refresher = WidgetRefresher(
            tmdbService: TMDBService(apiClient: APIClient(bearerToken: "t", session: StubURLProtocol.makeSession { request in
                requested.append(request.url!.path)
                return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Self.showJSON(id: 7, next: "2026-11-27", last: "2026-11-20"))
            })),
            airScheduleService: AirScheduleService(apiClient: Self.client { _ in nil }, tvMazeService: Self.tvMaze(times: [:])),
            posterSession: Self.noPosters
        )

        let result = try #require(await refresher.refresh(records: [ended, active], previous: nil, now: Self.date("2026-11-21")))

        #expect(requested.paths == ["/3/tv/7"])
        #expect(result.trackedShows.map(\.tmdbId) == [8, 7])
    }

    @Test func stalenessThreshold() {
        let now = Self.date("2026-11-21")
        #expect(WidgetRefresher.needsRefresh(nil, now: now))
        #expect(!WidgetRefresher.needsRefresh(WidgetSnapshot(generatedAt: now.addingTimeInterval(-10 * 60), episodes: []), now: now))
        #expect(WidgetRefresher.needsRefresh(WidgetSnapshot(generatedAt: now.addingTimeInterval(-55 * 60), episodes: []), now: now))
    }

    @Test func timelineHasAnEntryAtEachComingMidnight() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Beirut")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 21, hour: 15))!

        let dates = WidgetTimelineSchedule.entryDates(now: now, calendar: calendar)

        #expect(dates.count == 3)
        #expect(dates[0] == now)
        #expect(dates[1] == calendar.date(from: DateComponents(year: 2026, month: 11, day: 22)))
        #expect(dates[2] == calendar.date(from: DateComponents(year: 2026, month: 11, day: 23)))
    }

    @Test func postersAreReusedNotRedownloaded() async {
        let episode = WidgetEpisode(id: 1, showName: "A", posterPath: "/a.jpg", networkName: nil, seasonNumber: 1, episodeNumber: 1, episodeName: nil, airDate: "2026-11-21")
        let previous = WidgetSnapshot(generatedAt: Date(), episodes: [episode.withPosterData(Data([1, 2, 3]))])
        let requested = RequestLog()
        let session = StubURLProtocol.makeSession { request in
            requested.append(request.url!.path)
            return (HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!, Data())
        }

        let result = await WidgetPosterLoader.attachPosters(to: WidgetSnapshot(generatedAt: Date(), episodes: [episode]), reusing: previous, session: session)

        #expect(result.episodes.first?.posterData == Data([1, 2, 3]))
        #expect(requested.paths.isEmpty)
    }

    @Test func recordRoundTripsEveryField() {
        let record = Self.record(tmdbId: 3, airTime: "21:00", tvmazeId: 9, next: "2026-11-25", nextAirTime: "22:00")
        #expect(TrackedShow(record: record).record == record)
    }

    // MARK: - Fixtures

    nonisolated private static func record(tmdbId: Int, airTime: String?, tvmazeId: Int?, next: String?, nextAirTime: String? = nil) -> TrackedShowRecord {
        TrackedShowRecord(
            tmdbId: tmdbId, title: "Show \(tmdbId)", dateAdded: Date(timeIntervalSince1970: 0),
            posterPath: nil, status: nil, networkName: nil, lastRefreshedAt: nil,
            tvdbId: 100, tvmazeId: tvmazeId, airTime: airTime, airTimeZone: airTime == nil ? nil : tokyo,
            // Checked recently, so `refreshSchedules` leaves these alone.
            airScheduleCheckedAt: Date(),
            nextEpisodeName: nil, nextEpisodeAirDate: next, nextEpisodeSeason: next == nil ? nil : 1,
            nextEpisodeNumber: next == nil ? nil : 2, nextEpisodeStillPath: nil, nextEpisodeAirTime: nextAirTime,
            lastEpisodeName: nil, lastEpisodeAirDate: nil, lastEpisodeSeason: nil,
            lastEpisodeNumber: nil, lastEpisodeStillPath: nil, lastEpisodeAirTime: nil
        )
    }

    nonisolated private static func date(_ day: String) -> Date {
        JSONDecoding.tmdbDateOnly.date(from: day)!.addingTimeInterval(12 * 3600)
    }

    /// A TMDB client whose `/3/tv/{id}` answers come from `body`; nil means 404.
    nonisolated private static func client(_ body: @escaping @Sendable (Int) -> Data?) -> APIClient {
        APIClient(bearerToken: "test", session: StubURLProtocol.makeSession { request in
            let id = Int(request.url!.lastPathComponent) ?? -1
            guard let data = body(id) else {
                return (HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!, Data())
            }
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, data)
        })
    }

    nonisolated private static func tvMaze(times: [Int: [(String, String)]]) -> TVMazeService {
        TVMazeService(session: StubURLProtocol.makeSession { request in
            let id = Int(request.url!.lastPathComponent) ?? -1
            let episodes = times[id] ?? []
            let previous = episodes.first.map { "\"previousepisode\": {\"airdate\": \"\($0.0)\", \"airtime\": \"\($0.1)\"}" }
            let next = episodes.dropFirst().first.map { "\"nextepisode\": {\"airdate\": \"\($0.0)\", \"airtime\": \"\($0.1)\"}" }
            let embedded = [previous, next].compactMap { $0 }.joined(separator: ",")
            let json = "{\"id\": \(id), \"_embedded\": {\(embedded)}}"
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(json.utf8))
        })
    }

    nonisolated private static let noPosters = StubURLProtocol.makeSession { request in
        (HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!, Data())
    }

    nonisolated private static func showJSON(id: Int, next: String?, last: String?) -> Data {
        func episode(_ date: String?, number: Int) -> String {
            guard let date else { return "null" }
            return "{\"id\": \(id)\(number), \"name\": \"Ep\", \"overview\": \"\", \"air_date\": \"\(date)\", \"episode_number\": \(number), \"season_number\": 1, \"runtime\": 30, \"still_path\": null}"
        }
        let json = """
        {"id": \(id), "name": "Show \(id)", "poster_path": null, "status": "Returning Series", "networks": [], "next_episode_to_air": \(episode(next, number: 3)), "last_episode_to_air": \(episode(last, number: 2))}
        """
        return Data(json.utf8)
    }
}

private final class RequestLog: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []
    func append(_ path: String) { lock.lock(); storage.append(path); lock.unlock() }
    var paths: [String] { lock.lock(); defer { lock.unlock() }; return storage }
}

@MainActor
struct AirScheduleLookupFailureTests {
    @Test func rateLimitedLookupDoesNotEraseTheKnownSlot() async {
        let show = TrackedShow(tmdbId: 5, title: "South Park")
        show.tvdbId = 75897
        show.airTime = "22:00"
        show.airTimeZone = "America/New_York"
        show.airScheduleCheckedAt = Date()   // tvmazeId missing, so it is looked up again

        let tmdb = APIClient(bearerToken: "t", session: StubURLProtocol.makeSession { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data("{\"tvdb_id\": 75897}".utf8))
        })
        let tvMaze = TVMazeService(session: StubURLProtocol.makeSession { request in
            (HTTPURLResponse(url: request.url!, statusCode: 429, httpVersion: nil, headerFields: nil)!, Data())
        })

        await AirScheduleService(apiClient: tmdb, tvMazeService: tvMaze).refreshSchedules(for: [show])

        #expect(show.airTime == "22:00")
        #expect(show.airTimeZone == "America/New_York")
    }

    @Test func newShowWhoseLookupFailedIsTriedAgainNextRefresh() async {
        // A freshly added show, looked up while TVmaze is rate limiting (a bulk import).
        let show = TrackedShow(tmdbId: 6, title: "New Show")
        let tmdb = APIClient(bearerToken: "t", session: StubURLProtocol.makeSession { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data("{\"tvdb_id\": 1234}".utf8))
        })
        let limited = TVMazeService(session: StubURLProtocol.makeSession { request in
            (HTTPURLResponse(url: request.url!, statusCode: 429, httpVersion: nil, headerFields: nil)!, Data())
        })
        await AirScheduleService(apiClient: tmdb, tvMazeService: limited).refreshSchedules(for: [show])
        #expect(show.airScheduleCheckedAt == nil)

        // Next refresh, TVmaze answers.
        let ok = TVMazeService(session: StubURLProtocol.makeSession { request in
            let body = #"{"id": 77, "schedule": {"time": "21:00"}, "network": {"country": {"timezone": "America/New_York"}}}"#
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
        })
        await AirScheduleService(apiClient: tmdb, tvMazeService: ok).refreshSchedules(for: [show])
        #expect(show.airTime == "21:00")
        #expect(show.tvmazeId == 77)
        #expect(show.airScheduleCheckedAt != nil)
    }

    @Test func showWithNoTimeOnTvmazeIsNotAskedAgainEveryRefresh() async {
        let show = TrackedShow(tmdbId: 7, title: "Streaming Show")
        let tmdb = APIClient(bearerToken: "t", session: StubURLProtocol.makeSession { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data("{\"tvdb_id\": 99}".utf8))
        })
        let noTime = TVMazeService(session: StubURLProtocol.makeSession { request in
            let body = #"{"id": 88, "schedule": {"time": ""}, "webChannel": {"country": null}}"#
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
        })

        await AirScheduleService(apiClient: tmdb, tvMazeService: noTime).refreshSchedules(for: [show])

        #expect(show.airTime == nil)
        #expect(show.airScheduleCheckedAt != nil)
    }
}
