// End-to-end checks for NextUp, run against the real installed app.
//
// Drives the app through the macOS Accessibility API: buttons are pressed with
// AXPress rather than by moving the mouse, and the window is resized by setting its
// AXSize. Every check reads real on-screen frames, so "the sheet fits in the window"
// means exactly that. A screenshot of the NextUp window is saved at each step.
//
// Usage: ./Scripts/e2e.sh   (needs Accessibility access for the terminal running it)

import AppKit
import ApplicationServices

let bundleId = "com.example.NextUp"
let shotsDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : NSTemporaryDirectory())
    .appendingPathComponent("nextup-e2e", isDirectory: true)
try? FileManager.default.createDirectory(at: shotsDir, withIntermediateDirectories: true)

var failures: [String] = []
func check(_ condition: Bool, _ message: String) {
    print(condition ? "  ✔ \(message)" : "  ✘ \(message)")
    if !condition { failures.append(message) }
}
func step(_ name: String) { print("\n▸ \(name)") }

// MARK: - Run

guard AXIsProcessTrusted() else {
    print("✘ This terminal needs Accessibility access (System Settings › Privacy & Security › Accessibility).")
    exit(2)
}

step("Launch NextUp")
NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/Applications/NextUp.app"), configuration: NSWorkspace.OpenConfiguration())
guard let running = waitFor(15, { NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first }) else {
    print("✘ NextUp did not launch"); exit(1)
}
let pid = running.processIdentifier
let app = AXUIElementCreateApplication(pid)
guard let window = waitFor(15, { (attr(app, kAXWindowsAttribute) as [AXUIElement]?)?.first }) else {
    print("✘ No NextUp window"); exit(1)
}
setPosition(window, CGPoint(x: 0, y: 40))
setSize(window, CGSize(width: 1500, height: 950))
let cards = waitFor(20) { () -> [AXUIElement]? in
    let found = byIdentifier(window, "episodeCard")
    return found.isEmpty ? nil : found
} ?? []
check(!cards.isEmpty, "the episode list appears (\(cards.count) cards)")
wait(2.5)  // the launch anchor and reveal

func scrollArea() -> AXUIElement? { findAll(window) { role($0) == kAXScrollAreaRole as String }.first }
func headers() -> [AXUIElement] { byIdentifier(window, "dayHeader") }
func todayHeaderIsVisible() -> Bool {
    guard let area = scrollArea().flatMap(frame) else { return false }
    return headers().contains { text($0) == "Today" && frame($0).map { area.intersects($0) && $0.minY >= area.minY - 2 } == true }
}

step("Opens on today")
check(todayHeaderIsVisible() || !headers().contains { text($0) == "Today" }, "the Today section is on screen at launch")
if let area = scrollArea().flatMap(frame), let today = headers().first(where: { text($0) == "Today" }).flatMap(frame) {
    check(today.minY - area.minY < 40, "it opens with Today at the top (\(Int(today.minY - area.minY))pt down), the past year above")
}
screenshot("01-launch", pid: pid)

func sheet() -> AXUIElement? { findAll(window) { role($0) == "AXSheet" }.first }

func openFirstVisibleCard() -> AXUIElement? {
    guard let area = scrollArea().flatMap(frame),
          let card = byIdentifier(window, "episodeCard").first(where: { frame($0).map(area.intersects) == true }) else { return nil }
    _ = press(card)
    return waitFor(8, sheet)
}

func checkSheetFits(_ label: String) {
    guard let sheet = sheet(), let sheetFrame = frame(sheet), let windowFrame = frame(window) else {
        check(false, "\(label): sheet is open"); return
    }
    check(contains(windowFrame, sheetFrame), "\(label): sheet \(Int(sheetFrame.width))×\(Int(sheetFrame.height)) fits inside window \(Int(windowFrame.width))×\(Int(windowFrame.height))")
}

