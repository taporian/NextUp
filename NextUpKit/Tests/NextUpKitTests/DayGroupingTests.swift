import Foundation
import Testing
@testable import NextUpKit

/// Uses `Calendar.current`/`TimeZone.current` throughout (matching how
/// `Episode.airDateValue` actually parses `air_date` in production) so these
/// tests pass regardless of which timezone they run in — both the date-string
/// generation and the bucket comparisons stay self-consistent.
struct DayGroupingTests {
    // "Now" pinned to 2026-08-06 10:00 local.
    private static var now: Date {
        var components = DateComponents()
        components.year = 2026; components.month = 8; components.day = 6; components.hour = 10
        return Calendar.current.date(from: components)!
    }

    private static var dayOnlyFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = Calendar.current
        formatter.timeZone = Calendar.current.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }

    private static func date(daysFromNow: Int, hour: Int = 10) -> Date {
        let startOfToday = Calendar.current.startOfDay(for: now)
        let day = Calendar.current.date(byAdding: .day, value: daysFromNow, to: startOfToday)!
        return Calendar.current.date(byAdding: .hour, value: hour, to: day)!
    }

    private static func episode(daysFromNow: Int, showName: String) -> UpcomingEpisode {
        let dateString = dayOnlyFormatter.string(from: date(daysFromNow: daysFromNow))
        let show = Show(id: daysFromNow, name: showName, posterPath: nil, status: nil, networks: [], nextEpisodeToAir: nil, lastEpisodeToAir: nil)
        let ep = Episode(id: daysFromNow, name: nil, overview: nil, airDate: dateString, episodeNumber: 1, seasonNumber: 1, runtime: nil, stillPath: nil)
        return UpcomingEpisode(show: show, episode: ep)
    }

    private static func expectedLabel(daysFromNow: Int, format: String) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar.current
        formatter.dateFormat = format
        return formatter.string(from: date(daysFromNow: daysFromNow))
    }

    @Test func bucketsTodayTomorrowWeekdayAndDatedFuture() {
        let episodes = [
            Self.episode(daysFromNow: 0, showName: "Today Show"),
            Self.episode(daysFromNow: 1, showName: "Tomorrow Show"),
            Self.episode(daysFromNow: 3, showName: "Midweek Show"),
            Self.episode(daysFromNow: 10, showName: "Far Future Show")
        ]

        let groups = DayGrouping.group(episodes, now: Self.now)

        #expect(groups.map(\.bucket.label) == [
            "Today",
            "Tomorrow",
            Self.expectedLabel(daysFromNow: 3, format: "EEEE"),
            Self.expectedLabel(daysFromNow: 10, format: "EEE, MMM d")
        ])
        #expect(groups[0].episodes.first?.show.name == "Today Show")
        #expect(groups[3].episodes.first?.show.name == "Far Future Show")
    }

    @Test func distantEpisodesMonthsOutGetSeparateDatedGroups() {
        // Regression test for the old behaviour, which collapsed everything beyond a
        // week into one "Next Week" bucket and hid the long-range release timeline.
        let episodes = [
            Self.episode(daysFromNow: 30, showName: "Next Month Show"),
            Self.episode(daysFromNow: 60, showName: "Two Months Out Show")
        ]

        let groups = DayGrouping.group(episodes, now: Self.now)

        #expect(groups.count == 2)
        #expect(groups.map(\.bucket.label) == [
            Self.expectedLabel(daysFromNow: 30, format: "EEE, MMM d"),
            Self.expectedLabel(daysFromNow: 60, format: "EEE, MMM d")
        ])
    }

    @Test func sortsUnorderedInputByAirDateBeforeBucketing() {
        // Regression test: callers (e.g. rebuilding from cached TrackedShow order,
        // which is import order, not air-date order) must not need to pre-sort.
        let episodes = [
            Self.episode(daysFromNow: 3, showName: "Midweek Show"),
            Self.episode(daysFromNow: 0, showName: "Today Show"),
            Self.episode(daysFromNow: 1, showName: "Tomorrow Show")
        ]

        let groups = DayGrouping.group(episodes, now: Self.now)

        #expect(groups.map(\.bucket.label) == ["Today", "Tomorrow", Self.expectedLabel(daysFromNow: 3, format: "EEEE")])
    }

    @Test func mergesConsecutiveEpisodesInSameBucket() {
        let episodes = [
            Self.episode(daysFromNow: 0, showName: "A"),
            Self.episode(daysFromNow: 0, showName: "B"),
            Self.episode(daysFromNow: 1, showName: "C")
        ]

        let groups = DayGrouping.group(episodes, now: Self.now)

        #expect(groups.count == 2)
        #expect(groups[0].episodes.count == 2)
        #expect(groups[1].episodes.count == 1)
    }

    @Test func lateNightNowStillBucketsTodayCorrectly() {
        // "Now" at 11:59 PM local should still treat an episode airing "today" as Today.
        let lateNow = Self.date(daysFromNow: 0, hour: 23)
        let todayEpisode = Self.episode(daysFromNow: 0, showName: "Late Night Show")

        let groups = DayGrouping.group([todayEpisode], now: lateNow)

        #expect(groups.first?.bucket == .today)
    }

    @Test func episodeWithUnparsableAirDateIsDropped() {
        let show = Show(id: 1, name: "Broken", posterPath: nil, status: nil, networks: [], nextEpisodeToAir: nil, lastEpisodeToAir: nil)
        let ep = Episode(id: 1, name: nil, overview: nil, airDate: "not-a-date", episodeNumber: 1, seasonNumber: 1, runtime: nil, stillPath: nil)

        let groups = DayGrouping.group([UpcomingEpisode(show: show, episode: ep)], now: Self.now)

        #expect(groups.isEmpty)
    }
}
