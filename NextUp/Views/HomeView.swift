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
    @State private var isListRevealed = false
    @State private var isManualRefreshing = false
    /// Pending anchor, cancelled and rescheduled while the layout is still settling.
    @State private var anchorTask: Task<Void, Never>?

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
                        RefreshButton(isLoading: viewModel.isLoading || isManualRefreshing) {
                            refreshEverything()
                        }
                        Button {
                            isSettingsPresented = true
                        } label: {
                            Label("Settings", systemImage: "gearshape")
                        }
                    }
                }
                .sheet(isPresented: $isSettingsPresented) {
                    SettingsView(onShowsChanged: refreshAfterExternalChange)
                }
        }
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

    /// Opens anchored on today rather than at the very top — the past week sits above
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
                // Deliberately eager, not a LazyVStack: a scroll target has to already
                // exist to be scrolled to, so with lazy rows the anchor can only land a
                // frame *after* layout — visibly sliding from the top of the past week
                // down to today. Eager layout anchors on the first pass. The list is a
                // couple of weeks of episodes, small enough to build upfront.
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(viewModel.dayGroups) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            SectionHeader(title: group.bucket.label)
                            ForEach(group.episodes) { episode in
                                EpisodeCard(upcomingEpisode: episode)
                            }
                        }
                        .id(group.id)
                    }
                }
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
