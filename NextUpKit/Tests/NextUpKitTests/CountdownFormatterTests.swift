import Foundation
import Testing
@testable import NextUpKit

struct CountdownFormatterTests {
    private static var now: Date {
        var components = DateComponents()
        components.year = 2026; components.month = 8; components.day = 6; components.hour = 10
        return Calendar.current.date(from: components)!
    }

    private static func date(daysFromNow: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: daysFromNow, to: Calendar.current.startOfDay(for: now))!
    }

    @Test func labelsForEachOffset() {
        #expect(CountdownFormatter.string(for: Self.date(daysFromNow: 0), now: Self.now) == "Today")
        #expect(CountdownFormatter.string(for: Self.date(daysFromNow: 1), now: Self.now) == "Tomorrow")
        #expect(CountdownFormatter.string(for: Self.date(daysFromNow: 5), now: Self.now) == "In 5 days")
        #expect(CountdownFormatter.string(for: Self.date(daysFromNow: -2), now: Self.now) == "Aired")
    }
}
