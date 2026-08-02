import Foundation
import SwiftData

@MainActor
public struct ShowlyImportService {
    public struct ImportResult: Sendable, Equatable {
        public let added: Int
        public let removed: Int
        public var didChange: Bool { added > 0 || removed > 0 }
    }

    public init() {}

    /// Reconciles the tracked-show list against an export: adds any show present in the
    /// export but not yet tracked, and removes any tracked show absent from it.
    ///
    /// A Showly export is a full snapshot of what the user tracks on their phone, not an
    /// incremental diff — a show missing from a fresh export means it was removed there,
    /// so it's removed here too. (Deduped/matched by TMDB id.)
    @discardableResult
    public func importShows(from url: URL, into context: ModelContext) throws -> ImportResult {
        let data = try Data(contentsOf: url)
        let export = try JSONDecoder().decode(ShowlyExport.self, from: data)

        let exportedIds = Set(export.shows.myShows.map(\.tmdbId))
        let existing = try context.fetch(FetchDescriptor<TrackedShow>())
        let existingIds = Set(existing.map(\.tmdbId))

        var added = 0
        for entry in export.shows.myShows where !existingIds.contains(entry.tmdbId) {
            context.insert(TrackedShow(tmdbId: entry.tmdbId, title: entry.title))
            added += 1
        }

        var removed = 0
        for tracked in existing where !exportedIds.contains(tracked.tmdbId) {
            context.delete(tracked)
            removed += 1
        }

        if added > 0 || removed > 0 {
            try context.save()
        }
        return ImportResult(added: added, removed: removed)
    }
}
