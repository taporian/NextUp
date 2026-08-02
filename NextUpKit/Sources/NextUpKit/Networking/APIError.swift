public enum APIError: Error, Sendable {
    case invalidResponse
    case server(statusCode: Int)
    case decoding(String)
    case transport(String)
}