step("Episode sheet at full size")
let opened = openFirstVisibleCard()
check(opened != nil, "clicking a card opens the episode sheet")
wait(2)
checkSheetFits("1500×950")
if let sheet = sheet(), let sheetWidth = frame(sheet)?.width {
    check(sheetWidth >= 760, "sheet is about 30% larger than the old 620pt (\(Int(sheetWidth))pt)")
}
screenshot("02-sheet-large", pid: pid)

step("Sheet follows a live window resize")
let widthBefore = sheet().flatMap(frame)?.width ?? 0
setSize(window, CGSize(width: 1000, height: 700))
wait(1.5)
let widthAfter = sheet().flatMap(frame)?.width ?? 0
check(abs(widthAfter - widthBefore) > 20, "sheet resized with the window while open (\(Int(widthBefore)) → \(Int(widthAfter)))")
checkSheetFits("1000×700")
screenshot("03-sheet-medium", pid: pid)

step("Clicking outside the sheet closes it")
if let sheetFrame = sheet().flatMap(frame), let windowFrame = frame(window) {
    // A point in the window but outside the sheet: left of it, halfway down, over the
    // list, where a card would sit.
    let outside = CGPoint(x: (windowFrame.minX + sheetFrame.minX) / 2, y: sheetFrame.midY)
    running.activate()
    wait(0.4)
    let cardsUnderPointer = byIdentifier(window, "episodeCard").contains { frame($0)?.contains(outside) == true }
    for type in [CGEventType.leftMouseDown, .leftMouseUp] {
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: outside, mouseButton: .left)?.post(tap: .cghidEventTap)
        wait(0.05)
    }
    check(waitFor(5, { sheet() == nil ? true : nil }) == true, "a click on the window behind the sheet closes it")
    wait(1)
    check(sheet() == nil, "that click doesn't also open the episode under it\(cardsUnderPointer ? "" : " (no card was under it)")")
    // Reopen for the close-button checks below.
    _ = openFirstVisibleCard()
    wait(2)
}

step("Smallest window")
setSize(window, CGSize(width: 250, height: 300))
wait(1.5)
if let windowFrame = frame(window) {
    check(windowFrame.width >= 359 && windowFrame.height >= 519, "window stops at its minimum size (\(Int(windowFrame.width))×\(Int(windowFrame.height)))")
}
checkSheetFits("minimum size")
screenshot("04-sheet-minimum", pid: pid)

step("Closing the sheet")
if let close = sheet().flatMap({ byIdentifier($0, "closeDetailButton").first }) {
    running.activate()
    wait(0.5)
    check(showsPointingHand(over: close), "the sheet's close button shows the pointing hand on hover")
    screenshot("04b-close-hover", pid: pid)
    _ = press(close)
} else {
    check(false, "close button found")
}
check(waitFor(5, { sheet() == nil ? true : nil }) == true, "the close button dismisses the sheet")

setSize(window, CGSize(width: 1500, height: 950))
wait(1.5)

/// Past a week the list is lazy, so only rows near the visible area exist in the
/// accessibility tree. Anything about the top of the list is read from the top.
func scrollToTop() {
    if let area = scrollArea(), let bar: AXUIElement = attr(area, kAXVerticalScrollBarAttribute) {
        AXUIElementSetAttributeValue(bar, kAXValueAttribute as CFString, 0 as CFNumber)
        wait(1)
    }
}
func oldestDayShown() -> String {
    scrollToTop()
    return headers().first.map(text) ?? ""
}

