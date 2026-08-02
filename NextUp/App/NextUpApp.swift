import SwiftUI
import SwiftData
import NextUpKit

@main
struct NextUpApp: App {
    var body: some Scene {
        WindowGroup {
            HomeView()
        }
        .modelContainer(for: TrackedShow.self)
    }
}
