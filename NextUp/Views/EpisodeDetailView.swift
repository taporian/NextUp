import SwiftUI
import Kingfisher
import NextUpKit

/// The sheet that opens when an episode card is clicked. Modelled on Plex's episode
/// page: a wide still fading into the window, the title over it, then the synopsis,
/// who made it, and who is in it.
///
/// It opens immediately with what the card already knows (show, episode, air time)
/// and fills in the rest once TMDB answers, so a click never waits on the network.
struct EpisodeDetailView: View {
    let upcomingEpisode: UpcomingEpisode
    /// The app window's size. The sheet scales with it, so it stays in proportion
    /// while the window is resized, even while it's open.
    var windowSize: CGSize = .zero

    @Environment(\.dismiss) private var dismiss
    @State private var bundle: EpisodeDetailService.Bundle?
    @State private var isLoading = true
    /// Show-level IMDb / Rotten Tomatoes / MyAnimeList ratings. Loaded on their own,
    /// so a slow or missing ratings answer never holds up the rest of the sheet.
    @State private var ratings: ShowRatings?

    private var layout: EpisodeDetailLayout { EpisodeDetailLayout(windowSize: windowSize) }
    /// Also how many portraits the background prefetch downloads per row.
    static let castLimit = 20

    private var show: Show { upcomingEpisode.show }
    private var episode: Episode { upcomingEpisode.episode }
    private var detailKey: EpisodeDetailService.Key {
        EpisodeDetailService.Key(tmdbId: show.id, season: episode.seasonNumber, episode: episode.episodeNumber)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero

                VStack(alignment: .leading, spacing: 22) {
                    metadataRow
                    if let ratings, !ratings.isEmpty {
                        RatingsRow(ratings: ratings)
                    }
                    synopsis
                    if bundle != nil {
                        creditsGrid
                    }
                    castRow(title: "Cast", members: bundle?.episode?.cast ?? [])
                    castRow(title: "Guest Stars", members: bundle?.episode?.distinctGuestStars ?? [])
                }
                .padding(.horizontal, layout.padding)
                .padding(.top, 18)
                .padding(.bottom, 28)
            }
        }
        .scrollIndicators(.automatic)
        .frame(width: layout.width, height: layout.height)
        .accessibilityIdentifier("episodeDetail")
        .background(Self.background)
        .overlay(alignment: .topTrailing) { closeButton }
        .task { await load() }
        .task { await loadRatings() }
    }

    private static let background = Color(nsColor: .windowBackgroundColor)

    // MARK: - Hero

    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            heroImage
                .frame(width: layout.width, height: layout.heroHeight)
                .clipped()

            // Fades the image into the window rather than ending on a hard edge. The
            // title then sits on what is effectively the window background, so it
            // reads in light and dark mode alike.
            LinearGradient(
                stops: [
                    .init(color: Self.background.opacity(0), location: 0.25),
                    .init(color: Self.background.opacity(0.75), location: 0.7),
                    .init(color: Self.background, location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            HStack(alignment: .bottom, spacing: 18) {
                PosterView(path: show.posterPath, size: .medium)
                    .frame(width: layout.posterWidth, height: layout.posterWidth * 1.5)
                    .shadow(color: .black.opacity(0.35), radius: 12, y: 6)

                VStack(alignment: .leading, spacing: 4) {
                    Text(show.name.uppercased())
                        .font(.caption.weight(.semibold))
                        .tracking(0.6)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Text(episodeTitle)
                        .font(.system(size: layout.titleSize, weight: .bold))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Season \(episode.seasonNumber) · Episode \(episode.episodeNumber)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.bottom, 4)
            }
            .padding(.horizontal, layout.padding)
        }
        .frame(height: layout.heroHeight)
    }

    /// The still once it's known. Until then, and for episodes with no still or
    /// backdrop at all, a blurred poster keeps the hero from opening as a grey box.
    @ViewBuilder
    private var heroImage: some View {
        if let url = bundle?.heroImageURL {
            KFImage(url)
                .resizable()
                .fade(duration: 0.25)
                .placeholder { blurredPoster }
                .aspectRatio(contentMode: .fill)
        } else {
            blurredPoster
        }
    }

    private var blurredPoster: some View {
        KFImage(TMDBImage.posterURL(path: show.posterPath, size: .medium))
            .resizable()
            .aspectRatio(contentMode: .fill)
            .blur(radius: 40)
            .opacity(0.6)
    }

    private var episodeTitle: String {
        if let name = bundle?.episode?.name, !name.isEmpty { return name }
        if let name = episode.name, !name.isEmpty { return name }
        return "Episode \(episode.episodeNumber)"
    }

    // MARK: - Metadata

    private var metadataRow: some View {
        FlowLayout(spacing: 12) {
            if let airDate = upcomingEpisode.airDateValue {
                CountdownBadge(airDate: airDate)
                Text(airDateLabel(airDate))
                    .foregroundStyle(.secondary)
            }

            if let runtime = bundle?.episode?.runtime, runtime > 0 {
                Text(Self.runtimeLabel(runtime))
                    .foregroundStyle(.secondary)
            }

            if let rating = bundle?.show?.contentRating() {
                Text(rating)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.secondary.opacity(0.6), lineWidth: 1))
            }

            // Named outright: the ratings row below is for the whole show, and two
            // unlabelled scores side by side read as the same thing.
            if let rating = bundle?.episode?.displayRating {
                EpisodeRatingLink(rating: rating, votes: bundle?.episode?.voteCount ?? 0, key: detailKey)
            }

        }
        .font(.callout)
    }

    private func airDateLabel(_ airDate: Date) -> String {
        let day = airDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        let prefix = airDate > Date() ? "Airs" : "Aired"
        guard let time = upcomingEpisode.airTimeText else { return "\(prefix) \(day)" }
        return "\(prefix) \(day) at \(time)"
    }

    private static func runtimeLabel(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes) min" : "\(minutes / 60) hr \(minutes % 60) min"
    }

    // MARK: - Synopsis

    @ViewBuilder
    private var synopsis: some View {
        if let text = bundle?.synopsis {
            VStack(alignment: .leading, spacing: 6) {
                if bundle?.isShowingShowSynopsis == true {
                    Text("No episode synopsis yet. About the show:")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Text(text)
                    .font(.body)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else if isLoading {
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if bundle == nil {
            HStack(spacing: 10) {
                Text("Couldn't load details for this episode.")
                    .foregroundStyle(.secondary)
                Button("Try Again") { Task { await load() } }
            }
        }
    }

    // MARK: - Credits

    private var creditsGrid: some View {
        let rows: [(String, String)] = [
            ("Directed by", bundle?.episode?.directors ?? []),
            ("Written by", bundle?.episode?.writers ?? []),
            ("Network", show.networks.first.map { [$0.name] } ?? []),
            ("Genre", bundle?.show?.genres.map(\.name) ?? [])
        ]
        .filter { !$0.1.isEmpty }
        .map { ($0.0, ListFormatter.localizedString(byJoining: $0.1)) }

        return Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 6) {
            ForEach(rows, id: \.0) { label, value in
                GridRow {
                    Text(label)
                        .foregroundStyle(.secondary)
                    Text(value)
                        .textSelection(.enabled)
                }
            }
        }
        .font(.callout)
    }

    @ViewBuilder
    private func castRow(title: String, members: [CastMember]) -> some View {
        if !members.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text(title)
                    .font(.headline)

                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(members.prefix(Self.castLimit)) { member in
                            CastPortrait(member: member)
                        }
                    }
                    // Room for the last portrait's label to clear the edge.
                    .padding(.trailing, layout.padding)
                }
                .scrollIndicators(.never)
                // Runs the row edge to edge, so portraits scroll out under the
                // window's edge rather than stopping at the text margin.
                .padding(.horizontal, -layout.padding)
                .contentMargins(.horizontal, layout.padding, for: .scrollContent)
            }
        }
    }

    // MARK: - Chrome

    private var closeButton: some View {
        CloseButton { dismiss() }
            .padding(14)
    }

    // MARK: - Loading

    private func loadRatings() async {
        let service = AppEnvironment.ratingsService
        if let stored = service.stored(tmdbId: show.id) {
            ratings = stored
            guard service.needsFetch(tmdbId: show.id) else { return }
        }
        guard service.isEnabled, let loaded = await service.load(tmdbId: show.id) else { return }
        withAnimation(.easeOut(duration: 0.2)) { ratings = loaded }
    }

    /// Shows what's on disk at once (normally everything, thanks to the background
    /// prefetch), then fetches only if that copy is missing or stale.
    private func load() async {
        let service = AppEnvironment.episodeDetailService
        if let stored = service.stored(detailKey) {
            bundle = stored
            isLoading = false
            guard service.needsFetch(detailKey) else { return }
        } else {
            isLoading = true
        }

        let loaded = await service.load(detailKey)
        withAnimation(.easeOut(duration: 0.2)) {
            if let loaded { bundle = loaded }
            isLoading = false
        }
    }
}

