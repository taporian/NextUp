import WidgetKit
import NextUpKit

/// Bridges the main app's tracked-show data to the widget extension via the
/// shared App Group defaults. The widget never touches SwiftData. It does refresh from
/// the network on its own, using the tracked-show records published here, so it stays
/// current when the app isn't running.
enum WidgetService {
    static let widgetKind = "NextUpWidget"

    @MainActor
    static func refreshSnapshot(from trackedShows: [TrackedShow]) async {
        let snapshot = WidgetSnapshotBuilder.build(from: trackedShows)
        // Poster bytes are fetched off the main actor; the snapshot is a plain value type.
        let withPosters = await WidgetPosterLoader.attachPosters(to: snapshot)

        WidgetSnapshotStore.write(withPosters)
        WidgetSnapshotStore.writeTrackedShows(trackedShows.map(\.record))
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
    }

    static func clearSnapshot() {
        WidgetSnapshotStore.clear()
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
    }
}
