import Foundation

/// One day-bucket's worth of widget episodes.
public struct WidgetDayGroup: Identifiable, Sendable {
    public var id: String { label }
    public let label: String
    public let episodes: [WidgetEpisode]
}

public enum WidgetDayGrouping {
    /// Groups widget episodes by day, keeping the original `WidgetEpisode` values.
    ///
    /// Deliberately does not route through `UpcomingEpisode`/`DayGrouping`: that
    /// round-trip rebuilds episodes from `posterPath` alone and would silently drop
    /// the embedded `posterData` the widget needs to draw its artwork.
    public static func group(_ episodes: [WidgetEpisode], now: Date = Date(), calendar: Calendar = .current) -> [WidgetDayGroup] {
        let sorted = episodes.sorted(by: WidgetEpisode.isOrderedBefore)

        var groups: [WidgetDayGroup] = []
        for episode in sorted {
            guard let airDate = episode.airDateValue else { continue }
            let label = DayBucket.bucket(for: airDate, now: now, calendar: calendar).label

            if let last = groups.last, last.label == label {
                groups[groups.count - 1] = WidgetDayGroup(label: label, episodes: last.episodes + [episode])
            } else {
                groups.append(WidgetDayGroup(label: label, episodes: [episode]))
            }
        }
        return groups
    }
}
