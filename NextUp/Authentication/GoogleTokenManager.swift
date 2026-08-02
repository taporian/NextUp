import Foundation

/// The Keychain-persisted blob: access token, refresh token, and access-token expiry.
struct GoogleTokens: Codable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
}

/// Owns the Google OAuth tokens for Drive sync. `validAccessToken()` is the only
/// entry point callers need — it transparently refreshes an expired access token
/// using the stored refresh token.
@MainActor
final class GoogleTokenManager {
    private let oauthManager: GoogleOAuthManager
    private var tokens: GoogleTokens?

    init(oauthManager: GoogleOAuthManager = GoogleOAuthManager()) {
        self.oauthManager = oauthManager
        self.tokens = KeychainManager.load(GoogleTokens.self)
    }

    var isConnected: Bool { tokens != nil }

    func connect() async throws {
        let tokens = try await oauthManager.signIn()
        self.tokens = tokens
        KeychainManager.save(tokens)
    }

    func disconnect() {
        tokens = nil
        KeychainManager.clear()
    }

    /// Returns a not-yet-expired access token, refreshing first if needed.
    /// A minute of slack avoids racing against the token expiring mid-request.
    func validAccessToken() async throws -> String {
        guard let tokens else { throw TokenError.notConnected }

        if tokens.expiresAt.timeIntervalSinceNow > 60 {
            return tokens.accessToken
        }

        let refreshed = try await oauthManager.refresh(using: tokens.refreshToken)
        self.tokens = refreshed
        KeychainManager.save(refreshed)
        return refreshed.accessToken
    }

    enum TokenError: Error {
        case notConnected
    }
}
