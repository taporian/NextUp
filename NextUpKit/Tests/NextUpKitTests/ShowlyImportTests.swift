import Foundation
import SwiftData
import Testing
@testable import NextUpKit

@MainActor
struct ShowlyImportTests {
    private func makeInMemoryContext() throws -> ModelContext {
        let container = try ModelContainer(for: TrackedShow.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        return ModelContext(container)
    }

    private func writeExport(tmdbIds: [(id: Int, title: String)]) throws -> URL {
        let shows = tmdbIds.map { "{\"tmId\": \($0.id), \"t\": \"\($0.title)\"}" }.joined(separator: ",")
        let json = "{\"shows\": {\"cH\": [\(shows)]}}"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        try json.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    @Test func importsAllShowsOnFirstRun() throws {
        let url = Bundle.module.url(forResource: "showly_export_sample", withExtension: "json", subdirectory: "Fixtures")!
        let context = try makeInMemoryContext()

        let result = try ShowlyImportService().importShows(from: url, into: context)

        #expect(result.added == 2)
        #expect(result.removed == 0)
        let tracked = try context.fetch(FetchDescriptor<TrackedShow>())
        #expect(tracked.count == 2)
        #expect(Set(tracked.map(\.title)) == ["Silo", "House of the Dragon"])
        #expect(Set(tracked.map(\.tmdbId)) == [125988, 94997])
    }

    @Test func reimportingSkipsAlreadyTrackedShows() throws {
        let url = Bundle.module.url(forResource: "showly_export_sample", withExtension: "json", subdirectory: "Fixtures")!
        let context = try makeInMemoryContext()

        _ = try ShowlyImportService().importShows(from: url, into: context)
        let secondRun = try ShowlyImportService().importShows(from: url, into: context)

        #expect(secondRun.added == 0)
        #expect(secondRun.removed == 0)
        let tracked = try context.fetch(FetchDescriptor<TrackedShow>())
        #expect(tracked.count == 2)
    }

    /// Regression: the import used to be additive-only, so a show removed on the phone
    /// (and so absent from every subsequent export) stayed tracked on the Mac forever,
    /// even across a re-sync — an export is a full snapshot, not a diff to merge.
    @Test func removesShowsAbsentFromANewerExport() throws {
        let context = try makeInMemoryContext()
        let firstExport = try writeExport(tmdbIds: [(1, "Silo"), (2, "Andor")])
        _ = try ShowlyImportService().importShows(from: firstExport, into: context)

        let secondExport = try writeExport(tmdbIds: [(1, "Silo")])
        let result = try ShowlyImportService().importShows(from: secondExport, into: context)

        #expect(result.added == 0)
        #expect(result.removed == 1)
        let tracked = try context.fetch(FetchDescriptor<TrackedShow>())
        #expect(tracked.map(\.tmdbId) == [1])
    }

    @Test func addsAndRemovesInTheSameImport() throws {
        let context = try makeInMemoryContext()
        let firstExport = try writeExport(tmdbIds: [(1, "Silo"), (2, "Andor")])
        _ = try ShowlyImportService().importShows(from: firstExport, into: context)

        let secondExport = try writeExport(tmdbIds: [(1, "Silo"), (3, "Severance")])
        let result = try ShowlyImportService().importShows(from: secondExport, into: context)

        #expect(result.added == 1)
        #expect(result.removed == 1)
        let tracked = try context.fetch(FetchDescriptor<TrackedShow>())
        #expect(Set(tracked.map(\.tmdbId)) == [1, 3])
    }

    /// Import removes anything absent from the file, which makes a bad file destructive:
    /// an empty (or unrelated) JSON would read as "tracks nothing" and wipe the list.
    /// It's rejected before anything is written instead.
    @Test func emptyExportIsRejectedAndChangesNothing() throws {
        let context = try makeInMemoryContext()
        let firstExport = try writeExport(tmdbIds: [(1, "Silo"), (2, "Andor")])
        _ = try ShowlyImportService().importShows(from: firstExport, into: context)

        let emptyExport = try writeExport(tmdbIds: [])

        #expect(throws: ShowlyImportError.noShowsFound) {
            try ShowlyImportService().importShows(from: emptyExport, into: context)
        }
        let tracked = try context.fetch(FetchDescriptor<TrackedShow>())
        #expect(tracked.count == 2)
    }

    @Test func jsonThatIsntAShowlyExportIsRejected() throws {
        let context = try makeInMemoryContext()
        let seeded = try writeExport(tmdbIds: [(1, "Silo")])
        _ = try ShowlyImportService().importShows(from: seeded, into: context)

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        try #"{"movies": [{"title": "Dune"}]}"#.write(to: url, atomically: true, encoding: .utf8)

        #expect(throws: ShowlyImportError.notAShowlyExport) {
            try ShowlyImportService().importShows(from: url, into: context)
        }
        #expect(try context.fetch(FetchDescriptor<TrackedShow>()).count == 1)
    }

    @Test func entriesMissingIdsOrTitlesAreIgnored() throws {
        let context = try makeInMemoryContext()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        let json = #"{"shows": {"cH": [{"tmId": 0, "t": "No Id"}, {"tmId": 5, "t": ""}, {"tmId": 7, "t": "Real Show"}]}}"#
        try json.write(to: url, atomically: true, encoding: .utf8)

        let result = try ShowlyImportService().importShows(from: url, into: context)

        #expect(result.added == 1)
        #expect(try context.fetch(FetchDescriptor<TrackedShow>()).map(\.tmdbId) == [7])
    }
}
