import SwiftUI
import NextUpKit

struct EpisodeCard: View {
    let upcomingEpisode: UpcomingEpisode

    private var episodeLabel: String {
        let code = "S\(upcomingEpisode.episode.seasonNumber)E\(upcomingEpisode.episode.episodeNumber)"
        guard let name = upcomingEpisode.episode.name, !name.isEmpty else { return code }
        return "\(code) · \(name)"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            PosterView(path: upcomingEpisode.show.posterPath, size: .medium)
                .frame(width: 64, height: 96)

            VStack(alignment: .leading, spacing: 4) {
                Text(upcomingEpisode.show.name)
                    .font(.headline)
                    .lineLimit(1)

                Text(episodeLabel)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if let network = upcomingEpisode.show.networks.first?.name {
                    NetworkBadge(name: network)
                }
            }

            Spacer(minLength: 0)

            if let airDate = upcomingEpisode.episode.airDateValue {
                CountdownBadge(airDate: airDate)
            }
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
