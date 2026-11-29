import AppKit
import Carbon.HIToolbox

/// Quits NextUp even while a sheet is open.
///
/// AppKit refuses to quit while a window has a sheet attached, so with an episode open
/// every way of quitting did nothing: ⌘Q, Q in the ⌘Tab switcher, the Dock's Quit. The
/// views are asked to close their sheets through SwiftUI first. Closing them from the
/// AppKit side doesn't stick, because SwiftUI's state still says "presented" and the
/// quit is refused again. Then the app quits once the sheets are gone.
@MainActor
enum QuitCoordinator {
    static func quit() {
        NotificationCenter.default.post(name: .nextUpWillQuit, object: nil)
        Task { @MainActor in
            for _ in 0..<20 where NSApp.windows.contains(where: { $0.attachedSheet != nil }) {
                try? await Task.sleep(for: .milliseconds(50))
            }
            NSApp.terminate(nil)
        }
    }
}

extension Notification.Name {
    /// Posted just before NextUp quits, so open sheets can close first.
    static let nextUpWillQuit = Notification.Name("NextUpWillQuit")
}

/// Routes the system's "quit" request through `QuitCoordinator`.
///
/// ⌘Q goes through the app's menu, which `NextUpApp` replaces. Q in the ⌘Tab switcher,
/// the Dock's Quit and AppleScript send a quit Apple event instead, which AppKit handles
/// on its own and refused with a sheet open ("User canceled").
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Installed after launch so it replaces AppKit's own handler.
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleQuit(_:withReply:)),
            forEventClass: AEEventClass(kCoreEventClass),
            andEventID: AEEventID(kAEQuitApplication)
        )
    }

    @objc private func handleQuit(_ event: NSAppleEventDescriptor, withReply reply: NSAppleEventDescriptor) {
        MainActor.assumeIsolated { QuitCoordinator.quit() }
    }
}
