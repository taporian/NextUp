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

    /// A show as TVmaze knows it: its own id (needed for any per-episode lookup) and its
    /// regular broadcast slot, when it has one.
    public struct ShowMatch: Sendable, Equatable {
        public let tvmazeId: Int
        public let schedule: AirSchedule?

        public init(tvmazeId: Int, schedule: AirSchedule?) {
            self.tvmazeId = tvmazeId
            self.schedule = schedule
        }
    }

    /// One episode's own broadcast time. A show's regular slot is only its *usual* time:
    /// specials, double bills and schedule moves air at other times, so the episode's
    /// own time wins whenever TVmaze has it.
    public struct EpisodeAirTime: Sendable, Equatable {
        public let airDate: String     // "2026-11-21", the network's local day
        public let time: String        // "18:25", in the show's timezone

        public init(airDate: String, time: String) {
            self.airDate = airDate
            self.time = time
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
        try await lookUpShow(tvdbId: tvdbId)?.schedule
    }

    /// Matches a show by TVDB id. `nil` only when TVmaze doesn't know the show at all; a
    /// known show without a real broadcast time comes back with a `nil` schedule.
    public func lookUpShow(tvdbId: Int) async throws -> ShowMatch? {
        var components = URLComponents(url: baseURL.appendingPathComponent("lookup/shows"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "thetvdb", value: String(tvdbId))]

        // TVmaze answers this endpoint with a 301 to the canonical show URL; URLSession
        // follows redirects on its own, so this lands on the show payload.
        guard let data = try await fetch(components.url!),
              let show = try? JSONDecoder().decode(TVMazeShow.self, from: data) else { return nil }
        return ShowMatch(tvmazeId: show.id, schedule: show.airSchedule)
    }

    /// The broadcast times of the episodes either side of now — the only two any screen
    /// shows. One request per show. Episodes without a real time are left out.
    public func episodeAirTimes(tvmazeId: Int) async throws -> [EpisodeAirTime] {
        var components = URLComponents(url: baseURL.appendingPathComponent("shows/\(tvmazeId)"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "embed[]", value: "previousepisode"),
            URLQueryItem(name: "embed[]", value: "nextepisode")
        ]

        guard let data = try await fetch(components.url!) else { return [] }
        let show = try JSONDecoder().decode(TVMazeShow.self, from: data)
        let embedded = [show.embedded?.previousepisode, show.embedded?.nextepisode].compactMap { $0 }
        return embedded.compactMap { episode in
            guard let airDate = episode.airdate, !airDate.isEmpty,
                  let time = episode.airtime, !time.isEmpty else { return nil }
            return EpisodeAirTime(airDate: airDate, time: time)
        }
    }

    /// `nil` for a 404 (show unknown); throws for any other failure, so callers can tell
    /// "TVmaze has nothing" apart from "TVmaze couldn't be reached".
    private func fetch(_ url: URL) async throws -> Data? {
        let (data, response) = try await session.data(from: url)
        guard let httpResponse = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard httpResponse.statusCode != 404 else { return nil }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw APIError.server(statusCode: httpResponse.statusCode)
        }
        return data
    }

    private struct TVMazeShow: Decodable {
        let id: Int
        let schedule: Schedule?
        let network: Channel?
        let webChannel: Channel?
        let embedded: Embedded?

        enum CodingKeys: String, CodingKey {
            case id, schedule, network, webChannel
            case embedded = "_embedded"
        }

        var airSchedule: AirSchedule? {
            guard let time = schedule?.time, !time.isEmpty,
                  let timeZone = network?.country?.timezone ?? webChannel?.country?.timezone else { return nil }
            return AirSchedule(time: time, timeZoneIdentifier: timeZone)
        }

        struct Embedded: Decodable {
            let previousepisode: TVMazeEpisode?
            let nextepisode: TVMazeEpisode?
        }

        struct TVMazeEpisode: Decodable {
            let airdate: String?
            let airtime: String?
        }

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
