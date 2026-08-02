import Foundation

public enum JSONDecoding {
    /// TMDB responses use snake_case keys; date-only fields (`air_date`) are parsed
    /// separately since TMDB never includes a time component, only `YYYY-MM-DD`.
    public static let tmdb: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }()

    /// TMDB's `air_date` carries no timezone meaning of its own — it's just a calendar
    /// day. Parsed in the *local* calendar (not UTC) so "Today"/"Tomorrow" grouping
    /// lines up with the user's actual local day boundaries instead of drifting near
    /// midnight depending on which side of UTC they live on.
    public static let tmdbDateOnly: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar.current
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone.current
        return formatter
    }()
}
