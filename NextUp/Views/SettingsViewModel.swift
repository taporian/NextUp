import Foundation
import SwiftData
import NextUpKit

@Observable
@MainActor
final class SettingsViewModel {
    var folderId: String {
        didSet { GoogleDriveSyncService.folderId = folderId.isEmpty ? nil : folderId }
    }
    private(set) var isConnected: Bool
    private(set) var isBusy = false
    private(set) var lastSyncedAt: Date?
    var lastSyncSummary: String?
    var errorMessage: String?

    private let tokenManager: GoogleTokenManager
    private let syncService: GoogleDriveSyncService
    private let importService = ShowlyImportService()

    init(tokenManager: GoogleTokenManager, syncService: GoogleDriveSyncService) {
        self.tokenManager = tokenManager
        self.syncService = syncService
        self.folderId = GoogleDriveSyncService.folderId ?? ""
        self.isConnected = tokenManager.isConnected
        self.lastSyncedAt = GoogleDriveSyncService.lastSyncedAt
    }

    func connect() async {
        isBusy = true
        defer { isBusy = false }
        do {
            try await tokenManager.connect()
            isConnected = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func disconnect() {
        tokenManager.disconnect()
        isConnected = false
    }

    @discardableResult
    func syncNow(into context: ModelContext) async -> Bool {
        isBusy = true
        defer { isBusy = false }
        do {
            let result = try await syncService.sync(into: context)
            lastSyncedAt = GoogleDriveSyncService.lastSyncedAt
            lastSyncSummary = result.didImportNewFile
                ? Self.summary(added: result.addedShowCount, removed: result.removedShowCount)
                : "Already up to date."
            return result.addedShowCount > 0 || result.removedShowCount > 0
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func importFile(from url: URL, into context: ModelContext) -> Bool {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
        do {
            let result = try importService.importShows(from: url, into: context)
            lastSyncSummary = Self.summary(added: result.added, removed: result.removed)
            return result.didChange
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private static func summary(added: Int, removed: Int) -> String {
        if added > 0 && removed > 0 {
            return "Added \(added), removed \(removed)."
        } else if removed > 0 {
            return "Removed \(removed) show\(removed == 1 ? "" : "s")."
        } else {
            return "Added \(added) show\(added == 1 ? "" : "s")."
        }
    }
}
