import Foundation
import SwiftData
import NextUpKit

/// Orchestrates a Drive sync: find the newest `showly_export*` file in the
/// configured folder, import it if it's new, then trash anything beyond the newest
/// 5 (never a permanent delete — recoverable from Drive's Trash for 30 days).
@MainActor
final class GoogleDriveSyncService {
    enum SyncError: Error, LocalizedError {
        case notConnected
        case noFolderConfigured
        case noExportFilesFound

        var errorDescription: String? {
            switch self {
            case .notConnected: "Connect your Google account first."
            case .noFolderConfigured: "Enter a Drive folder ID first."
            case .noExportFilesFound: "No showly_export files found in that folder."
            }
        }
    }

    struct SyncResult {
        let addedShowCount: Int
        let removedShowCount: Int
        let trashedFileCount: Int
        let didImportNewFile: Bool
    }

    private let tokenManager: GoogleTokenManager
    private let driveService: GoogleDriveService
    private let importService = ShowlyImportService()

    private static let folderIdKey = "googleDriveFolderId"
    private static let lastSyncedFileIdKey = "googleDriveLastSyncedFileId"
    private static let lastSyncedAtKey = "googleDriveLastSyncedAt"
    /// Extras beyond this many newest exports get trashed on each sync.
    private static let keepCount = 5
    /// How long the automatic launch sync waits between runs. The phone uploads a
    /// fresh export weekly, so checking daily is already far more often than the
    /// data can actually change.
    private static let autoSyncInterval: TimeInterval = 24 * 60 * 60

    init(tokenManager: GoogleTokenManager, driveService: GoogleDriveService = GoogleDriveService()) {
        self.tokenManager = tokenManager
        self.driveService = driveService
    }

    static var folderId: String? {
        get { UserDefaults.standard.string(forKey: folderIdKey) }
        set { UserDefaults.standard.set(newValue, forKey: folderIdKey) }
    }

    static var lastSyncedAt: Date? {
        UserDefaults.standard.object(forKey: lastSyncedAtKey) as? Date
    }

    /// The automatic launch-time sync, throttled to once a day. Returns `nil` when a
    /// sync isn't due yet.
    ///
    /// Only ever used on launch — an explicit "Sync Now" (or the toolbar refresh)
    /// calls `sync` directly, so a deliberate tap always syncs. Note the throttle
    /// keys off `lastSyncedAt`, which is only stamped on success, so a failed sync
    /// retries on the next launch rather than sitting out a full day.
    @discardableResult
    func syncIfDue(into context: ModelContext) async throws -> SyncResult? {
        if let lastSyncedAt = Self.lastSyncedAt, Date().timeIntervalSince(lastSyncedAt) < Self.autoSyncInterval {
            return nil
        }
        return try await sync(into: context)
    }

    @discardableResult
    func sync(into context: ModelContext) async throws -> SyncResult {
        guard tokenManager.isConnected else { throw SyncError.notConnected }
        guard let folderId = Self.folderId, !folderId.isEmpty else { throw SyncError.noFolderConfigured }

        let accessToken = try await tokenManager.validAccessToken()
        let files = try await driveService.listExportFiles(folderId: folderId, accessToken: accessToken)
        guard let newest = files.first else { throw SyncError.noExportFilesFound }

        var addedCount = 0
        var removedCount = 0
        var didImportNewFile = false
        let lastSyncedFileId = UserDefaults.standard.string(forKey: Self.lastSyncedFileIdKey)

        if newest.id != lastSyncedFileId {
            let data = try await driveService.downloadFile(id: newest.id, accessToken: accessToken)
            let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
            try data.write(to: tempURL)
            defer { try? FileManager.default.removeItem(at: tempURL) }

            let result = try importService.importShows(from: tempURL, into: context)
            addedCount = result.added
            removedCount = result.removed
            didImportNewFile = true
            UserDefaults.standard.set(newest.id, forKey: Self.lastSyncedFileIdKey)
        }

        var trashedCount = 0
        for stale in files.dropFirst(Self.keepCount) {
            try? await driveService.trashFile(id: stale.id, accessToken: accessToken)
            trashedCount += 1
        }

        UserDefaults.standard.set(Date(), forKey: Self.lastSyncedAtKey)

        return SyncResult(addedShowCount: addedCount, removedShowCount: removedCount, trashedFileCount: trashedCount, didImportNewFile: didImportNewFile)
    }
}