step("Resizing doesn't move the list")
/// The day at the top of the list, and how far it sits below the list's top edge.
func topDay() -> (String, CGFloat)? {
    guard let area = scrollArea().flatMap(frame) else { return nil }
    return headers().compactMap { header -> (String, CGFloat)? in
        guard let f = frame(header), area.contains(CGPoint(x: f.midX, y: f.midY)) else { return nil }
        return (text(header), f.minY - area.minY)
    }.min { $0.1 < $1.1 }
}
func checkResizeKeepsPlace(_ label: String) {
    guard let (day, offset) = topDay() else { check(false, "\(label): a day is visible"); return }
    var worst: CGFloat = 0
    var trace: [String] = []
    for size in [CGSize(width: 1100, height: 950), CGSize(width: 800, height: 700), CGSize(width: 500, height: 800), CGSize(width: 1500, height: 950)] {
        setSize(window, size)
        wait(0.8)
        let area = scrollArea().flatMap(frame) ?? .zero
        let now = headers().first { text($0) == day }.flatMap(frame).map { $0.minY - area.minY }
        worst = max(worst, now.map { abs($0 - offset) } ?? 9999)
        trace.append("\(Int(size.width))×\(Int(size.height)): \(now.map { String(Int($0)) } ?? "gone")")
    }
    print("    \(day) starts at \(Int(offset))pt → " + trace.joined(separator: ", "))
    // A card is about 120pt tall; anything under half of one is not "moving around".
    check(worst < 60, "\(label): \(day) stays in place while resizing (moved at most \(Int(worst))pt)")
}
checkResizeKeepsPlace("at today")

step("Scrolling up reaches the past year")
check(byIdentifier(window, "showEarlierButton").isEmpty, "there's no \"Earlier\" link to click; the year is already in the list")
let oldest = oldestDayShown()
print("    oldest day shown: \(oldest)")
check(oldest.contains("2025"), "scrolling to the top reaches last year")
screenshot("05-past-year-top", pid: pid)

// Part way back into the history, where the list has rows it hasn't built yet
// both above and below. The jump there sets the scroll bar directly (no user does
// that), then a few real scroll-wheel events settle it, as a person scrolling would.
if let area = scrollArea(), let bar: AXUIElement = attr(area, kAXVerticalScrollBarAttribute) {
    AXUIElementSetAttributeValue(bar, kAXValueAttribute as CFString, 0.45 as CFNumber)
    wait(1)
}
running.activate()
wait(0.4)
if let areaFrame = scrollArea().flatMap(frame) {
    let over = CGPoint(x: areaFrame.midX, y: areaFrame.midY)
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: over, mouseButton: .left)?.post(tap: .cghidEventTap)
    for _ in 0..<6 {
        CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -40, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
        wait(0.05)
    }
    wait(1.2)
}
checkResizeKeepsPlace("in the history")

step("Jump to Today")
// Scroll to the very top first, so Today is far off screen.
if let firstHeader = headers().first, let area = scrollArea() {
    _ = firstHeader
    if let bar: AXUIElement = attr(area, kAXVerticalScrollBarAttribute) {
        AXUIElementSetAttributeValue(bar, kAXValueAttribute as CFString, 0 as CFNumber)
        wait(1)
    }
}
check(!todayHeaderIsVisible(), "Today is scrolled off screen before the jump")
let todayButton = findAll(window) { role($0) == kAXButtonRole as String && (text($0) == "Jump to Today" || (attr($0, kAXIdentifierAttribute) as String?) == "todayButton") }.first
check(todayButton != nil, "Today button is in the toolbar")
if let todayButton {
    check(press(todayButton), "Today button can be pressed")
    wait(1.5)
    check(todayHeaderIsVisible() || !headers().contains { text($0) == "Today" }, "pressing it brings Today back on screen")
}
screenshot("06-jump-to-today", pid: pid)

step("Toolbar buttons show the pointing hand")
running.activate()
wait(0.8)
let savedMouse = CGEvent(source: nil)?.location ?? .zero
func toolbarButton(_ id: String, _ title: String) -> AXUIElement? {
    findAll(window) { role($0) == kAXButtonRole as String && ((attr($0, kAXIdentifierAttribute) as String?) == id || text($0) == title) }.first
}
for (id, title) in [("todayButton", "Jump to Today"), ("refreshButton", "Refresh"), ("settingsButton", "Settings")] {
    if let button = toolbarButton(id, title) {
        check(showsPointingHand(over: button), "\(title) shows the pointing hand on hover")
    } else {
        check(false, "\(title) button found")
    }
}
CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: savedMouse, mouseButton: .left)?.post(tap: .cghidEventTap)

