import Foundation
import Testing
@testable import NextUpKit

struct EpisodeTimelineTests {
    private static var now: Date {
        var components = DateComponents()
        components.year = 2026; components.month = 8; components.day = 6; components.hour = 10
        return Calendar.current.date(from: components)!
    }

    private static func dateString(daysFromNow: Int) -> String {
        let day = Calendar.current.date(byAdding: .day, value: daysFromNow, to: Calendar.current.startOfDay(for: now))!
        let formatter = DateFormatter()
        formatter.calendar = Calendar.current
        formatter.timeZone = Calendar.current.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: day)
    }

    private static func show(id: Int, lastDaysFromNow: Int?, nextDaysFromNow: Int?) -> Show {
        func episode(_ offset: Int, _ number: Int) -> Episode {
            Episode(id: id * 100 + number, name: "E\(number)", overview: nil, airDate: dateString(daysFromNow: offset), episodeNumber: number, seasonNumber: 1, runtime: nil, stillPath: nil)
        }
        return Show(
            id: id,
            name: "Show \(id)",
            posterPath: nil,
            status: nil,
            networks: [],
            nextEpisodeToAir: nextDaysFromNow.map { episode($0, 2) },
            lastEpisodeToAir: lastDaysFromNow.map { episode($0, 1) }
        )
    }

    @Test func includesEpisodeThatAiredYesterday() {
        let shows = [Self.show(id: 1, lastDaysFromNow: -1, nextDaysFromNow: 3)]

        let episodes = EpisodeTimeline.episodes(from: shows, now: Self.now)

        #expect(episodes.count == 2)
        #expect(DayBucket.bucket(for: episodes[0].episode.airDateValue!, now: Self.now) == .yesterday)
    }

    @Test func appWindowReachesBackAWeekWhileWidgetWindowDoesNot() {
        let shows = [Self.show(id: 1, lastDaysFromNow: -5, nextDaysFromNow: nil)]

        let appEpisodes = EpisodeTimeline.episodes(from: shows, now: Self.now, lookbackDays: EpisodeTimeline.appLookbackDays)
        let widgetEpisodes = EpisodeTimeline.episodes(from: shows, now: Self.now, lookbackDays: EpisodeTimeline.widgetLookbackDays)

        #expect(appEpisodes.count == 1)
        #expect(widgetEpisodes.isEmpty)
    }

    @Test func episodesBeyondTheAppWindowAreStillExcluded() {
        let shows = [Self.show(id: 1, lastDaysFromNow: -8, nextDaysFromNow: nil)]

        let episodes = EpisodeTimeline.episodes(from: shows, now: Self.now, lookbackDays: EpisodeTimeline.appLookbackDays)

        #expect(episodes.isEmpty)
    }

    @Test func excludesEpisodesOlderThanYesterday() {
        // The point of the window: a show that last aired weeks ago must not lead
        // the list with stale history.
        let shows = [Self.show(id: 1, lastDaysFromNow: -14, nextDaysFromNow: 2)]

        let episodes = EpisodeTimeline.episodes(from: shows, now: Self.now)

        #expect(episodes.count == 1)
        #expect(DayBucket.bucket(for: episodes[0].episode.airDateValue!, now: Self.now) == .weekday("Saturday"))
    }

    @Test func todayAiredEpisodeIsKept() {
        let shows = [Self.show(id: 1, lastDaysFromNow: 0, nextDaysFromNow: nil)]

        let episodes = EpisodeTimeline.episodes(from: shows, now: Self.now)

        #expect(episodes.count == 1)
        #expect(DayBucket.bucket(for: episodes[0].episode.airDateValue!, now: Self.now) == .today)
    }

    @Test func sortsAcrossShowsByAirDate() {
        let shows = [
            Self.show(id: 1, lastDaysFromNow: nil, nextDaysFromNow: 5),
            Self.show(id: 2, lastDaysFromNow: -1, nextDaysFromNow: nil),
            Self.show(id: 3, lastDaysFromNow: nil, nextDaysFromNow: 1)
        ]

        let episodes = EpisodeTimeline.episodes(from: shows, now: Self.now)

        #expect(episodes.map(\.show.id) == [2, 3, 1])
    }

    @Test func deduplicatesSameEpisodeAppearingAsBothLastAndNext() {
        let episode = Episode(id: 99, name: "E1", overview: nil, airDate: Self.dateString(daysFromNow: 0), episodeNumber: 1, seasonNumber: 1, runtime: nil, stillPath: nil)
        let show = Show(id: 1, name: "Show", posterPath: nil, status: nil, networks: [], nextEpisodeToAir: episode, lastEpisodeToAir: episode)

        let episodes = EpisodeTimeline.episodes(from: [show], now: Self.now)

        #expect(episodes.count == 1)
    }
}
