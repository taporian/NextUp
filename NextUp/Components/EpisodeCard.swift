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

/// Makes a card read as clickable without decorating it: the pointing-hand cursor, a
/// faint outline on hover and a slight press, nothing more. The card itself stays exactly as it was.
struct EpisodeCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverableCard(isPressed: configuration.isPressed) {
            configuration.label
        }
    }

    private struct HoverableCard<Content: View>: View {
        let isPressed: Bool
        @ViewBuilder let content: Content
        @State private var isHovered = false

        var body: some View {
            content
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(.primary.opacity(isHovered ? 0.14 : 0), lineWidth: 1)
                }
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .scaleEffect(isPressed ? 0.99 : 1)
                .pointerStyle(.link)
                .animation(.easeOut(duration: 0.12), value: isHovered)
                .animation(.easeOut(duration: 0.08), value: isPressed)
                .onHover { isHovered = $0 }
        }
    }
}
