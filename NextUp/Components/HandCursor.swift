import SwiftUI

extension View {
    /// The pointing-hand cursor while the pointer is over this view.
    ///
    /// Plain `.pointerStyle(.link)` works in the window's content, but the toolbar
    /// hosts its buttons in AppKit's own views, which reset the cursor to the arrow and
    /// ignore SwiftUI's pointer style. Setting the cursor on every pointer movement
    /// keeps the hand there anyway.
    func handCursor() -> some View {
        modifier(HandCursorModifier())
    }
}

private struct HandCursorModifier: ViewModifier {
    @State private var isInside = false

    func body(content: Content) -> some View {
        content
            .pointerStyle(.link)
            .onContinuousHover { phase in
                switch phase {
                case .active:
                    if !isInside {
                        isInside = true
                        HandCursorTracker.entered()
                    }
                    // Every movement, so an AppKit reset (toolbar) can't win.
                    NSCursor.pointingHand.set()
                case .ended:
                    leave()
                }
            }
            // A view can vanish under the pointer, like the sheet's ✕ when it closes
            // the sheet, without ever reporting that the pointer left.
            .onDisappear(perform: leave)
    }

    private func leave() {
        guard isInside else { return }
        isInside = false
        HandCursorTracker.left()
    }
}

/// How many hand-cursor views the pointer is over right now.
///
/// Moving straight from one to another reports "entered B" and "left A" in either
/// order. Each view resetting to the arrow on leaving meant that when "left A" came
/// second, it replaced B's hand with the arrow. Counting means the arrow only comes
/// back once the pointer is over none of them.
@MainActor
private enum HandCursorTracker {
    private static var count = 0

    static func entered() { count += 1 }

    static func left() {
        count = max(count - 1, 0)
        if count == 0 { NSCursor.arrow.set() }
    }
}
