import SwiftUI
import SwiftData
import NextUpKit

struct HomeView: View {
    @Query(sort: \TrackedShow.dateAdded) private var trackedShows: [TrackedShow]
    @Environment(\.modelContext) private var modelContext

    @State private var viewModel = HomeViewModel(
        tmdbService: AppEnvironment.tmdbService,
        airScheduleService: AppEnvironment.airScheduleService
    )
    @State private var isSettingsPresented = false
    /// The episode whose detail sheet is open, if any.
    @State private var selectedEpisode: UpcomingEpisode?
    /// Closes the episode sheet on a click outside it, while it's open.
    @State private var outsideClickMonitor = OutsideClickMonitor()
    /// The window's size, which the episode sheet scales to.
    @State private var windowSize: CGSize = .zero
    @State private var isListRevealed = false
    @State private var isManualRefreshing = false
    /// Pending anchor, cancelled and rescheduled while the layout is still settling.
    @State private var anchorTask: Task<Void, Never>?
    /// Bumped by the toolbar's Today button; the list scrolls to today on each change.
    @State private var todayRequest = 0
    /// Keeps the visible rows in place across window resizes and content updates.
    @State private var anchorKeeper = ScrollAnchorKeeper()

    /// The narrowest and shortest the window can be made while the list and the
    /// episode sheet still work: about a card's width, and room for a few of them.
    static let minimumWindowSize = CGSize(width: 360, height: 520)

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("NextUp")
                .toolbar {
                    // Adjacent toolbar items share one background capsule, so the label
                    // needs both a spacer (to leave the buttons' container) and its
                    // background hidden (so it doesn't get a capsule of its own).
                    if #available(macOS 26.0, *) {
                        ToolbarItem(placement: .primaryAction) {
                            lastUpdatedText
                        }
                        .sharedBackgroundVisibility(.hidden)
                        ToolbarSpacer(.fixed, placement: .primaryAction)
                    } else {
                        ToolbarItem(placement: .primaryAction) {
                            lastUpdatedText
                        }
                    }
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button {
                            todayRequest += 1
                        } label: {
                            Label("Jump to Today", systemImage: "scope")
                        }
                        .help("Jump to Today (⌘T)")
                        .handCursor()
                        .keyboardShortcut("t", modifiers: .command)
                        .accessibilityIdentifier("todayButton")
                        .disabled(viewModel.dayGroups.isEmpty)

