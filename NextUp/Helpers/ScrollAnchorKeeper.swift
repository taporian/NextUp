import SwiftUI

/// Keeps the lazy list's visible rows in place while the window is resized.
///
/// A `LazyVStack` only estimates the height of rows it hasn't built, and a resize makes
/// it re-estimate everything above the visible area, so the content you were looking at
/// jumped by hundreds of points. SwiftUI's own `scrollPosition` tracking made it worse
/// here: it fought the `ScrollViewProxy` scrolls the list uses for "Today" and the
/// launch anchor. So the anchor is kept by hand:
///
/// - each built row reports where it sits in the scroll view, and is dropped when the
///   list stops showing it;
/// - after the user scrolls (or the app scrolls on its own, for "Today"), the first row
///   starting inside the view, its distance from the top edge, and its height become
///   the anchor;
/// - on every resize, and when rows change, that row is scrolled back to the same
///   distance.
///
/// The hard part is telling a scroll from a resize: both move the scroll offset, and
/// a resize's jump arrives before the app hears about the resize. Every guess based on
/// the offset (timing windows, comparing sizes) either saved a jumped position or
/// missed a real scroll. So it looks at what the user did instead: an offset change
/// counts as scrolling only right after a scroll-wheel or trackpad event, or a mouse
/// drag that isn't resizing the window (dragging the scroll bar). A resize produces
/// neither.
///
/// Not observable on purpose: rows report on every scroll, and that must not re-render.
@MainActor
final class ScrollAnchorKeeper {
    private var rowFrames: [String: CGRect] = [:]
    /// The row's height is kept with it: by the time a resize is handled, the jump may
    /// already have scrolled the row away, and its frame with it.
    private var anchor: (id: String, offset: CGFloat, height: CGFloat)?
    private var viewportHeight: CGFloat = 0
    /// When the user last did something that scrolls.
    private var lastUserScroll = Date.distantPast
    private var eventMonitor: Any?

    /// How long after a scroll event the offset changes it causes keep arriving,
    /// momentum included between events.
    private static let userScrollWindow: TimeInterval = 0.4

    init() {
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .leftMouseDragged]) { [weak self] event in
            // A drag that resizes the window is not a scroll.
            let isResizeDrag = event.type == .leftMouseDragged && event.window?.inLiveResize == true
            if !isResizeDrag {
                MainActor.assumeIsolated { self?.lastUserScroll = Date() }
            }
            return event
        }
    }

    func record(row id: String, frame: CGRect) { rowFrames[id] = frame }

    /// A row the lazy list stops showing keeps whatever frame it last reported, which
    /// can still claim to be on screen. Left in, it was taken as the top row and every
    /// resize scrolled back to it.
    func forget(row id: String) { rowFrames[id] = nil }

    func recordViewport(height: CGFloat) { viewportHeight = height }

    /// The scroll offset changed. Taken as the new anchor only if the user is scrolling.
    func scrolled() {
        guard Date().timeIntervalSince(lastUserScroll) < Self.userScrollWindow else { return }
        capture()
    }

    /// Takes the anchor from where the rows are now: after a user scroll, or after one
    /// of the app's own scrolls has landed. Rows report their frames in the same pass,
    /// so it reads them once that pass is done.
    func capture() {
        DispatchQueue.main.async { [self] in
            if let top = topRow() { anchor = top }
        }
    }

    /// Puts the anchored row back where it was.
    func restore(using proxy: ScrollViewProxy) {
        guard let anchor, viewportHeight > anchor.height else { return }
        // `scrollTo` aligns the same unit point of the row and of the viewport, so the
        // point that leaves the row `offset` below the top edge is offset / (view − row).
        let unit = anchor.offset / (viewportHeight - anchor.height)
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            proxy.scrollTo(anchor.id, anchor: UnitPoint(x: 0, y: unit))
        }
    }

    private func topRow() -> (id: String, offset: CGFloat, height: CGFloat)? {
        rowFrames
            .filter { $0.value.minY >= 0 && $0.value.minY < viewportHeight }
            .min { $0.value.minY < $1.value.minY }
            .map { ($0.key, $0.value.minY, $0.value.height) }
    }
}
