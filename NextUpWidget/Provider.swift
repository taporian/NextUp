import WidgetKit
import NextUpKit

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> NextUpEntry {
        NextUpEntry(date: Date(), episodes: Self.placeholderEpisodes)
    }

    func getSnapshot(in context: Context, completion: @escaping (NextUpEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextUpEntry>) -> Void) {
        let entry = currentEntry()
        let nextReload = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date().addingTimeInterval(3600)
        completion(Timeline(entries: [entry], policy: .after(nextReload)))
    }

    /// Reads the snapshot the main app shared via App Group defaults — no network
    /// call, no SwiftData access, matching the widget's read-only role.
    private func currentEntry() -> NextUpEntry {
        let snapshot = WidgetSnapshotStore.read()
        return NextUpEntry(date: Date(), episodes: snapshot?.episodes ?? [], generatedAt: snapshot?.generatedAt)
    }

    private static let placeholderEpisodes: [WidgetEpisode] = [
        WidgetEpisode(id: 1, showName: "Show Title", posterPath: nil, networkName: "Network", seasonNumber: 1, episodeNumber: 1, episodeName: "Episode Name", airDate: "2026-01-01")
    ]
}
