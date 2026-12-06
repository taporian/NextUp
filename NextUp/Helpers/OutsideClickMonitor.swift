import AppKit

/// Closes the episode sheet when the window behind it is clicked.
///
/// A macOS sheet is window-modal: clicks on its parent window are refused with a
/// beep, and there's no SwiftUI option to dismiss on an outside click. This watches
/// the app's own mouse-downs while the sheet is open. A click in a window that has a
/// sheet attached (the main window, toolbar included) closes the sheet. The click is
/// swallowed, so it never also opens whatever was under the pointer. Clicks inside the
/// sheet, and in other apps, are untouched.
@MainActor
final class OutsideClickMonitor {
    private var monitor: Any?

    func start(onOutsideClick: @escaping @MainActor () -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            guard let window = event.window, window.attachedSheet != nil else { return event }
            MainActor.assumeIsolated { onOutsideClick() }
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