/// "★ 8.6 this episode": the episode's TMDB rating. Clicking opens the episode's own
/// IMDb page, looked up on click (one small request), or its TMDB page if IMDb has none.
private struct EpisodeRatingLink: View {
    let rating: Double
    let votes: Int
    let key: EpisodeDetailService.Key

    @Environment(\.openURL) private var openURL
    @State private var isHovered = false
    @State private var isOpening = false

    var body: some View {
        Button {
            open()
        } label: {
            HStack(spacing: 4) {
                Label(rating.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill")
                    .labelStyle(StarRatingLabelStyle())
                Text("this episode")
                    .foregroundStyle(.tertiary)
                if isOpening {
                    ProgressView().controlSize(.mini)
                }
            }
            .underline(isHovered)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .handCursor()
        .onHover { isHovered = $0 }
        .help("This episode's rating on TMDB, from \(votes) votes. Click to open the episode on IMDb.")
        .accessibilityIdentifier("episodeRatingLink")
    }

    private func open() {
        guard !isOpening else { return }
        isOpening = true
        Task {
            let url = await AppEnvironment.episodeDetailService.episodePageURL(for: key)
            isOpening = false
            openURL(url)
        }
    }
}

/// The sheet's ✕: a small frosted circle that brightens under the pointer, with the
/// pointing-hand cursor, so it reads as clickable over any artwork.
private struct CloseButton: View {
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(isHovered ? .primary : .secondary)
                .frame(width: 26, height: 26)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().fill(.primary.opacity(isHovered ? 0.18 : 0)))
                .scaleEffect(isHovered ? 1.08 : 1)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        // As the sheet's first control it takes keyboard focus on open, and the focus
        // ring drew a blue halo around it over the artwork. Esc still closes the sheet.
        .focusEffectDisabled()
        .keyboardShortcut(.cancelAction)
        .handCursor()
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .help("Close")
        .accessibilityIdentifier("closeDetailButton")
    }
}

