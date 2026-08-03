import Foundation

/// A compact, denormalized snapshot of the next few upcoming episodes, written by
/// the main app into the shared App Group container. The widget extension only
/// ever reads this file — it never talks to TMDB or SwiftData directly.
public struct WidgetSnapshot: Codable, Sendable {
    public let generatedAt: Date
    public let episodes: [WidgetEpisode]

    public init(generatedAt: Date, episodes: [WidgetEpisode]) {
        self.generatedAt = generatedAt
        self.episodes = episodes
    }
}

public struct WidgetEpisode: Codable, Identifiable, Sendable {
    public let id: Int
    public let showName: String
    public let posterPath: String?
    public let networkName: String?
    public let seasonNumber: Int
    public let episodeNumber: Int
    public let episodeName: String?
    public let airDate: String
    /// The show's broadcast slot, carried so the widget resolves air dates exactly as
    /// the app does. Optional, and absent for shows with no real broadcast time.
    public let airTime: String?
    public let airTimeZone: String?
    /// Poster bytes travel inside the snapshot: a widget renders synchronously and
    /// cannot await a network image, so the containing app pre-fetches a small
    /// thumbnail for it.
    public let posterData: Data?

    public init(id: Int, showName: String, posterPath: String?, networkName: String?, seasonNumber: Int, episodeNumber: Int, episodeName: String?, airDate: String, airTime: String? = nil, airTimeZone: String? = nil, posterData: Data? = nil) {
        self.id = id
        self.showName = showName
        self.posterPath = posterPath
        self.networkName = networkName
        self.seasonNumber = seasonNumber
        self.episodeNumber = episodeNumber
        self.episodeName = episodeName
        self.airDate = airDate
        self.airTime = airTime
        self.airTimeZone = airTimeZone
        self.posterData = posterData
    }

    public func withPosterData(_ data: Data?) -> WidgetEpisode {
        WidgetEpisode(id: id, showName: showName, posterPath: posterPath, networkName: networkName, seasonNumber: seasonNumber, episodeNumber: episodeNumber, episodeName: episodeName, airDate: airDate, airTime: airTime, airTimeZone: airTimeZone, posterData: data)
    }

    public var airDateValue: Date? {
        AirDateResolver.resolve(airDate: airDate, airTime: airTime, timeZoneIdentifier: airTimeZone)
    }

    public var hasKnownAirTime: Bool {
        airTime.map { !$0.isEmpty } ?? false
    }

    /// The air time in the viewer's own timezone, or nil when none is known.
    public var airTimeText: String? {
        guard hasKnownAirTime, let airDateValue else { return nil }
        return airDateValue.formatted(date: .omitted, time: .shortened)
    }
}

public extension UpcomingEpisode {
    var widgetEpisode: WidgetEpisode {
        WidgetEpisode(
            id: episode.id,
            showName: show.name,
            posterPath: show.posterPath,
            networkName: show.networks.first?.name,
            seasonNumber: episode.seasonNumber,
            episodeNumber: episode.episodeNumber,
            episodeName: episode.name,
            airDate: episode.airDate ?? "",
            airTime: airTime,
            airTimeZone: airTimeZone
        )
    }
}

public extension WidgetEpisode {
    /// Reconstructs enough of an `UpcomingEpisode` to reuse `DayGrouping` for the
    /// widget's large size, matching the Home screen's Today/Tomorrow/weekday layout.
    var upcomingEpisode: UpcomingEpisode {
        let networks = networkName.map { [Network(id: 0, name: $0, logoPath: nil, originCountry: nil)] } ?? []
        let show = Show(id: id, name: showName, posterPath: posterPath, status: nil, networks: networks, nextEpisodeToAir: nil, lastEpisodeToAir: nil)
        let episode = Episode(id: id, name: episodeName, overview: nil, airDate: airDate, episodeNumber: episodeNumber, seasonNumber: seasonNumber, runtime: nil, stillPath: nil)
        return UpcomingEpisode(show: show, episode: episode, airTime: airTime, airTimeZone: airTimeZone)
    }
}
