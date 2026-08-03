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

            // The countdown and the air time live in this column rather than a separate
            // trailing one, so both share the card's trailing edge. Previously the time
            // sat in its own column and hung 8pt further right than the countdown, whose
            // text is inset by its capsule padding.
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(upcomingEpisode.show.name)
                            .font(.headline)
                            .lineLimit(1)

                        Text(episodeLabel)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)

                    // `upcomingEpisode.airDateValue`, not `episode.airDateValue` — only
                    // the former accounts for the show's air time and timezone.
                    if let airDate = upcomingEpisode.airDateValue {
                        CountdownBadge(airDate: airDate)
                    }
                }

                Spacer(minLength: 4)

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let network = upcomingEpisode.show.networks.first?.name {
                        NetworkBadge(name: network)
                    }

                    Spacer(minLength: 0)

                    if let airTimeText = upcomingEpisode.airTimeText {
                        Text(airTimeText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            // Matches the countdown capsule's own text inset, so the two
                            // read as one right-hand column instead of the time hanging
                            // out past the badge's text.
                            .padding(.trailing, CountdownBadge.textInset)
                    }
                }
            }
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
