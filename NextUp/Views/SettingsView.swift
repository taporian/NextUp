import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import NextUpKit

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel = SettingsViewModel(
        tokenManager: AppEnvironment.googleTokenManager,
        syncService: AppEnvironment.googleDriveSyncService
    )
    @State private var isImporterPresented = false

    /// Lets the caller re-fetch tracked shows, since `@Query` doesn't reflect a
    /// same-transaction SwiftData save synchronously.
    let onShowsChanged: () -> Void

    var body: some View {
        Form {
            Section("Google Drive Sync") {
                if viewModel.isConnected {
                    LabeledContent("Google Account") {
                        Button("Disconnect", role: .destructive) { viewModel.disconnect() }
                    }
                    TextField("Folder ID", text: $viewModel.folderId, prompt: Text("Paste the Drive folder ID"))
                    HStack {
                        Button {
                            Task {
                                if await viewModel.syncNow(into: modelContext) { onShowsChanged() }
                            }
                        } label: {
                            if viewModel.isBusy {
                                ProgressView().controlSize(.small)
                            } else {
                                Text("Sync Now")
                            }
                        }
                        .disabled(viewModel.isBusy || viewModel.folderId.isEmpty)

                        if let lastSyncedAt = viewModel.lastSyncedAt {
                            Text("Last synced \(lastSyncedAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let summary = viewModel.lastSyncSummary {
                        Text(summary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Button {
                        Task { await viewModel.connect() }
                    } label: {
                        if viewModel.isBusy {
                            ProgressView().controlSize(.small)
                        } else {
                            Text("Connect Google Account")
                        }
                    }
                    .disabled(viewModel.isBusy)
                }
            }

            Section("Manual Import") {
                Button("Import Shows…") { isImporterPresented = true }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420, height: 340)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
        .fileImporter(isPresented: $isImporterPresented, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                if viewModel.importFile(from: url, into: modelContext) { onShowsChanged() }
            case .failure(let error):
                viewModel.errorMessage = error.localizedDescription
            }
        }
        .alert("Error", isPresented: Binding(
            get: { viewModel.errorMessage != nil },
            set: { isPresented in if !isPresented { viewModel.errorMessage = nil } }
        ), presenting: viewModel.errorMessage) { _ in
            Button("OK") { viewModel.errorMessage = nil }
        } message: { message in
            Text(message)
        }
    }
}
