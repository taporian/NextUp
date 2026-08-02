import Foundation
import Testing
@testable import NextUpKit

struct WidgetDayGroupingTests {
    private static var now: Date {
        var components = DateComponents()
        components.year = 2026; components.month = 8; components.day = 6; components.hour = 10
        return Calendar.current.date(from: components)!
    }

    private static func episode(id: Int, daysFromNow: Int, posterData: Data?) -> WidgetEpisode {
        let day = Calendar.current.date(byAdding: .day, value: daysFromNow, to: Calendar.current.startOfDay(for: now))!
        let formatter = DateFormatter()
        formatter.calendar = Calendar.current
        formatter.timeZone = Calendar.current.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return WidgetEpisode(id: id, showName: "Show \(id)", posterPath: "/p.jpg", networkName: nil, seasonNumber: 1, episodeNumber: 1, episodeName: nil, airDate: formatter.string(from: day), posterData: posterData)
    }

    @Test func groupsByDayAndPreservesPosterData() {
        // Regression test: grouping used to round-trip through `UpcomingEpisode`,
        // which rebuilt episodes from `posterPath` only and silently discarded the
        // embedded artwork, leaving the widget showing placeholders.
        let bytes = Data([0xFF, 0xD8])
        let episodes = [
            Self.episode(id: 1, daysFromNow: 0, posterData: bytes),
            Self.episode(id: 2, daysFromNow: 0, posterData: bytes),
            Self.episode(id: 3, daysFromNow: 1, posterData: bytes)
        ]

        let groups = WidgetDayGrouping.group(episodes, now: Self.now)

        #expect(groups.map(\.label) == ["Today", "Tomorrow"])
        #expect(groups[0].episodes.count == 2)
        #expect(groups.flatMap(\.episodes).allSatisfy { $0.posterData == bytes })
    }

    @Test func sortsUnorderedEpisodesByAirDate() {
        let episodes = [
            Self.episode(id: 1, daysFromNow: 2, posterData: nil),
            Self.episode(id: 2, daysFromNow: 0, posterData: nil)
        ]

        let groups = WidgetDayGrouping.group(episodes, now: Self.now)

        #expect(groups.first?.label == "Today")
        #expect(groups.first?.episodes.first?.id == 2)
    }

    @Test func dropsEpisodesWithUnparsableAirDate() {
        let broken = WidgetEpisode(id: 9, showName: "Broken", posterPath: nil, networkName: nil, seasonNumber: 1, episodeNumber: 1, episodeName: nil, airDate: "not-a-date")

        let groups = WidgetDayGrouping.group([broken], now: Self.now)

        #expect(groups.isEmpty)
    }
}
