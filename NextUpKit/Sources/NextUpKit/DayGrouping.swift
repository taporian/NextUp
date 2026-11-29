import Foundation

/// The day-bucket an upcoming episode's air date falls into, relative to "now".
public enum DayBucket: Hashable, Sendable {
    case yesterday
    case today
    case tomorrow
    case weekday(String)
    /// Anything beyond the coming week gets its own dated header (e.g. "Mon, Aug 17")
    /// so the list reads as a real release timeline months out, rather than collapsing
    /// everything distant into a single "Next Week" bucket.
    case date(String)

    public var label: String {
        switch self {
        case .yesterday: "Yesterday"
        case .today: "Today"
        case .tomorrow: "Tomorrow"
        case .weekday(let name): name
        case .date(let formatted): formatted
        }
    }

    public static func bucket(for date: Date, now: Date = Date(), calendar: Calendar = .current) -> DayBucket {
        let startOfToday = calendar.startOfDay(for: now)
        let startOfDate = calendar.startOfDay(for: date)
        let daysFromNow = calendar.dateComponents([.day], from: startOfToday, to: startOfDate).day ?? Int.max

        switch daysFromNow {
        case -1: return .yesterday
        case 0: return .today
        case 1: return .tomorrow
        case 2...6: return .weekday(formatted(date, "EEEE", calendar))
        // More than about six months away (in practice, history a year back) carries
        // its year, or last December would read as this coming one.
        case let days where abs(days) > 180: return .date(formatted(date, "EEE, MMM d, yyyy", calendar))
        default: return .date(formatted(date, "EEE, MMM d", calendar))
        }
    }

    private static func formatted(_ date: Date, _ format: String, _ calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}

/// One day-bucket's worth of upcoming episodes, in air-date order.
public struct DayGroup: Identifiable, Sendable {
    public var id: String { bucket.label }
    public let bucket: DayBucket
    public let episodes: [UpcomingEpisode]
}

public enum DayGrouping {
    /// Groups upcoming episodes into consecutive day buckets (Today / Tomorrow /
    /// weekday name / Next Week), matching the Home screen layout from the product
    /// spec. Sorts by air date first — callers don't need to pre-sort. Episodes
    /// with no resolvable air date are dropped — they can't be placed on a timeline.
    public static func group(_ episodes: [UpcomingEpisode], now: Date = Date(), calendar: Calendar = .current) -> [DayGroup] {
        let sortedEpisodes = episodes.sorted(by: UpcomingEpisode.isOrderedBefore)

        var groups: [DayGroup] = []

        for episode in sortedEpisodes {
            guard let airDate = episode.airDateValue else { continue }
            let bucket = DayBucket.bucket(for: airDate, now: now, calendar: calendar)

            if let last = groups.last, last.bucket == bucket {
                groups[groups.count - 1] = DayGroup(bucket: bucket, episodes: last.episodes + [episode])
            } else {
                groups.append(DayGroup(bucket: bucket, episodes: [episode]))
            }
        }

        return groups
    }
}
