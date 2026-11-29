import Foundation

/// TMDB serves images from a fixed CDN host; endpoints only return the path suffix.
public enum TMDBImage {
    private static let baseURL = "https://image.tmdb.org/t/p/"

    public enum PosterSize: String {
        /// Small enough to embed directly in the widget snapshot payload.
        case thumb = "w185"
        case medium = "w342"
        case large = "w500"
    }

    public enum StillSize: String {
        case medium = "w300"
        /// Wide enough for the episode sheet's hero at 2x.
        case large = "w780"
    }

    public enum BackdropSize: String {
        case large = "w1280"
    }

    public enum ProfileSize: String {
        case medium = "w185"
    }

    public static func posterURL(path: String?, size: PosterSize = .large) -> URL? {
        url(forPath: path, size: size.rawValue)
    }

    public static func stillURL(path: String?, size: StillSize = .medium) -> URL? {
        url(forPath: path, size: size.rawValue)
    }

    public static func backdropURL(path: String?, size: BackdropSize = .large) -> URL? {
        url(forPath: path, size: size.rawValue)
    }

    public static func profileURL(path: String?, size: ProfileSize = .medium) -> URL? {
        url(forPath: path, size: size.rawValue)
    }

    private static func url(forPath path: String?, size: String) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        return URL(string: baseURL + size + path)
    }
}
