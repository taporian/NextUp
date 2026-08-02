import Foundation

/// Minimal Drive v3 REST client covering exactly the three calls Drive sync needs:
/// list, download, trash. Kept separate from `APIClient` since Drive's auth token is
/// short-lived/refreshed OAuth (not a static bearer secret), its base URL differs,
/// and a file download returns raw bytes rather than JSON.
public struct GoogleDriveService: Sendable {
    private let baseURL: URL
    private let session: URLSession

    public init(baseURL: URL = URL(string: "https://www.googleapis.com/drive/v3")!, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    /// Files whose name contains "showly_export" in the given folder, newest first.
    /// The name filter is deliberate: it keeps an unrelated file dropped in the same
    /// folder from ever being picked as "newest" or swept up by pruning.
    public func listExportFiles(folderId: String, accessToken: String) async throws -> [DriveFile] {
        var components = URLComponents(url: baseURL.appendingPathComponent("files"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "q", value: "'\(folderId)' in parents and name contains 'showly_export' and trashed = false"),
            URLQueryItem(name: "orderBy", value: "createdTime desc"),
            URLQueryItem(name: "fields", value: "files(id,name,createdTime)")
        ]

        let (data, response) = try await send(url: components.url!, method: "GET", accessToken: accessToken)
        try Self.checkStatus(response)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(ListFilesResponse.self, from: data).files
    }

    public func downloadFile(id: String, accessToken: String) async throws -> Data {
        let url = baseURL.appendingPathComponent("files/\(id)").appending(queryItems: [URLQueryItem(name: "alt", value: "media")])
        let (data, response) = try await send(url: url, method: "GET", accessToken: accessToken)
        try Self.checkStatus(response)
        return data
    }

    /// Moves a file to Drive's Trash. Never a permanent delete — recoverable for 30
    /// days if pruning ever picks the wrong file.
    public func trashFile(id: String, accessToken: String) async throws {
        let url = baseURL.appendingPathComponent("files/\(id)")
        let body = try JSONEncoder().encode(["trashed": true])
        let (_, response) = try await send(url: url, method: "PATCH", accessToken: accessToken, body: body)
        try Self.checkStatus(response)
    }

    private func send(url: URL, method: String, accessToken: String, body: Data? = nil) async throws -> (Data, URLResponse) {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return try await session.data(for: request)
    }

    private static func checkStatus(_ response: URLResponse) throws {
        guard let httpResponse = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw APIError.server(statusCode: httpResponse.statusCode)
        }
    }

    private struct ListFilesResponse: Decodable {
        let files: [DriveFile]
    }
}
