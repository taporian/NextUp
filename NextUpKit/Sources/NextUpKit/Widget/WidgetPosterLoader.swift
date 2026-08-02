import Foundation

public enum WidgetPosterLoader {
    /// Downloads a small poster thumbnail for each episode and embeds the bytes in
    /// the snapshot. Episodes whose poster fails to load simply keep `nil` and fall
    /// back to a placeholder in the widget.
    public static func attachPosters(to snapshot: WidgetSnapshot, session: URLSession = .shared) async -> WidgetSnapshot {
        let episodes = await withTaskGroup(of: (Int, WidgetEpisode).self) { group in
            for (index, episode) in snapshot.episodes.enumerated() {
                group.addTask {
                    guard let url = TMDBImage.posterURL(path: episode.posterPath, size: .thumb),
                          let (data, response) = try? await session.data(from: url),
                          (response as? HTTPURLResponse)?.statusCode == 200 else {
                        return (index, episode.withPosterData(nil))
                    }
                    return (index, episode.withPosterData(data))
                }
            }

            var results: [(Int, WidgetEpisode)] = []
            for await result in group { results.append(result) }
            return results.sorted { $0.0 < $1.0 }.map(\.1)
        }

        return WidgetSnapshot(generatedAt: snapshot.generatedAt, episodes: episodes)
    }
}