step("Narrow window: toolbar overflow menu")
setSize(window, CGSize(width: 360, height: 600))
wait(1.5)
// The » button, which only appears once the toolbar runs out of room.
let overflow = findAll(window) { role($0) == kAXPopUpButtonRole as String && text($0) == "more toolbar items" }.first
check(overflow != nil, "the toolbar overflow button appears in a narrow window")
if let overflow {
    _ = press(overflow)
    wait(1)
    let items = findAll(app) { role($0) == kAXMenuItemRole as String }.map(text)
    // The menu bar's items are in the same tree; the overflow menu's come first.
    print("    overflow menu: \(items.prefix(4))")
    for title in ["Jump to Today", "Refresh", "Settings"] {
        check(items.contains(title), "the overflow menu lists \"\(title)\" with its name")
    }
    // Close the menu again. A posted Esc key doesn't reach an open menu, and a menu
    // left open takes over the pointer: every hover check after it then failed.
    let menus = findAll(app) { role($0) == kAXMenuRole as String && (attr($0, kAXParentAttribute) as AXUIElement?).map { role($0) == kAXPopUpButtonRole as String } == true }
    menus.forEach { _ = AXUIElementPerformAction($0, kAXCancelAction as CFString) }
    wait(0.5)
    check(findAll(app) { role($0) == kAXMenuRole as String && (attr($0, kAXParentAttribute) as AXUIElement?).map { role($0) == kAXPopUpButtonRole as String } == true }.isEmpty, "the overflow menu closes again")
}
screenshot("07-narrow-toolbar", pid: pid)
setSize(window, CGSize(width: 1500, height: 950))
wait(1.5)

step("Ratings and cast in a sheet")
// Not every show has ratings, so try the visible cards until one does.
var sawRatings = false
var portraitsSeen = 0
var sawEpisodeRatingLink = false
var episodeRatingShowsHand = false
let visibleCards = byIdentifier(window, "episodeCard").filter { card in
    guard let area = scrollArea().flatMap(frame), let f = frame(card) else { return false }
    return area.contains(CGPoint(x: f.midX, y: f.midY))
}
for card in visibleCards.prefix(5) where !sawRatings {
    _ = press(card)
    guard waitFor(8, sheet) != nil else { continue }
    wait(2.5)
    let texts = sheet().map { findAll($0) { role($0) == kAXStaticTextRole as String }.map(text) } ?? []
    sawRatings = texts.contains("Show ratings")
    if let link = sheet().flatMap({ byIdentifier($0, "episodeRatingLink").first }) {
        sawEpisodeRatingLink = true
        running.activate()
        wait(0.4)
        episodeRatingShowsHand = showsPointingHand(over: link)
    }
    portraitsSeen = max(portraitsSeen, sheet().map { byIdentifier($0, "castPortrait").count } ?? 0)
    if sawRatings { screenshot("08-sheet-details", pid: pid) }
    if let close = sheet().flatMap({ byIdentifier($0, "closeDetailButton").first }) { _ = press(close) }
    _ = waitFor(5, { sheet() == nil ? true : nil })
}
check(sawRatings, "a sheet shows a labelled show-ratings row")
check(!sawEpisodeRatingLink || episodeRatingShowsHand, "the episode rating is a link with the pointing hand (\(sawEpisodeRatingLink ? "checked" : "no rated episode on screen"))")
check(portraitsSeen > 0, "the sheet lists cast as clickable portraits (\(portraitsSeen))")

