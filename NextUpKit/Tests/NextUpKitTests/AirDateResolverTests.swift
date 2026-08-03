import Foundation
import Testing
@testable import NextUpKit

struct AirDateResolverTests {
    /// The real case that motivated this: HBO airs Sunday 9pm New York, which is Monday
    /// in Beirut. TMDB reports only "2026-08-09" (Sunday), so without the air time the
    /// app showed Sunday while the user's phone showed Monday.
    @Test func networkAirTimeResolvesToTheCorrectLocalDay() {
        let resolved = AirDateResolver.resolve(
            airDate: "2026-08-09",
            airTime: "21:00",
            timeZoneIdentifier: "America/New_York"
        )

        var beirut = Calendar(identifier: .gregorian)
        beirut.timeZone = TimeZone(identifier: "Asia/Beirut")!
        let components = beirut.dateComponents([.year, .month, .day, .hour], from: resolved!)

        #expect(components.month == 8)
        #expect(components.day == 10)     // Monday, not Sunday
        #expect(components.hour == 4)
    }

    /// The viewer's timezone is never hardcoded — only the *network's* is. The same
    /// instant simply reads differently depending on the machine's timezone.
    @Test func theSameInstantIsInterpretedInWhicheverTimeZoneTheViewerIsIn() {
        let resolved = AirDateResolver.resolve(
            airDate: "2026-08-09",
            airTime: "21:00",
            timeZoneIdentifier: "America/New_York"
        )!

        func day(in identifier: String) -> Int {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: identifier)!
            return calendar.component(.day, from: resolved)
        }

        #expect(day(in: "America/New_York") == 9)   // still Sunday where it airs
        #expect(day(in: "Asia/Beirut") == 10)
        #expect(day(in: "Asia/Tokyo") == 10)
    }

    /// No air time means no invented one — the date stays a plain local calendar day.
    @Test func missingAirTimeFallsBackToTheCalendarDay() {
        let resolved = AirDateResolver.resolve(airDate: "2026-08-09", airTime: nil, timeZoneIdentifier: nil)!
        let startOfDay = Calendar.current.startOfDay(for: resolved)

        #expect(resolved == startOfDay)
    }

    @Test func emptyAirTimeOrUnknownTimeZoneFallsBackToo() {
        let emptyTime = AirDateResolver.resolve(airDate: "2026-08-09", airTime: "", timeZoneIdentifier: "America/New_York")
        let badZone = AirDateResolver.resolve(airDate: "2026-08-09", airTime: "21:00", timeZoneIdentifier: "Not/AZone")

        #expect(emptyTime == Calendar.current.startOfDay(for: emptyTime!))
        #expect(badZone == Calendar.current.startOfDay(for: badZone!))
    }

    @Test func unparsableDateStaysNil() {
        #expect(AirDateResolver.resolve(airDate: "not-a-date", airTime: "21:00", timeZoneIdentifier: "America/New_York") == nil)
    }
}
