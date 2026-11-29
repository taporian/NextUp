// Accessibility helpers shared by the end-to-end checks.

import AppKit
import ApplicationServices


func attr<T>(_ element: AXUIElement, _ name: String) -> T? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
    return value as? T
}

func children(_ element: AXUIElement) -> [AXUIElement] { attr(element, kAXChildrenAttribute) ?? [] }

func frame(_ element: AXUIElement) -> CGRect? {
    guard let posValue: AXValue = attr(element, kAXPositionAttribute),
          let sizeValue: AXValue = attr(element, kAXSizeAttribute) else { return nil }
    var point = CGPoint.zero, size = CGSize.zero
    AXValueGetValue(posValue, .cgPoint, &point)
    AXValueGetValue(sizeValue, .cgSize, &size)
    return CGRect(origin: point, size: size)
}

func text(_ element: AXUIElement) -> String {
    [kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute]
        .compactMap { attr(element, $0) as String? }
        .first { !$0.isEmpty } ?? ""
}

func findAll(_ root: AXUIElement, depth: Int = 0, where match: (AXUIElement) -> Bool) -> [AXUIElement] {
    guard depth < 40 else { return [] }
    var found: [AXUIElement] = []
    if match(root) { found.append(root) }
    for child in children(root) { found += findAll(child, depth: depth + 1, where: match) }
    return found
}

func byIdentifier(_ root: AXUIElement, _ id: String) -> [AXUIElement] {
    findAll(root) { (attr($0, kAXIdentifierAttribute) as String?) == id }
}

func role(_ element: AXUIElement) -> String { attr(element, kAXRoleAttribute) ?? "" }

func press(_ element: AXUIElement) -> Bool { AXUIElementPerformAction(element, kAXPressAction as CFString) == .success }

func setSize(_ window: AXUIElement, _ size: CGSize) {
    var size = size
    if let value = AXValueCreate(.cgSize, &size) { AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value) }
}

func setPosition(_ window: AXUIElement, _ point: CGPoint) {
    var point = point
    if let value = AXValueCreate(.cgPoint, &point) { AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value) }
}

func wait(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

/// Polls until `condition` returns a value, or gives up after `timeout`.
func waitFor<T>(_ timeout: Double = 10, _ condition: () -> T?) -> T? {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if let value = condition() { return value }
        wait(0.25)
    }
    return nil
}

func screenshot(_ name: String, pid: pid_t) {
    let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    guard let id = windows.first(where: { ($0[kCGWindowOwnerPID as String] as? pid_t) == pid && ($0[kCGWindowLayer as String] as? Int) == 0 })?[kCGWindowNumber as String] as? Int else { return }
    let path = shotsDir.appendingPathComponent("\(name).png").path
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    process.arguments = ["-x", "-o", "-l", String(id), path]
    try? process.run()
    process.waitUntilExit()
    print("    screenshot: \(path)")
}

func contains(_ outer: CGRect, _ inner: CGRect, tolerance: CGFloat = 1) -> Bool {
    outer.insetBy(dx: -tolerance, dy: -tolerance).contains(inner)
}

/// Moves the real pointer over `element` and reports whether macOS shows the
/// pointing hand there. A posted mouse-moved event, not a bare warp: cursor
/// tracking only reacts to movement events.
func showsPointingHand(over element: AXUIElement) -> Bool {
    guard let rect = frame(element) else { return false }
    let point = CGPoint(x: rect.midX, y: rect.midY)
    // Approach from just outside, so it registers as entering the element even if the
    // pointer was already resting at this spot (e.g. on the same control in a sheet
    // opened under it).
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: rect.minX - 30, y: point.y), mouseButton: .left)?.post(tap: .cghidEventTap)
    wait(0.2)
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
    wait(0.6)
    guard let current = NSCursor.currentSystem?.image.tiffRepresentation else { return false }
    return current == NSCursor.pointingHand.image.tiffRepresentation
}