                        RefreshButton(isLoading: viewModel.isLoading || isManualRefreshing) {
                            refreshEverything()
                        }
                        Button {
                            isSettingsPresented = true
                        } label: {
                            Label("Settings", systemImage: "gearshape")
                        }
                        .help("Settings")
                        .handCursor()
                        .accessibilityIdentifier("settingsButton")
                    }
                }
                .sheet(isPresented: $isSettingsPresented) {
                    SettingsView(onShowsChanged: refreshAfterExternalChange)
                }
                .sheet(item: $selectedEpisode) { episode in
                    EpisodeDetailView(upcomingEpisode: episode, windowSize: windowSize)
                }
                // A click outside the episode sheet closes it, like the ✕ or Esc. Only
                // this sheet: Settings has fields a stray click shouldn't throw away.
                .onChange(of: selectedEpisode == nil) { _, isClosed in
                    if isClosed {
                        outsideClickMonitor.stop()
                    } else {
                        outsideClickMonitor.start { selectedEpisode = nil }
                    }
                }
        }
        .frame(minWidth: Self.minimumWindowSize.width, minHeight: Self.minimumWindowSize.height)
        // ⌘Q closes sheets first: macOS won't quit while one is attached.
        .onReceive(NotificationCenter.default.publisher(for: .nextUpWillQuit)) { _ in
            selectedEpisode = nil
            isSettingsPresented = false
        }
        // Tracked continuously, so an open episode sheet follows a window resize.
        .onGeometryChange(for: CGSize.self) { $0.size } action: { windowSize = $0 }
        .task {
            // Both assignments land in one render pass (no await between them), so the
            // list's first layout is already anchored on today. Scrolling after layout
            // instead makes the jump visible and lands imprecisely in a LazyVStack.
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                viewModel.loadCached(trackedShows: trackedShows)
            }

            await viewModel.refresh(trackedShows: trackedShows, showsProgress: false)
            // Best-effort and throttled to once a day: launch-time sync shouldn't
            // block using the app if it's offline or not yet connected, so failures
            // are silent here — the Settings sheet surfaces errors for an explicit
            // Sync Now instead.
            if AppEnvironment.googleTokenManager.isConnected {
                let result = try? await AppEnvironment.googleDriveSyncService.syncIfDue(into: modelContext)
                if result?.didImportNewFile == true {
                    refreshAfterExternalChange()
                }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if trackedShows.isEmpty {
            EmptyState(
                title: "No Shows Tracked",
                message: "Import a Showly export to see what's coming up next.",
                systemImage: "square.and.arrow.down",
                action: ("Open Settings…", { isSettingsPresented = true })
            )
        } else if viewModel.dayGroups.isEmpty && (viewModel.isLoading || !viewModel.hasLoadedCache) {
            LoadingView()
        } else if viewModel.dayGroups.isEmpty {
            EmptyState(
                title: "Nothing Upcoming",
                message: "None of your tracked shows have new episodes scheduled right now.",
                systemImage: "checkmark.circle"
            )
        } else {
            // The list stays hidden behind the loader until it has actually settled on
            // today. Anchoring costs a layout pass, and revealing before that lands is
            // exactly the shift the user sees — so the swap happens off-screen and only
            // the finished, already-scrolled list is ever shown.
            ZStack {
                if !isListRevealed {
                    LoadingView()
                }
                episodeList
                    .opacity(isListRevealed ? 1 : 0)
            }
            .onAppear(perform: revealListEvenIfAnchoringNeverFires)
        }
    }

    /// Opens anchored on today rather than at the very top: the past year sits above
    /// and is reached by scrolling up, so the default view is what's next.
    ///
    /// Each day is one scroll target (header included), so anchoring lands with the
    /// "Today" header visible rather than scrolled just past it.
    ///
    /// Uses `ScrollViewProxy.scrollTo` rather than `scrollPosition(id:)`: that binding
    /// is two-way, and on first layout the scroll view writes its own position (the
    /// oldest group, at the top) straight back over the value we set. `scrollTo` only
    /// travels one way, so nothing can overwrite it.
    private var episodeList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                // Lazy: the list holds a year of episodes (hundreds of cards), and
                // building them all upfront froze the app for over a second. The whole
                // year is always there, so going back is plain scrolling. Nothing is
                // ever inserted above what you're looking at, which is what made the old
                // "Earlier" link flash and wiggle. The launch anchor lands while the list
                // is still hidden (see `isListRevealed`), so a lazy layout that settles
                // over a few passes is never seen.
                LazyVStack(alignment: .leading, spacing: 8) { listRows() }
                .padding()
                // Anchoring has to wait for the content to have a real height.
                // `onAppear` fires before the scroll view has any geometry, and a
                // `scrollTo` there is silently a no-op — which is why the list kept
                // opening at the top of the past week. This fires the moment the
                // content is actually measured, which is the earliest the scroll can
                // possibly take effect.
                // Re-armed on *every* layout pass until the list is revealed, not just
                // the first. The first non-zero height is often an intermediate pass:
                // anchoring there and stopping leaves a stale offset once the content
                // grows, which is why this worked only sometimes. Each pass restarts a
                // debounce, so the scroll happens once the height has actually settled.
                .onGeometryChange(for: CGFloat.self) { geometry in
                    geometry.size.height
                } action: { contentHeight in
                    guard contentHeight > 0, !isListRevealed else { return }
                    scheduleAnchor(proxy)
                }
            }
            // Keeps the anchored day's header clear of the title bar instead of
            // tucking it directly against the top edge.
            .contentMargins(.top, 12, for: .scrollContent)
            .refreshable {
                await viewModel.refresh(trackedShows: trackedShows)
            }
            // A lazy list re-estimates row heights on resize, and when rows change, and
            // would jump. Put the row that was at the top back where it was.
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { anchorKeeper.recordViewport(height: $0) }
            // The keeper decides whether an offset change was the user scrolling (see
            // ScrollAnchorKeeper); a resize moves the offset too.
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { _, _ in
                if isListRevealed { anchorKeeper.scrolled() }
            }
            .onChange(of: windowSize) { restoreAnchor(proxy) }
            // A refresh or a background history download can add rows above.
            .onChange(of: viewModel.dayGroups.flatMap { $0.episodes.map(\.id) }) { restoreAnchor(proxy) }
            .onChange(of: todayRequest) {
                guard let focusGroupId = viewModel.focusGroupId else { return }
                withAnimation(.easeInOut(duration: 0.35)) {
                    proxy.scrollTo(focusGroupId, anchor: .top)
                }
                captureAnchorAfterScroll()
            }
        }
    }

    @ViewBuilder
    private func listRows() -> some View {
        // Headers and cards are siblings, not one block per day: each is its own scroll
        // target, so the lazy list's position tracking pins the small row at the top
        // edge rather than a whole day whose top may be off screen and whose height is
        // still an estimate. A day's header carries the day's id, so scrolling to a
        // day lands on its header.
        ForEach(viewModel.dayGroups) { group in
            SectionHeader(title: group.bucket.label)
                .accessibilityIdentifier("dayHeader")
                .modifier(TracksRowFrame(id: group.id, keeper: anchorKeeper))
                .id(group.id)
            ForEach(group.episodes) { episode in
                Button {
                    selectedEpisode = episode
                } label: {
                    EpisodeCard(upcomingEpisode: episode)
                }
                .buttonStyle(EpisodeCardButtonStyle())
                .accessibilityIdentifier("episodeCard")
                .modifier(TracksRowFrame(id: episode.id, keeper: anchorKeeper))
                .id(episode.id)
            }
        }
    }

    private func restoreAnchor(_ proxy: ScrollViewProxy) {
        guard isListRevealed else { return }
        anchorKeeper.restore(using: proxy)
        // Once more after the layout settles, for any re-estimate that lands late.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            anchorKeeper.restore(using: proxy)
        }
    }

    /// The app's own scrolls don't always report a scroll phase, so the anchor is
    /// taken explicitly once they've landed.
    private func captureAnchorAfterScroll() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            anchorKeeper.capture()
        }
    }

    /// Debounces against layout: every new content height cancels the pending anchor
    /// and restarts the wait, so the scroll only runs once the height has held steady.
    /// Runs off the layout pass too — scrolling from inside `onGeometryChange` is
    /// mid-layout, where SwiftUI discards it.
    private func scheduleAnchor(_ proxy: ScrollViewProxy) {
        anchorTask?.cancel()
        anchorTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled else { return }

            if let focusGroupId = viewModel.focusGroupId {
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    proxy.scrollTo(focusGroupId, anchor: .top)
                }
            }

            // One frame for the scroll to land before the list becomes visible.
            try? await Task.sleep(for: .milliseconds(32))
            guard !Task.isCancelled else { return }
            revealList()
        }
    }

    /// Failsafe: never leave the list stuck invisible if anchoring can't run. Set well
    /// clear of the debounce so it can't pre-empt a legitimate anchor.
    private func revealListEvenIfAnchoringNeverFires() {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            revealList()
        }
    }

    private func revealList() {
        guard !isListRevealed else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { isListRevealed = true }
        // The launch anchor is a scroll too; take it as the starting point.
        captureAnchorAfterScroll()
    }

    @ViewBuilder
    private var lastUpdatedText: some View {
        if let lastUpdatedLabel {
            Text(lastUpdatedLabel)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                // `ToolbarSpacer` has no width of its own to tune, so the gap it
                // leaves is trimmed slightly from this side instead.
                .padding(.trailing, -6)
        }
    }

    private var lastUpdatedLabel: String? {
        guard let lastRefreshedAt = viewModel.lastRefreshedAt else { return nil }
        if Calendar.current.isDateInToday(lastRefreshedAt) {
            return "Updated \(lastRefreshedAt.formatted(date: .omitted, time: .shortened))"
        }
        return "Updated \(lastRefreshedAt.formatted(date: .abbreviated, time: .shortened))"
    }

    /// The toolbar refresh updates everything: it forces a Drive sync (bypassing the
    /// daily throttle — an explicit tap should always sync) and then re-fetches from
    /// TMDB. Tracked shows are re-read in between, since the sync may have added some.
    private func refreshEverything() {
        guard !isManualRefreshing else { return }
        isManualRefreshing = true
        Task {
            defer { isManualRefreshing = false }
            if AppEnvironment.googleTokenManager.isConnected {
                try? await AppEnvironment.googleDriveSyncService.sync(into: modelContext)
            }
            let shows = (try? modelContext.fetch(FetchDescriptor<TrackedShow>())) ?? trackedShows
            await viewModel.refresh(trackedShows: shows)
        }
    }

    /// `@Query`'s `trackedShows` won't reflect a just-saved import/sync synchronously,
    /// so re-fetch directly and refresh with that instead of waiting on SwiftUI.
    private func refreshAfterExternalChange() {
        guard let freshlyTrackedShows = try? modelContext.fetch(FetchDescriptor<TrackedShow>()) else { return }
        Task { await viewModel.refresh(trackedShows: freshlyTrackedShows) }
    }
}

/// Reports a row's frame in the scroll view to the anchor keeper.
private struct TracksRowFrame: ViewModifier {
    let id: String
    let keeper: ScrollAnchorKeeper

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .scrollView) } action: { keeper.record(row: id, frame: $0) }
            .onDisappear { keeper.forget(row: id) }
    }
}
