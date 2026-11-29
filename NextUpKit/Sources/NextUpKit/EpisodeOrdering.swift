import Foundation

// TMDB air dates carry a calendar day and no time, so every episode airing on the
// same day compares exactly equal on date alone. Swift's `sort` is not stable, so
// sorting on date alone lets same-day episodes come back in a different order on
// every launch — the list visibly reshuffles itself as the user watches. Falling
// back to show name (then id, for shows sharing a name) makes the order total, so
// a given set of episodes always renders identically.

public extension UpcomingEpisode {
    static func isOrderedBefore(_ lhs: UpcomingEpisode, _ rhs: UpcomingEpisode) -> Bool {
        let lhsDate = lhs.airDateValue ?? .distantFuture
        let rhsDate = rhs.airDateValue ?? .distantFuture
        if lhsDate != rhsDate { return lhsDate < rhsDate }
        if lhs.show.name != rhs.show.name { return lhs.show.name < rhs.show.name }
        if lhs.show.id != rhs.show.id { return lhs.show.id < rhs.show.id }
        // A whole season dropped on one day (streaming) reads in episode order.
        if lhs.episode.seasonNumber != rhs.episode.seasonNumber { return lhs.episode.seasonNumber < rhs.episode.seasonNumber }
        return lhs.episode.episodeNumber < rhs.episode.episodeNumber
    }
}

public extension WidgetEpisode {
    static func isOrderedBefore(_ lhs: WidgetEpisode, _ rhs: WidgetEpisode) -> Bool {
        let lhsDate = lhs.airDateValue ?? .distantFuture
        let rhsDate = rhs.airDateValue ?? .distantFuture
        if lhsDate != rhsDate { return lhsDate < rhsDate }
        if lhs.showName != rhs.showName { return lhs.showName < rhs.showName }
        if lhs.id != rhs.id { return lhs.id < rhs.id }
        if lhs.seasonNumber != rhs.seasonNumber { return lhs.seasonNumber < rhs.seasonNumber }
        return lhs.episodeNumber < rhs.episodeNumber
    }
}