/// A cast member's circular headshot with their name and role beneath, as in Plex.
/// Clicking opens their IMDb page in the browser, or their TMDB page when IMDb has none.
private struct CastPortrait: View {
    let member: CastMember

    @Environment(\.openURL) private var openURL
    @State private var isHovered = false
    @State private var isOpening = false

    private static let size: CGFloat = 76

    var body: some View {
        Button {
            open()
        } label: {
            VStack(spacing: 6) {
                KFImage(TMDBImage.profileURL(path: member.profilePath))
                    .resizable()
                    .fade(duration: 0.2)
                    .placeholder { initials }
                    .aspectRatio(contentMode: .fill)
                    .frame(width: Self.size, height: Self.size)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(isHovered ? 0.5 : 0.08), lineWidth: isHovered ? 1.5 : 0.5))
                    .overlay {
                        if isOpening {
                            ProgressView().controlSize(.small)
                        }
                    }

                Text(member.name)
                    .font(.caption.weight(.semibold))
                    .underline(isHovered)
                    .lineLimit(2)

                if let character = member.character, !character.isEmpty {
                    Text(character)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            .multilineTextAlignment(.center)
            .frame(width: 88)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointerStyle(.link)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .help("Open \(member.name) on IMDb")
        .accessibilityIdentifier("castPortrait")
    }

    /// The IMDb id isn't part of the episode's credits, so it's looked up on click:
    /// one small request, rather than one per portrait for every episode prefetched.
    private func open() {
        guard !isOpening else { return }
        isOpening = true
        Task {
            let url = await AppEnvironment.episodeDetailService.profileURL(forPersonId: member.id)
            isOpening = false
            openURL(url)
        }
    }

    /// Shown for people with no photo on TMDB, which is common for guest stars.
    private var initials: some View {
        let letters = member.name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
        return Circle()
            .fill(.quaternary)
            .overlay {
                Text(letters)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
    }
}

/// The show's ratings, as Plex shows them. Anime gets IMDb and MyAnimeList; anything
/// else gets IMDb plus Rotten Tomatoes' critics and audience scores. Each one opens
/// its page on that site.
private struct RatingsRow: View {
    let ratings: ShowRatings

    var body: some View {
        FlowLayout(spacing: 18) {
            // None of these sites rate single episodes reliably, so the row is the
            // show's, and says so.
            Text("Show ratings")
                .font(.callout)
                .foregroundStyle(.tertiary)

            if let imdb = ratings.imdb {
                RatingChip(score: imdb, site: "IMDb", text: Self.tenPoint(imdb.value), suffix: "/10") {
                    SiteBadge(text: "IMDb", foreground: .black, background: Color(red: 0.96, green: 0.77, blue: 0.09))
                }
            }

            if ratings.isAnime {
                if let mal = ratings.myAnimeList {
                    RatingChip(score: mal, site: "MyAnimeList", text: Self.tenPoint(mal.value), suffix: "/10") {
                        SiteBadge(text: "MAL", foreground: .white, background: Color(red: 0.18, green: 0.32, blue: 0.64))
                    }
                }
            } else {
                if let tomatoes = ratings.tomatoes {
                    RatingChip(score: tomatoes, site: "Rotten Tomatoes", detail: ratings.isFresh ? "Fresh, from critics" : "Rotten, from critics", text: Self.percent(tomatoes.value)) {
                        // Rotten is the same tomato, greyed out: the state is told
                        // without borrowing RT's own artwork.
                        Text("🍅").grayscale(ratings.isFresh ? 0 : 1)
                    }
                }
                if let popcorn = ratings.popcorn {
                    RatingChip(score: popcorn, site: "Rotten Tomatoes", detail: "from audiences", text: Self.percent(popcorn.value)) {
                        Text("🍿")
                    }
                }
            }

        }
    }

    private static func tenPoint(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)))
    }

    private static func percent(_ value: Double) -> String {
        "\(Int(value.rounded()))%"
    }
}

