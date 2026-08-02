import Foundation
import Testing
@testable import NextUpKit

struct WidgetRowAllocatorTests {
    private static var now: Date {
        var components = DateComponents()
        components.year = 2026; components.month = 8; components.day = 6; components.hour = 10
        return Calendar.current.date(from: components)!
    }

    private static func episodes(daysFromNow: Int, count: Int, idOffset: Int) -> [WidgetEpisode] {
        let day = Calendar.current.date(byAdding: .day, value: daysFromNow, to: Calendar.current.startOfDay(for: now))!
        let formatter = DateFormatter()
        formatter.calendar = Calendar.current
        formatter.timeZone = Calendar.current.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        let airDate = formatter.string(from: day)
        return (0..<count).map { index in
            WidgetEpisode(id: idOffset + index, showName: "Show \(idOffset + index)", posterPath: nil, networkName: nil, seasonNumber: 1, episodeNumber: 1, episodeName: nil, airDate: airDate)
        }
    }

    /// Counts how many of the selection fell into each day bucket.
    private static func distribution(_ selected: [WidgetEpisode]) -> (yesterday: Int, today: Int, tomorrow: Int, later: Int) {
        var result = (yesterday: 0, today: 0, tomorrow: 0, later: 0)
        for episode in selected {
            switch DayBucket.bucket(for: episode.airDateValue!, now: now) {
            case .yesterday: result.yesterday += 1
            case .today: result.today += 1
            case .tomorrow: result.tomorrow += 1
            case .weekday, .date: result.later += 1
            }
        }
        return result
    }

    private static func select(yesterday: Int = 0, today: Int = 0, tomorrow: Int = 0, later: Int = 0, rows: Int = 6, yesterdayCap: Int = 2) -> (yesterday: Int, today: Int, tomorrow: Int, later: Int) {
        let pool = episodes(daysFromNow: -1, count: yesterday, idOffset: 100)
            + episodes(daysFromNow: 0, count: today, idOffset: 200)
            + episodes(daysFromNow: 1, count: tomorrow, idOffset: 300)
            + episodes(daysFromNow: 4, count: later, idOffset: 400)
        return distribution(WidgetRowAllocator.select(pool, rows: rows, yesterdayCap: yesterdayCap, now: now))
    }

    // Each case below is a row of the agreed allocation table.

    @Test func busyTodayClaimsTheWholeWidgetAndDropsYesterday() {
        let result = Self.select(yesterday: 10, today: 10)
        #expect(result == (yesterday: 0, today: 6, tomorrow: 0, later: 0))
    }

    @Test func withoutTodayOrTomorrowYesterdayKeepsTwoRows() {
        let result = Self.select(yesterday: 10, later: 10)
        #expect(result == (yesterday: 2, today: 0, tomorrow: 0, later: 4))
    }

    @Test func yesterdayKeepsTwoRowsWhenOnlyLaterEpisodesCompete() {
        let result = Self.select(yesterday: 10, today: 4, later: 5)
        #expect(result == (yesterday: 2, today: 4, tomorrow: 0, later: 0))
    }

    @Test func tomorrowHalvesYesterdayToOneRow() {
        let result = Self.select(yesterday: 10, today: 4, tomorrow: 5)
        #expect(result == (yesterday: 1, today: 4, tomorrow: 1, later: 0))
    }

    @Test func tomorrowFillsBehindASingleYesterdayRow() {
        let result = Self.select(yesterday: 7, tomorrow: 10)
        #expect(result == (yesterday: 1, today: 0, tomorrow: 5, later: 0))
    }

    @Test func tomorrowWinsTheLastRowOverYesterday() {
        // Only one row is left after today: a not-yet-aired episode beats a missed one.
        let result = Self.select(yesterday: 10, today: 5, tomorrow: 10)
        #expect(result == (yesterday: 0, today: 5, tomorrow: 1, later: 0))
    }

    @Test func smallWidgetNeverSpendsItsRowOnYesterday() {
        let result = Self.select(yesterday: 10, today: 3, rows: 1, yesterdayCap: 0)
        #expect(result == (yesterday: 0, today: 1, tomorrow: 0, later: 0))
    }

    @Test func mediumWidgetAllowsASingleYesterdayRow() {
        let result = Self.select(yesterday: 10, today: 2, rows: 3, yesterdayCap: 1)
        #expect(result == (yesterday: 1, today: 2, tomorrow: 0, later: 0))
    }

    @Test func busyTodayFillsMediumAndStillDropsYesterday() {
        let result = Self.select(yesterday: 10, today: 5, rows: 3, yesterdayCap: 1)
        #expect(result == (yesterday: 0, today: 3, tomorrow: 0, later: 0))
    }

    @Test func yesterdayOnlyStillRendersRatherThanShowingAnEmptyWidget() {
        let result = Self.select(yesterday: 4, rows: 1, yesterdayCap: 0)
        #expect(result == (yesterday: 1, today: 0, tomorrow: 0, later: 0))
    }

    @Test func cappedYesterdayKeepsTheLatestAiringNotTheEarliest() {
        // Same air date, so ordering follows the input; the tail must survive.
        let pool = Self.episodes(daysFromNow: -1, count: 3, idOffset: 100)
            + Self.episodes(daysFromNow: 3, count: 5, idOffset: 400)

        let selected = WidgetRowAllocator.select(pool, rows: 6, yesterdayCap: 2, now: Self.now)

        #expect(selected.prefix(2).map(\.id) == [101, 102])
    }
}
