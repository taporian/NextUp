import Foundation
import Testing
@testable import NextUpKit

@MainActor
struct WidgetSnapshotBuilderTests {
    private static func trackedShow(id: Int, name: String, daysFromNow: Int) -> TrackedShow {
        let show = TrackedShow(tmdbId: id, title: name)
        let airDate = Calendar.current.date(byAdding: .day, value: daysFromNow, to: Date())!
        let formatter = DateFormatter()
        formatter.calendar = Calendar.current
        formatter.timeZone = Calendar.current.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        show.nextEpisodeAirDate = formatter.string(from: airDate)
        show.nextEpisodeSeason = 1
        show.nextEpisodeNumber = 1
        return show
    }

    @Test func limitsToRequestedCountSortedByAirDate() {
        let shows = (0..<10).map { Self.trackedShow(id: $0, name: "Show \($0)", daysFromNow: 10 - $0) }

        let snapshot = WidgetSnapshotBuilder.build(from: shows, limit: 8)

        #expect(snapshot.episodes.count == 8)
        #expect(snapshot.episodes.first?.showName == "Show 9")
    }

    @Test func showsWithNoUpcomingEpisodeAreExcluded() {
        let tracked = TrackedShow(tmdbId: 1, title: "Ended Show")
        let snapshot = WidgetSnapshotBuilder.build(from: [tracked])

        #expect(snapshot.episodes.isEmpty)
    }
}

struct WidgetSnapshotStoreTests {
    private func makeTestDefaults() -> (UserDefaults, String) {
        let suiteName = "NextUpKitTests-\(UUID().uuidString)"
        return (UserDefaults(suiteName: suiteName)!, suiteName)
    }

    @Test func roundTripsThroughInjectedDefaults() {
        let (defaults, suiteName) = makeTestDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let snapshot = WidgetSnapshot(generatedAt: Date(), episodes: [
            WidgetEpisode(id: 1, showName: "Silo", posterPath: "/p.jpg", networkName: "Apple TV+", seasonNumber: 3, episodeNumber: 6, episodeName: "The Drive", airDate: "2026-08-06")
        ])

        WidgetSnapshotStore.write(snapshot, defaults: defaults)
        let readBack = WidgetSnapshotStore.read(defaults: defaults)

        #expect(readBack?.episodes.first?.showName == "Silo")
        #expect(readBack?.episodes.first?.airDate == "2026-08-06")
    }

    @Test func clearRemovesTheSnapshot() {
        let (defaults, suiteName) = makeTestDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        WidgetSnapshotStore.write(WidgetSnapshot(generatedAt: Date(), episodes: []), defaults: defaults)
        WidgetSnapshotStore.clear(defaults: defaults)

        #expect(WidgetSnapshotStore.read(defaults: defaults) == nil)
    }

    @Test func missingDefaultsReturnsNilWithoutCrashing() {
        #expect(WidgetSnapshotStore.read(defaults: nil) == nil)
    }

    @Test func emptyStoreReturnsNil() {
        let (defaults, suiteName) = makeTestDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(WidgetSnapshotStore.read(defaults: defaults) == nil)
    }
}
