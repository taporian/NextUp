import Foundation

/// Short countdown label for an episode card badge. TMDB only gives a date (no
/// time of day), so this reads as "Today" / "Tomorrow" / "In N days" rather than
/// a time-of-day countdown.
public enum CountdownFormatter {
    public static func string(for date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: now),
            to: calendar.startOfDay(for: date)
        ).day ?? 0

        switch days {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case let d where d > 1: return "In \(d) days"
        default: return "Aired"
        }
    }
}
