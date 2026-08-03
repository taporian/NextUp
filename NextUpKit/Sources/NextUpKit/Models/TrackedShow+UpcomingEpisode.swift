public extension TrackedShow {
    /// Reconstructs an `UpcomingEpisode` from this show's last-cached TMDB refresh,
    /// with no network call. Powers the instant-paint-from-cache on launch, keeps
    /// showing a show's last known data if its most recent refresh failed, and is
    /// what the widget (which never talks to TMDB directly) reads from.
    var cachedUpcomingEpisode: UpcomingEpisode? {
        episode(name: nextEpisodeName, airDate: nextEpisodeAirDate, season: nextEpisodeSeason, number: nextEpisodeNumber, stillPath: nextEpisodeStillPath)
    }

    /// The most recently aired episode, same cache-only reconstruction. Callers are
    /// responsible for deciding how far back is worth showing.
    var cachedRecentEpisode: UpcomingEpisode? {
        episode(name: lastEpisodeName, airDate: lastEpisodeAirDate, season: lastEpisodeSeason, number: lastEpisodeNumber, stillPath: lastEpisodeStillPath)
    }

    private func episode(name: String?, airDate: String?, season: Int?, number: Int?, stillPath: String?) -> UpcomingEpisode? {
        guard let airDate, let season, let number else { return nil }

        let networks = networkName.map { [Network(id: 0, name: $0, logoPath: nil, originCountry: nil)] } ?? []
        let show = Show(id: tmdbId, name: title, posterPath: posterPath, status: status, networks: networks, nextEpisodeToAir: nil, lastEpisodeToAir: nil)
        let episode = Episode(id: tmdbId, name: name, overview: nil, airDate: airDate, episodeNumber: number, seasonNumber: season, runtime: nil, stillPath: stillPath)
        return UpcomingEpisode(show: show, episode: episode, airTime: airTime, airTimeZone: airTimeZone)
    }
}
