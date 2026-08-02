import WidgetKit
import NextUpKit

/// Bridges the main app's tracked-show data to the widget extension via the
/// shared App Group defaults. The widget only ever reads that snapshot — it never
/// touches SwiftData or the network itself.
enum WidgetService {
    static let widgetKind = "NextUpWidget"

    @MainActor
    static func refreshSnapshot(from trackedShows: [TrackedShow]) async {
        let snapshot = WidgetSnapshotBuilder.build(from: trackedShows)
        // Poster bytes are fetched off the main actor; the snapshot is a plain value type.
        let withPosters = await WidgetPosterLoader.attachPosters(to: snapshot)

        WidgetSnapshotStore.write(withPosters)
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
    }

    static func clearSnapshot() {
        WidgetSnapshotStore.clear()
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
    }
}
