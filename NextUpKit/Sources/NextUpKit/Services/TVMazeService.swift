import Foundation

/// Fetches the one thing TMDB does not expose: what time of day a show airs, and in
/// which timezone.
///
/// TVmaze is free and needs no API key. Shows are matched by TVDB id rather than by
/// name — a name search matched the wrong "One Piece" during testing, and a silently
/// wrong match would put episodes on the wrong day.
public struct TVMazeService: Sendable {
    /// A show's broadcast slot. Only produced when TVmaze knows a real time.
    public struct AirSchedule: Sendable, Equatable {
        public let time: String        // "21:00", in `timeZoneIdentifier`
        public let timeZoneIdentifier: String

        public init(time: String, timeZoneIdentifier: String) {
            self.time = time
            self.timeZoneIdentifier = timeZoneIdentifier
        }
    }

    private let baseURL: URL
    private let session: URLSession

    public init(baseURL: URL = URL(string: "https://api.tvmaze.com")!, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    /// Returns `nil` when the show is unknown to TVmaze, or when TVmaze has no real air
    /// time for it. Streaming shows commonly fall in the latter case: TVmaze stores a
    /// placeholder rather than a broadcast slot, so there is nothing trustworthy to use.
    public func airSchedule(tvdbId: Int) async throws -> AirSchedule? {
        var components = URLComponents(url: baseURL.appendingPathComponent("lookup/shows"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "thetvdb", value: String(tvdbId))]

        // TVmaze answers this endpoint with a 301 to the canonical show URL; URLSession
        // follows redirects on its own, so this lands on the show payload.
        let (data, response) = try await session.data(from: components.url!)
        guard let httpResponse = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard httpResponse.statusCode != 404 else { return nil }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw APIError.server(statusCode: httpResponse.statusCode)
        }

        guard let show = try? JSONDecoder().decode(TVMazeShow.self, from: data) else { return nil }
        guard let time = show.schedule?.time, !time.isEmpty else { return nil }
        guard let timeZone = show.network?.country?.timezone ?? show.webChannel?.country?.timezone else { return nil }

        return AirSchedule(time: time, timeZoneIdentifier: timeZone)
    }

    private struct TVMazeShow: Decodable {
        let schedule: Schedule?
        let network: Channel?
        let webChannel: Channel?

        struct Schedule: Decodable {
            let time: String?
        }

        struct Channel: Decodable {
            let country: Country?

            struct Country: Decodable {
                let timezone: String?
            }
        }
    }
}
