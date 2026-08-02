import Foundation

/// Decides which episodes get the widget's limited rows.
///
/// A plain chronological prefix goes wrong the moment yesterday is busy: ten
/// episodes that already aired would push everything still to come off the widget.
/// Rows are handed out by usefulness instead — what you can watch now first, what
/// you missed last.
///
/// The ladder, in order:
/// 1. **Today** takes everything it needs, up to the whole widget.
/// 2. **Tomorrow** reserves one row — not-yet-aired beats already-missed.
/// 3. **Yesterday** takes up to `yesterdayCap`, halved to 1 whenever tomorrow exists.
/// 4. **Tomorrow** fills further.
/// 5. **Day 2 and beyond** takes whatever is left.
public enum WidgetRowAllocator {
    public static func select(
        _ episodes: [WidgetEpisode],
        rows: Int,
        yesterdayCap: Int,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [WidgetEpisode] {
        guard rows > 0 else { return [] }

        let sorted = episodes.sorted(by: WidgetEpisode.isOrderedBefore)

        var yesterday: [WidgetEpisode] = []
        var today: [WidgetEpisode] = []
        var tomorrow: [WidgetEpisode] = []
        var later: [WidgetEpisode] = []

        for episode in sorted {
            guard let airDate = episode.airDateValue else { continue }
            switch DayBucket.bucket(for: airDate, now: now, calendar: calendar) {
            case .yesterday: yesterday.append(episode)
            case .today: today.append(episode)
            case .tomorrow: tomorrow.append(episode)
            case .weekday, .date: later.append(episode)
            }
        }

        var remaining = rows

        let todayCount = min(today.count, remaining)
        remaining -= todayCount

        let tomorrowReserve = (tomorrow.isEmpty || remaining == 0) ? 0 : 1
        remaining -= tomorrowReserve

        let effectiveYesterdayCap = tomorrow.isEmpty ? yesterdayCap : min(yesterdayCap, 1)
        let yesterdayCount = min(yesterday.count, effectiveYesterdayCap, remaining)
        remaining -= yesterdayCount

        let tomorrowExtra = min(tomorrow.count - tomorrowReserve, remaining)
        remaining -= tomorrowExtra

        let laterCount = min(later.count, remaining)

        var selected: [WidgetEpisode] = []
        // Yesterday trims from the front — a capped yesterday should show what aired
        // *latest*. Every other bucket trims from the back, keeping what airs soonest.
        selected += yesterday.suffix(yesterdayCount)
        selected += today.prefix(todayCount)
        selected += tomorrow.prefix(tomorrowReserve + tomorrowExtra)
        selected += later.prefix(laterCount)

        // Only yesterday has anything, on a size that doesn't allot it rows: show it
        // rather than an empty widget.
        return selected.isEmpty ? Array(sorted.prefix(rows)) : selected
    }
}
