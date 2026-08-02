import SwiftUI
import WidgetKit
import NextUpKit

struct NextUpWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NextUpEntry

    /// Widgets render at a fixed height and cannot scroll, so each family shows only
    /// as many rows as fit without clipping. Anything beyond this lives in the app.
    /// Large fits 6 once day headers and dividers are accounted for; medium drops
    /// the day headers (each row already states its own countdown) to fit 3.
    private var episodeLimit: Int {
        switch family {
        case .systemSmall: 1
        case .systemMedium: 3
        default: 6
        }
    }

    /// How many already-aired episodes each size can spare. Small is a single row —
    /// spending it on yesterday would defeat the point of an at-a-glance "what's
    /// next", so it never shows one.
    private var yesterdayCap: Int {
        switch family {
        case .systemSmall: 0
        case .systemMedium: 1
        default: 2
        }
    }

    private var visibleEpisodes: [WidgetEpisode] {
        WidgetRowAllocator.select(entry.episodes, rows: episodeLimit, yesterdayCap: yesterdayCap)
    }

    var body: some View {
        Group {
            let episodes = visibleEpisodes
            if episodes.isEmpty {
                EmptyWidgetContent()
            } else {
                switch family {
                case .systemSmall:
                    SmallWidgetContent(episode: episodes[0])
                case .systemMedium:
                    CompactWidgetContent(episodes: episodes, generatedAt: entry.generatedAt)
                default:
                    GroupedWidgetContent(episodes: episodes, generatedAt: entry.generatedAt)
                }
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

// MARK: - Small

private struct SmallWidgetContent: View {
    let episode: WidgetEpisode

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                WidgetPoster(data: episode.posterData, width: 40, height: 60)
                Spacer(minLength: 0)
                if let airDate = episode.airDateValue {
                    Text(CountdownFormatter.string(for: airDate))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.tint)
                }
            }

            Spacer(minLength: 0)

            Text(episode.showName)
                .font(.headline)
                .lineLimit(2)

            Text("S\(episode.seasonNumber)E\(episode.episodeNumber)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Medium & Large

/// Medium is too short for day headers plus three rows, and each row already
/// carries its own countdown, so the grouping is dropped here rather than clipped.
private struct CompactWidgetContent: View {
    let episodes: [WidgetEpisode]
    let generatedAt: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(generatedAt: generatedAt)
                .padding(.bottom, 4)

            ForEach(episodes) { episode in
                WidgetEpisodeRow(episode: episode)
                    .padding(.vertical, 1)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct GroupedWidgetContent: View {
    let episodes: [WidgetEpisode]
    let generatedAt: Date?

    /// Groups the widget episodes directly rather than converting them, so the
    /// embedded poster bytes survive to render time.
    private var dayGroups: [WidgetDayGroup] {
        WidgetDayGrouping.group(episodes)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(generatedAt: generatedAt)
                .padding(.bottom, 4)

            ForEach(Array(dayGroups.enumerated()), id: \.element.id) { index, group in
                if index > 0 {
                    Divider().padding(.vertical, 3)
                }

                Text(group.label.uppercased())
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.tint)
                    .padding(.bottom, 1)

                ForEach(group.episodes) { episode in
                    WidgetEpisodeRow(episode: episode)
                        .padding(.vertical, 1)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        // Top alignment matters: without it, content taller than the widget is
        // centred and clipped at BOTH ends, silently hiding the first episodes.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct WidgetHeader: View {
    let generatedAt: Date?

    private var updatedLabel: String {
        guard let generatedAt else { return "NextUp" }
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return "Updated \(formatter.string(from: generatedAt))"
    }

    var body: some View {
        Text(updatedLabel)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct WidgetEpisodeRow: View {
    let episode: WidgetEpisode

    var body: some View {
        HStack(spacing: 8) {
            WidgetPoster(data: episode.posterData, width: 26, height: 39)

            VStack(alignment: .leading, spacing: 0) {
                Text(episode.showName)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Text("S\(episode.seasonNumber)E\(episode.episodeNumber)")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if let airDate = episode.airDateValue {
                Text(CountdownFormatter.string(for: airDate))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Shared pieces

private struct WidgetPoster: View {
    let data: Data?
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        Group {
            if let data, let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(.quaternary)
                    .overlay {
                        Image(systemName: "tv")
                            .font(.system(size: min(width, height) * 0.4))
                            .foregroundStyle(.secondary)
                    }
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

private struct EmptyWidgetContent: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "tv")
                .foregroundStyle(.secondary)
            Text("No Upcoming Episodes")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}
