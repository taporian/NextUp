import Foundation
import Kingfisher
import NextUpKit

/// Fetches episode details and their artwork ahead of time, so the sheet opens
/// complete instead of loading in front of the user.
///
/// Everything lands on disk: details as TMDB's JSON in Caches, images in Kingfisher's
/// disk cache. A relaunch doesn't download any of it again, and only new or stale
/// episodes cost anything after the first run.
enum EpisodeDetailPrefetcher {
    /// Episodes this far either side of today are prefetched. That's the past week
    /// the list scrolls back through, and the two weeks ahead most likely to be
    /// clicked. Episodes months out are fetched on demand instead.
    static let window = (past: 7, future: 14)

    /// Images kept for a month since last viewed, within a 500 MB cap. Kingfisher's
    /// default of one week would re-download a weekly show's artwork every week.
    static func configureImageCache() {
        let disk = ImageCache.default.diskStorage
        disk.config.expiration = .days(30)
        disk.config.sizeLimit = 500 * 1024 * 1024
    }

    @MainActor private static var current: Task<Void, Never>?

    /// Starts in the background and never blocks the UI. A newer call replaces one
    /// still running, since its list is the more current one.
    @MainActor
    static func prefetch(_ episodes: [UpcomingEpisode], now: Date = Date(), calendar: Calendar = .current) {
        let startOfToday = calendar.startOfDay(for: now)
        let keys = episodes.compactMap { episode -> EpisodeDetailService.Key? in
            guard let airDate = episode.airDateValue,
                  let offset = calendar.dateComponents([.day], from: startOfToday, to: calendar.startOfDay(for: airDate)).day,
                  offset >= -window.past, offset <= window.future else { return nil }
            return EpisodeDetailService.Key(tmdbId: episode.show.id, season: episode.episode.seasonNumber, episode: episode.episode.episodeNumber)
        }
        guard !keys.isEmpty else { return }

        current?.cancel()
        current = Task.detached(priority: .background) {
            // Ratings are per show, and fresh for days, so this is usually only a
            // handful of requests against MDBList's 1,000 a day.
            await AppEnvironment.ratingsService.prefetch(tmdbIds: keys.map(\.tmdbId))
            let bundles = await AppEnvironment.episodeDetailService.prefetch(keys)
            guard !Task.isCancelled else { return }
            let urls = bundles.flatMap { $0.imageURLs(castLimit: EpisodeDetailView.castLimit) }
            // Already-cached images are skipped by the prefetcher itself.
            ImagePrefetcher(urls: urls, options: [.backgroundDecode]).start()
        }
    }
}
