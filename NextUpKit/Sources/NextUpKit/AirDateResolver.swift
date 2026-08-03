import Foundation

/// Turns TMDB's date-only `air_date` into the actual moment an episode airs.
///
/// TMDB gives a calendar day in the *network's* timezone and no time of day, so an HBO
/// show airing Sunday 9pm ET is reported as Sunday — even though in Beirut that moment is
/// Monday 4am. Pairing that date with a real air time and the network's timezone (from
/// TVmaze) yields an absolute instant, which every downstream rule — Yesterday/Today/
/// Tomorrow bucketing, ordering, countdowns — then interprets in the viewer's own
/// timezone automatically.
///
/// When no real air time is known (streaming services mostly, which drop a whole batch at
/// once) it falls back to treating the date as a plain local calendar day. That is the
/// honest answer: inventing a time would shift those episodes to the wrong day.
public enum AirDateResolver {
    public static func resolve(airDate: String, airTime: String?, timeZoneIdentifier: String?) -> Date? {
        if let airTime, !airTime.isEmpty,
           let timeZoneIdentifier,
           let timeZone = TimeZone(identifier: timeZoneIdentifier),
           let exact = formatter(for: timeZone).date(from: "\(airDate) \(airTime)") {
            return exact
        }
        return JSONDecoding.tmdbDateOnly.date(from: airDate)
    }

    private static func formatter(for timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }
}