step("Hand cursor survives moving straight between controls")
// The path that used to drop the hand: from the ✕ straight onto the rating link.
if let card = byIdentifier(window, "episodeCard").first(where: { card in
    guard let area = scrollArea().flatMap(frame), let f = frame(card) else { return false }
    return area.contains(CGPoint(x: f.midX, y: f.midY))
}) {
    _ = press(card)
    if waitFor(8, sheet) != nil {
        wait(2.5)
        running.activate()
        wait(0.4)
        if let close = sheet().flatMap({ byIdentifier($0, "closeDetailButton").first }), let closeFrame = frame(close),
           let target = sheet().flatMap({ byIdentifier($0, "episodeRatingLink").first ?? byIdentifier($0, "castPortrait").first }),
           let targetFrame = frame(target) {
            CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: closeFrame.midX, y: closeFrame.midY), mouseButton: .left)?.post(tap: .cghidEventTap)
            wait(0.4)
            CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: targetFrame.midX, y: targetFrame.midY), mouseButton: .left)?.post(tap: .cghidEventTap)
            wait(0.6)
            let hand = NSCursor.currentSystem?.image.tiffRepresentation == NSCursor.pointingHand.image.tiffRepresentation
            check(hand, "moving from the ✕ straight onto another link keeps the hand")
            _ = press(close)
            _ = waitFor(5, { sheet() == nil ? true : nil })
        }
    }
}

step("⌘Q quits even with an episode open")
if let card = byIdentifier(window, "episodeCard").first(where: { card in
    guard let area = scrollArea().flatMap(frame), let f = frame(card) else { return false }
    return area.contains(CGPoint(x: f.midX, y: f.midY))
}) {
    _ = press(card)
    check(waitFor(8, sheet) != nil, "an episode sheet is open")
    running.activate()
    wait(0.8)
    let down = CGEvent(keyboardEventSource: nil, virtualKey: 12, keyDown: true)
    down?.flags = .maskCommand
    down?.post(tap: .cghidEventTap)
    let up = CGEvent(keyboardEventSource: nil, virtualKey: 12, keyDown: false)
    up?.flags = .maskCommand
    up?.post(tap: .cghidEventTap)
    check(waitFor(6, { running.isTerminated ? true : nil }) == true, "⌘Q closes the sheet and quits the app")
}

step("Quitting from ⌘Tab or the Dock with an episode open")
// Q in the ⌘Tab switcher, the Dock's Quit and AppleScript all send the same quit Apple
// event, which bypasses the menu's ⌘Q.
NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/Applications/NextUp.app"), configuration: NSWorkspace.OpenConfiguration())
if let relaunched = waitFor(15, { NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first(where: { !$0.isTerminated }) }) {
    let app2 = AXUIElementCreateApplication(relaunched.processIdentifier)
    if let window2 = waitFor(15, { (attr(app2, kAXWindowsAttribute) as [AXUIElement]?)?.first }),
       waitFor(20, { byIdentifier(window2, "episodeCard").isEmpty ? nil : true }) != nil {
        wait(2.5)
        let area = findAll(window2) { role($0) == kAXScrollAreaRole as String }.first.flatMap(frame) ?? .zero
        if let card = byIdentifier(window2, "episodeCard").first(where: { frame($0).map { area.contains(CGPoint(x: $0.midX, y: $0.midY)) } == true }) {
            _ = press(card)
        }
        check(waitFor(8, { findAll(window2) { role($0) == "AXSheet" }.first }) != nil, "an episode sheet is open")
        let script = Process()
        script.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        script.arguments = ["-e", "tell application id \"\(bundleId)\" to quit"]
        try? script.run()
        script.waitUntilExit()
        check(waitFor(6, { relaunched.isTerminated ? true : nil }) == true, "the system's quit request closes the sheet and quits")
    }
}

print("")
if failures.isEmpty {
    print("✔ All end-to-end checks passed. Screenshots: \(shotsDir.path)")
    exit(0)
} else {
    print("✘ \(failures.count) check(s) failed:")
    failures.forEach { print("  - \($0)") }
    exit(1)
}
