import SwiftUI
import SwiftData
import NextUpKit

@main
struct NextUpApp: App {
    /// Handles the quit request from ⌘Tab-Q and the Dock, which skips the menu.
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        EpisodeDetailPrefetcher.configureImageCache()
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
        }
        .modelContainer(for: TrackedShow.self)
        // The window can't be made smaller than HomeView's minimum frame, where the
        // list and the episode sheet still fit.
        .windowResizability(.contentMinSize)
        .commands {
            // ⌘Q closes an open sheet first; see `QuitCoordinator`.
            CommandGroup(replacing: .appTermination) {
                Button("Quit NextUp") { QuitCoordinator.quit() }
                    .keyboardShortcut("q")
            }
        }
    }
}
