import Foundation

/// Shares the widget snapshot between the main app and the widget extension via
/// App Group `UserDefaults`.
///
/// Deliberately not a plain file in the App Group container: a file written by the
/// (quarantined) app can't be opened by the widget extension process — macOS returns
/// EPERM — whereas `UserDefaults` goes through `cfprefsd` and is unaffected. The
/// payload is a small JSON blob (a few KB at most), well within what defaults suits.
public enum WidgetSnapshotStore {
    /// Read from the host bundle's Info.plist, where the build injects it from
    /// `Config/Local.xcconfig` — so the team-specific identifier isn't hardcoded in
    /// source. `Bundle.main` resolves to the app or the widget extension depending on
    /// which process is asking; both carry the key.
    ///
    /// On macOS (unlike iOS) an App Group identifier must be prefixed with the team ID,
    /// otherwise the sandbox silently denies access to the group's container and
    /// defaults domain — see `APP_GROUP_ID` in the xcconfig.
    public static var appGroupIdentifier: String? {
        guard let identifier = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String,
              !identifier.isEmpty,
              // An unexpanded build setting means the xcconfig wasn't picked up.
              !identifier.hasPrefix("$(") else { return nil }
        return identifier
    }

    private static let key = "widget_snapshot"
    private static let trackedShowsKey = "widget_tracked_shows"

    public static var sharedDefaults: UserDefaults? {
        guard let appGroupIdentifier else { return nil }
        return UserDefaults(suiteName: appGroupIdentifier)
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    public static func write(_ snapshot: WidgetSnapshot, defaults: UserDefaults? = sharedDefaults) {
        guard let defaults, let data = try? encoder.encode(snapshot) else { return }
        defaults.set(data, forKey: key)
    }

    public static func read(defaults: UserDefaults? = sharedDefaults) -> WidgetSnapshot? {
        guard let defaults, let data = defaults.data(forKey: key) else { return nil }
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }

    public static func clear(defaults: UserDefaults? = sharedDefaults) {
        defaults?.removeObject(forKey: key)
        defaults?.removeObject(forKey: trackedShowsKey)
    }

    // MARK: - Tracked shows

    /// The app's tracked shows, published so the widget can refresh without the app.
    /// Kept separate from the snapshot: the snapshot is only what fits on screen, but a
    /// refresh has to ask about every show, since any of them can announce an episode.
    public static func writeTrackedShows(_ records: [TrackedShowRecord], defaults: UserDefaults? = sharedDefaults) {
        guard let defaults, let data = try? encoder.encode(records) else { return }
        defaults.set(data, forKey: trackedShowsKey)
    }

    public static func readTrackedShows(defaults: UserDefaults? = sharedDefaults) -> [TrackedShowRecord]? {
        guard let defaults, let data = defaults.data(forKey: trackedShowsKey) else { return nil }
        return try? decoder.decode([TrackedShowRecord].self, from: data)
    }

}
