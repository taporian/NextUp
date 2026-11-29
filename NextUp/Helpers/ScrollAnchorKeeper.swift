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
/// - when a scroll finishes (the user's, or one of the app's own), the first row
///   starting inside the view, and its distance from the top edge, become the anchor;
/// - on every resize, that row is scrolled back to the same distance.
///
/// The anchor is taken only when a scroll *finishes*, never from offset changes: a
/// resize moves the offset too, before the app hears about the resize, and reading
/// the anchor then saved the already-jumped spot.
///
/// Not observable on purpose: rows report on every scroll, and that must not re-render.
@MainActor
final class ScrollAnchorKeeper {
    private var rowFrames: [String: CGRect] = [:]
    /// The row's height is kept with it: by the time a resize is handled, the jump may
    /// already have scrolled the row away, and its frame with it.
    private var anchor: (id: String, offset: CGFloat, height: CGFloat)?
    private var viewportHeight: CGFloat = 0
    /// The list keeps correcting its estimates for a few passes after a resize or a
    /// restore. Those offset changes look like scrolling, so for a moment after one,
    /// only an explicit capture (`force`) may move the anchor.
    private var settlingUntil = Date.distantPast

    func record(row id: String, frame: CGRect) { rowFrames[id] = frame }

    /// A row the lazy list stops showing keeps whatever frame it last reported, which
    /// can still claim to be on screen. Left in, it was taken as the top row and every
    /// resize scrolled back to it.
    func forget(row id: String) { rowFrames[id] = nil }

    func recordViewport(height: CGFloat) { viewportHeight = height }

    /// Takes the anchor from where the rows are now. Call it when a scroll has
    /// finished. Rows report their frames in the same pass, so it reads them once
    /// that pass is done.
    func capture(force: Bool = false) {
        guard force || Date() >= settlingUntil else { return }
        DispatchQueue.main.async { [self] in
            if let top = topRow() { anchor = top }
        }
    }

    /// Puts the anchored row back where it was.
    func restore(using proxy: ScrollViewProxy) {
        settlingUntil = Date().addingTimeInterval(0.5)
        guard let anchor, viewportHeight > anchor.height else { return }
        let rowHeight = anchor.height
        // `scrollTo` aligns the same unit point of the row and of the viewport, so the
        // point that leaves the row `offset` below the top edge is offset / (view − row).
        let unit = anchor.offset / (viewportHeight - rowHeight)
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            proxy.scrollTo(anchor.id, anchor: UnitPoint(x: 0, y: unit))
        }
    }

    func reset() {
        rowFrames = [:]
        anchor = nil
    }

    private func topRow() -> (id: String, offset: CGFloat, height: CGFloat)? {
        rowFrames
            .filter { $0.value.minY >= 0 && $0.value.minY < viewportHeight }
            .min { $0.value.minY < $1.value.minY }
            .map { ($0.key, $0.value.minY, $0.value.height) }
    }
}