private struct RatingChip<Icon: View>: View {
    let score: ShowRatings.Score
    let site: String
    var detail: String? = nil
    let text: String
    var suffix: String? = nil
    @ViewBuilder let icon: Icon

    @Environment(\.openURL) private var openURL
    @State private var isHovered = false

    var body: some View {
        Button {
            if let url = score.url { openURL(url) }
        } label: {
            HStack(spacing: 6) {
                icon
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(text)
                        .font(.callout.weight(.semibold))
                    if let suffix {
                        Text(suffix)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .underline(isHovered && score.url != nil)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(score.url == nil)
        .pointerStyle(score.url == nil ? nil : .link)
        .onHover { isHovered = $0 }
        .help(tooltip)
    }

    private var tooltip: String {
        var parts = ["\(site): \(text)\(suffix ?? "")"]
        if let detail { parts.append(detail) }
        if let votes = score.votes { parts.append("\(votes.formatted()) ratings") }
        return parts.joined(separator: " · ") + (score.url == nil ? "" : ". Click to open.")
    }
}

/// A small coloured wordmark naming the rating's source.
private struct SiteBadge: View {
    let text: String
    let foreground: Color
    let background: Color

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .heavy))
            .foregroundStyle(foreground)
            .padding(.horizontal, 4)
            .padding(.vertical, 1.5)
            .background(background, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
    }
}

private struct StarRatingLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon
                .font(.caption)
                .foregroundStyle(.yellow)
            configuration.title
                .foregroundStyle(.secondary)
        }
    }
}

/// The sheet's size, derived from the window around it.
///
/// At the window size NextUp usually runs at (about 1500×950) this comes out about
/// 30% larger than the original fixed 620×680 sheet. It grows and shrinks with the
/// window, and is always capped to fit inside it: a sheet larger than its window
/// hangs off the window's edges.
struct EpisodeDetailLayout {
    let width: CGFloat
    let height: CGFloat
    let heroHeight: CGFloat
    let posterWidth: CGFloat
    let titleSize: CGFloat
    let padding: CGFloat

    /// The original fixed width, which everything else scales from.
    private static let baseWidth: CGFloat = 620
    /// Room left between the sheet and the window's edges.
    static let sideMargin: CGFloat = 16
    /// The sheet hangs from below the toolbar, so the window's full height isn't
    /// available to it.
    static let verticalAllowance: CGFloat = 72

    init(windowSize: CGSize) {
        // Before the window has been measured, use the size it opens at most often.
        let window = windowSize == .zero ? CGSize(width: 1512, height: 949) : windowSize
        let maxWidth = window.width - Self.sideMargin * 2
        let maxHeight = window.height - Self.verticalAllowance
        width = min(max(window.width * 0.53, 600), 1150, maxWidth)
        height = min(max(window.height * 0.9, 560), 1150, maxHeight)

        let scale = width / Self.baseWidth
        // A phone-width sheet keeps its text readable and its edges tighter, rather
        // than shrinking everything in proportion.
        let isCompact = width < 520
        padding = isCompact ? 18 : 28
        // Wide, but never more than about 40% of the sheet's height, so the
        // synopsis stays above the fold in a short window.
        heroHeight = min(max(300 * scale, 180), height * 0.42)
        posterWidth = isCompact ? 72 : 96 * min(max(scale, 0.85), 1.5)
        titleSize = max(20, 26 * min(scale, 1.35))
    }
}
