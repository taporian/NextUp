import Foundation

/// A plain, `Codable` copy of a `TrackedShow`: every field the app caches about it.
///
/// It exists for the widget. The widget can't open the app's SwiftData store, but it
/// still has to refresh on its own, or it goes stale whenever the app isn't running.
/// The app publishes these records through the App Group, and the widget rebuilds
/// unsaved `TrackedShow`s from them. That way it refreshes with exactly the same code
/// as the app. Because the cached fields travel too, a show whose fetch fails keeps
/// its last known episodes instead of vanishing.
public struct TrackedShowRecord: Codable, Sendable, Equatable {
    public var tmdbId: Int
    public var title: String
    public var dateAdded: Date

    public var posterPath: String?
    public var status: String?
    public var networkName: String?
    public var lastRefreshedAt: Date?

    public var tvdbId: Int?
    public var tvmazeId: Int?
    public var airTime: String?
    public var airTimeZone: String?
    public var airScheduleCheckedAt: Date?

    public var nextEpisodeName: String?
    public var nextEpisodeAirDate: String?
    public var nextEpisodeSeason: Int?
    public var nextEpisodeNumber: Int?
    public var nextEpisodeStillPath: String?
    public var nextEpisodeAirTime: String?

    public var lastEpisodeName: String?
    public var lastEpisodeAirDate: String?
    public var lastEpisodeSeason: Int?
    public var lastEpisodeNumber: Int?
    public var lastEpisodeStillPath: String?
    public var lastEpisodeAirTime: String?
}

public extension TrackedShow {
    var record: TrackedShowRecord {
        TrackedShowRecord(
            tmdbId: tmdbId, title: title, dateAdded: dateAdded,
            posterPath: posterPath, status: status, networkName: networkName, lastRefreshedAt: lastRefreshedAt,
            tvdbId: tvdbId, tvmazeId: tvmazeId, airTime: airTime, airTimeZone: airTimeZone, airScheduleCheckedAt: airScheduleCheckedAt,
            nextEpisodeName: nextEpisodeName, nextEpisodeAirDate: nextEpisodeAirDate, nextEpisodeSeason: nextEpisodeSeason,
            nextEpisodeNumber: nextEpisodeNumber, nextEpisodeStillPath: nextEpisodeStillPath, nextEpisodeAirTime: nextEpisodeAirTime,
            lastEpisodeName: lastEpisodeName, lastEpisodeAirDate: lastEpisodeAirDate, lastEpisodeSeason: lastEpisodeSeason,
            lastEpisodeNumber: lastEpisodeNumber, lastEpisodeStillPath: lastEpisodeStillPath, lastEpisodeAirTime: lastEpisodeAirTime
        )
    }

    /// An unsaved show, never inserted into any `ModelContext`. It is safe to mutate in
    /// place. Nothing it does is persisted except through `record`.
    convenience init(record: TrackedShowRecord) {
        self.init(tmdbId: record.tmdbId, title: record.title, dateAdded: record.dateAdded)
        posterPath = record.posterPath
        status = record.status
        networkName = record.networkName
        lastRefreshedAt = record.lastRefreshedAt
        tvdbId = record.tvdbId
        tvmazeId = record.tvmazeId
        airTime = record.airTime
        airTimeZone = record.airTimeZone
        airScheduleCheckedAt = record.airScheduleCheckedAt
        nextEpisodeName = record.nextEpisodeName
        nextEpisodeAirDate = record.nextEpisodeAirDate
        nextEpisodeSeason = record.nextEpisodeSeason
        nextEpisodeNumber = record.nextEpisodeNumber
        nextEpisodeStillPath = record.nextEpisodeStillPath
        nextEpisodeAirTime = record.nextEpisodeAirTime
        lastEpisodeName = record.lastEpisodeName
        lastEpisodeAirDate = record.lastEpisodeAirDate
        lastEpisodeSeason = record.lastEpisodeSeason
        lastEpisodeNumber = record.lastEpisodeNumber
        lastEpisodeStillPath = record.lastEpisodeStillPath
        lastEpisodeAirTime = record.lastEpisodeAirTime
    }
}
