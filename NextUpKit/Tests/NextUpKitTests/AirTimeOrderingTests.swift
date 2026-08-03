import Foundation
import Testing
@testable import NextUpKit

/// The ordering rules once real air times exist:
/// within a day, episodes with no known time come first, then timed ones in
/// chronological order (10am before 7pm).
struct AirTimeOrderingTests {
    private static let localZone = TimeZone.current.identifier

    private static func episode(id: Int, name: String, airDate: String, airTime: String?) -> UpcomingEpisode {
        let show = Show(id: id, name: name, posterPath: nil, status: nil, networks: [], nextEpisodeToAir: nil, lastEpisodeToAir: nil)
        let ep = Episode(id: id, name: nil, overview: nil, airDate: airDate, episodeNumber: 1, seasonNumber: 1, runtime: nil, stillPath: nil)
        return UpcomingEpisode(show: show, episode: ep, airTime: airTime, airTimeZone: airTime == nil ? nil : localZone)
    }

    @Test func timedEpisodesSortChronologicallyWithinADay() {
        let evening = Self.episode(id: 1, name: "Evening Show", airDate: "2026-08-09", airTime: "19:00")
        let morning = Self.episode(id: 2, name: "Morning Show", airDate: "2026-08-09", airTime: "10:00")

        let ordered = [evening, morning].sorted(by: UpcomingEpisode.isOrderedBefore)

        #expect(ordered.map(\.show.name) == ["Morning Show", "Evening Show"])
    }

    /// Unknown-time episodes resolve to the start of the day, so they naturally lead the
    /// day's list rather than being guessed into a slot.
    @Test func episodesWithoutAirTimesComeBeforeTimedOnes() {
        let timedMorning = Self.episode(id: 1, name: "Timed 10am", airDate: "2026-08-09", airTime: "10:00")
        let timedEvening = Self.episode(id: 2, name: "Timed 7pm", airDate: "2026-08-09", airTime: "19:00")
        let blankA = Self.episode(id: 3, name: "A No Time", airDate: "2026-08-09", airTime: nil)
        let blankB = Self.episode(id: 4, name: "B No Time", airDate: "2026-08-09", airTime: nil)

        let ordered = [timedEvening, blankB, timedMorning, blankA].sorted(by: UpcomingEpisode.isOrderedBefore)

        #expect(ordered.map(\.show.name) == ["A No Time", "B No Time", "Timed 10am", "Timed 7pm"])
    }

    /// The widget trims yesterday from the front (keeping the latest thing that aired)
    /// and everything else from the back (keeping the soonest thing airing).
    @Test func widgetKeepsLatestOfYesterdayAndEarliestOfUpcoming() {
        let calendar = Calendar.current
        let now = Date()
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"

        func widgetEpisode(id: Int, name: String, dayOffset: Int, time: String) -> WidgetEpisode {
            let day = calendar.date(byAdding: .day, value: dayOffset, to: calendar.startOfDay(for: now))!
            return WidgetEpisode(
                id: id, showName: name, posterPath: nil, networkName: nil,
                seasonNumber: 1, episodeNumber: 1, episodeName: nil,
                airDate: formatter.string(from: day), airTime: time, airTimeZone: Self.localZone
            )
        }

        let pool = [
            widgetEpisode(id: 1, name: "Yesterday 10am", dayOffset: -1, time: "10:00"),
            widgetEpisode(id: 2, name: "Yesterday 7pm", dayOffset: -1, time: "19:00"),
            widgetEpisode(id: 3, name: "Tomorrow 11am", dayOffset: 1, time: "11:00"),
            widgetEpisode(id: 4, name: "Tomorrow 8pm", dayOffset: 1, time: "20:00")
        ]

        // Two rows, one allowed for yesterday: the 7pm one, then the earliest upcoming.
        let selected = WidgetRowAllocator.select(pool, rows: 2, yesterdayCap: 1, now: now)

        #expect(selected.map(\.showName) == ["Yesterday 7pm", "Tomorrow 11am"])
    }
}
