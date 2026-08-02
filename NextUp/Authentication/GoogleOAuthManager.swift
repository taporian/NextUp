import Foundation
import AuthenticationServices
import CryptoKit
import AppKit

/// Drives Google's OAuth Authorization Code + PKCE flow for an "iOS"-type OAuth
/// client (no client secret) via the system browser. Mirrors the pattern originally
/// designed for Trakt sign-in in this project, just pointed at Google's endpoints.
@MainActor
final class GoogleOAuthManager: NSObject {
    enum OAuthError: Error {
        case missingCode
        case tokenExchangeFailed
        case missingRefreshToken
    }

    private struct TokenResponse: Decodable {
        let accessToken: String
        let refreshToken: String?
        let expiresIn: Int

        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case refreshToken = "refresh_token"
            case expiresIn = "expires_in"
        }
    }

    private let clientId: String
    private let redirectURI: String
    /// Retained for the duration of the flow — `ASWebAuthenticationSession` does not
    /// keep itself alive.
    private var activeSession: ASWebAuthenticationSession?

    override init() {
        clientId = Secrets.googleOAuthClientId
        redirectURI = "\(Self.reversedClientIdScheme(for: Secrets.googleOAuthClientId)):/oauth2redirect"
        super.init()
    }

    /// Presents the consent sheet and exchanges the resulting code for tokens.
    func signIn() async throws -> GoogleTokens {
        let verifier = Self.makeCodeVerifier()
        let challenge = Self.codeChallenge(for: verifier)

        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientId),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "https://www.googleapis.com/auth/drive"),
            // Forces a refresh token on every connect, not just the first-ever grant.
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]

        let callbackURL = try await authenticate(url: components.url!)
        guard let code = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "code" })?.value else {
            throw OAuthError.missingCode
        }

        return try await exchangeCode(code, verifier: verifier)
    }

    /// Exchanges a stored refresh token for a fresh access token.
    func refresh(using refreshToken: String) async throws -> GoogleTokens {
        let decoded: TokenResponse = try await requestToken(body: [
            "client_id": clientId,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token"
        ])
        // Google does not always return a new refresh token on refresh; keep the old one.
        return GoogleTokens(
            accessToken: decoded.accessToken,
            refreshToken: decoded.refreshToken ?? refreshToken,
            expiresAt: Date().addingTimeInterval(TimeInterval(decoded.expiresIn))
        )
    }

    private func authenticate(url: URL) async throws -> URL {
        let scheme = URLComponents(string: redirectURI)?.scheme
        return try await withCheckedThrowingContinuation { continuation in
            // The callback arrives on an XPC queue owned by SafariLaunchAgent, never
            // the main queue. `@Sendable` keeps this closure nonisolated — without it
            // the enclosing `@MainActor` (plus the target's MainActor-by-default
            // isolation) makes the runtime assert it's on the main queue and trap.
            let handler: @Sendable (URL?, Error?) -> Void = { callbackURL, error in
                if let callbackURL {
                    continuation.resume(returning: callbackURL)
                } else {
                    continuation.resume(throwing: error ?? OAuthError.missingCode)
                }
            }
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme, completionHandler: handler)
            session.presentationContextProvider = self
            // Reuses the user's existing signed-in Google session in the shared browser
            // rather than forcing a fresh, cookie-less sign-in every time.
            session.prefersEphemeralWebBrowserSession = false
            activeSession = session
            session.start()
        }
    }

    private func exchangeCode(_ code: String, verifier: String) async throws -> GoogleTokens {
        let decoded: TokenResponse = try await requestToken(body: [
            "client_id": clientId,
            "code": code,
            "code_verifier": verifier,
            "grant_type": "authorization_code",
            "redirect_uri": redirectURI
        ])
        guard let refreshToken = decoded.refreshToken else { throw OAuthError.missingRefreshToken }
        return GoogleTokens(
            accessToken: decoded.accessToken,
            refreshToken: refreshToken,
            expiresAt: Date().addingTimeInterval(TimeInterval(decoded.expiresIn))
        )
    }

    private func requestToken(body: [String: String]) async throws -> TokenResponse {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.formEncode(body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode) else {
            throw OAuthError.tokenExchangeFailed
        }
        return try JSONDecoder().decode(TokenResponse.self, from: data)
    }

    private static func makeCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64URLEncodedString()
    }

    private static func codeChallenge(for verifier: String) -> String {
        let hashed = SHA256.hash(data: Data(verifier.utf8))
        return Data(hashed).base64URLEncodedString()
    }

    /// Google issues client IDs like `123-abc.apps.googleusercontent.com`; the
    /// custom URL scheme it expects back is that same ID reversed.
    private static func reversedClientIdScheme(for clientId: String) -> String {
        let prefix = clientId.replacingOccurrences(of: ".apps.googleusercontent.com", with: "")
        return "com.googleusercontent.apps.\(prefix)"
    }

    private static func formEncode(_ items: [String: String]) -> Data {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        return items.map { key, value in
            "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value)"
        }.joined(separator: "&").data(using: .utf8)!
    }
}

extension GoogleOAuthManager: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        NSApplication.shared.windows.first { $0.isKeyWindow } ?? NSApplication.shared.windows.first ?? NSWindow()
    }
}

private extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
