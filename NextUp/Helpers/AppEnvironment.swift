import Foundation
import NextUpKit

/// Constructs the app's single shared `APIClient`/`TMDBService` pair, keeping the
/// TMDB secret out of `NextUpKit` (the secret lives only in the app target's
/// gitignored `Secrets.swift`).
enum AppEnvironment {
    static let apiClient = APIClient(bearerToken: Secrets.tmdbAPIReadAccessToken)
    static let tmdbService = TMDBService(apiClient: apiClient)
    /// Resolves each show's broadcast slot from TVmaze, which is what turns TMDB's
    /// date-only air dates into real local times.
    static let airScheduleService = AirScheduleService(apiClient: apiClient)

    /// Shared so Home's silent launch-time sync and Settings' connect/Sync Now
    /// button see the same connection state.
    @MainActor static let googleTokenManager = GoogleTokenManager()
    @MainActor static let googleDriveSyncService = GoogleDriveSyncService(tokenManager: googleTokenManager)
}
