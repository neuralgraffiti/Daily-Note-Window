#!/usr/bin/env swift
// Opt-in window-order observation; see docs/MACOS_INTEGRATION.md before running.
import AppKit
import ApplicationServices
import Darwin
import Foundation

struct CheckFailure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

enum DispatchMode: String { case socket, option }

struct Configuration {
    let launcher: URL
    let mode: DispatchMode

    init(_ arguments: [String]) throws {
        guard arguments.count == 4, arguments[0] == "--launcher-binary",
              arguments[2] == "--dispatch", let mode = DispatchMode(rawValue: arguments[3]) else {
            throw CheckFailure("Usage: swift scripts/macos-window-integration.swift --launcher-binary /absolute/path/to/running/launcher --dispatch socket|option")
        }
        guard arguments[1].hasPrefix("/") else {
            throw CheckFailure("Launcher binary path must be absolute.")
        }
        launcher = URL(fileURLWithPath: arguments[1]).resolvingSymlinksInPath()
        self.mode = mode
    }
}

func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw CheckFailure(message) }
}

func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
    return value
}

func text(_ element: AXUIElement, _ name: String) -> String? {
    attribute(element, name) as? String
}

func windows(_ app: NSRunningApplication) throws -> [AXUIElement] {
    guard let result = attribute(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute) as? [AXUIElement] else {
        throw CheckFailure("SKIP: Cannot inspect Obsidian windows. Grant Accessibility to the terminal running Swift in System Settings → Privacy & Security → Accessibility; restart the terminal.")
    }
    return result
}

func windowNumber(_ element: AXUIElement) -> Int? {
    (attribute(element, "AXWindowNumber") as? NSNumber)?.intValue
}

struct WindowInfo {
    let id: Int
    let ownerPID: pid_t
    let name: String
    let layer: Int
    let onScreen: Bool
    let order: Int
    let bounds: CGRect
}

func snapshot(_ options: CGWindowListOption = [.optionAll, .excludeDesktopElements]) throws -> [WindowInfo] {
    guard let entries = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
        throw CheckFailure("SKIP: CoreGraphics window listing is unavailable. Allow Screen Recording for the terminal in System Settings → Privacy & Security, then restart it.")
    }
    return entries.enumerated().compactMap { index, item in
        guard let id = item[kCGWindowNumber as String] as? Int,
              let pid = item[kCGWindowOwnerPID as String] as? Int,
              let bounds = item[kCGWindowBounds as String] as? [String: CGFloat],
              let x = bounds["X"], let y = bounds["Y"], let width = bounds["Width"], let height = bounds["Height"] else { return nil }
        return WindowInfo(id: id, ownerPID: pid_t(pid), name: item[kCGWindowName as String] as? String ?? "",
                          layer: item[kCGWindowLayer as String] as? Int ?? 0,
                          onScreen: item[kCGWindowIsOnscreen as String] as? Bool ?? false,
                          order: index, bounds: CGRect(x: x, y: y, width: width, height: height))
    }
}

func match(_ element: AXUIElement, in entries: [WindowInfo], pid: pid_t) throws -> WindowInfo {
    let candidates = entries.filter { $0.ownerPID == pid && $0.layer == 0 }
    if let id = windowNumber(element) {
        guard let result = candidates.first(where: { $0.id == id }) else {
            throw CheckFailure("AX window number \(id) not found in CoreGraphics snapshot")
        }
        return result
    }
    // AXWindowNumber is not exposed on all Electron/macOS versions. Only accept an unambiguous title + geometry match.
    guard let title = text(element, kAXTitleAttribute), !title.isEmpty,
          let position = attribute(element, kAXPositionAttribute),
          let size = attribute(element, kAXSizeAttribute) else {
        throw CheckFailure("SKIP: Window has no AX window number, title, or bounds; cannot establish a stable CG identity.")
    }
    var point = CGPoint.zero
    var dimensions = CGSize.zero
    guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
          AXValueGetValue(size as! AXValue, .cgSize, &dimensions) else {
        throw CheckFailure("SKIP: Cannot read AX window geometry for safe CG matching.")
    }
    let matches = candidates.filter {
        $0.name == title && abs($0.bounds.minX - point.x) < 8 && abs($0.bounds.minY - point.y) < 8
            && abs($0.bounds.width - dimensions.width) < 8 && abs($0.bounds.height - dimensions.height) < 8
    }
    guard matches.count == 1 else {
        throw CheckFailure("SKIP: AX/CG matching for '\(title)' is ambiguous (\(matches.count) matches); refusing to guess a window ID.")
    }
    return matches[0]
}

func visibleDailyWindow(_ app: NSRunningApplication, in entries: [WindowInfo], id: Int) throws -> AXUIElement? {
    guard let entry = entries.first(where: { $0.id == id && $0.ownerPID == app.processIdentifier && $0.onScreen }) else {
        return nil
    }
    let candidates = try windows(app).filter { element in
        guard let position = attribute(element, kAXPositionAttribute),
              let size = attribute(element, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(),
              CFGetTypeID(size) == AXValueGetTypeID() else { return false }
        var point = CGPoint.zero
        var dimensions = CGSize.zero
        return AXValueGetValue(position as! AXValue, .cgPoint, &point)
            && AXValueGetValue(size as! AXValue, .cgSize, &dimensions)
            && abs(entry.bounds.minX - point.x) < 8 && abs(entry.bounds.minY - point.y) < 8
            && abs(entry.bounds.width - dimensions.width) < 8
            && abs(entry.bounds.height - dimensions.height) < 8
    }
    guard candidates.count <= 1 else {
        throw CheckFailure("SKIP: Multiple AX windows match the known Daily Note CG window geometry; refusing to guess.")
    }
    return candidates.first
}

func focusedEditor(_ app: NSRunningApplication, popout: AXUIElement) throws -> Bool {
    let axApp = AXUIElementCreateApplication(app.processIdentifier)
    guard let focusedWindow = attribute(axApp, kAXFocusedWindowAttribute),
          CFEqual(focusedWindow, popout) else {
        throw CheckFailure("Daily Note window is not the focused AX window")
    }
    guard let focused = attribute(axApp, kAXFocusedUIElementAttribute) else {
        return false // Window focus is verified; this Obsidian session does not expose editor focus through AX.
    }
    let role = text(focused as! AXUIElement, kAXRoleAttribute) ?? "unknown"
    guard role == kAXTextAreaRole as String || role == kAXTextFieldRole as String else {
        throw CheckFailure("Expected focused editable text area in Daily Note window; got \(role). Check that the editor is in edit mode.")
    }
    return true
}

func waitFor(_ label: String, timeout: TimeInterval = 5, _ predicate: () throws -> Bool) throws {
    let deadline = Date().addingTimeInterval(timeout)
    repeat {
        if try predicate() { return }
        Thread.sleep(forTimeInterval: 0.15)
    } while Date() < deadline
    throw CheckFailure("Timed out waiting for \(label)")
}

func sendSocket() throws {
    let path = "/tmp/com.nar.daily-note-window-\(getuid())/command.sock"
    let directory = (path as NSString).deletingLastPathComponent
    var metadata = stat()
    guard lstat(directory, &metadata) == 0, metadata.st_uid == getuid(),
          metadata.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR), metadata.st_mode & 0o7777 == 0o700,
          lstat(path, &metadata) == 0, metadata.st_uid == getuid(),
          metadata.st_mode & mode_t(S_IFMT) == mode_t(S_IFSOCK) else {
        throw CheckFailure("SKIP: Private plugin socket is missing or unsafe; load the plugin in the Vault being observed.")
    }
    let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
    guard descriptor >= 0 else { throw CheckFailure("Cannot create local socket") }
    defer { close(descriptor) }
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    let bytes = Array(path.utf8CString)
    guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { throw CheckFailure("Socket path too long") }
    withUnsafeMutableBytes(of: &address.sun_path) { destination in
        destination.initializeMemory(as: UInt8.self, repeating: 0)
        for (index, byte) in bytes.enumerated() { destination[index] = UInt8(bitPattern: byte) }
    }
    let result = withUnsafePointer(to: &address) { pointer in
        pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    guard result == 0 else { throw CheckFailure("SKIP: Plugin socket refused connection; ensure test vault owns it.") }
    let payload = Array("{\"action\":\"toggle\"}\n".utf8)
    guard payload.withUnsafeBytes({ write(descriptor, $0.baseAddress, $0.count) }) == payload.count else {
        throw CheckFailure("Could not deliver toggle to plugin socket")
    }
}

func doubleOption() throws {
    guard let source = CGEventSource(stateID: .hidSystemState) else { throw CheckFailure("Cannot create HID event source") }
    // Option keycode 58; post synthetic flagsChanged down/up events through the HID event tap.
    for _ in 0..<2 {
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: 58, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: 58, keyDown: false) else {
            throw CheckFailure("Cannot create Option key events")
        }
        down.type = .flagsChanged
        up.type = .flagsChanged
        down.flags = .maskAlternate
        up.flags = []
        down.post(tap: .cghidEventTap)
        Thread.sleep(forTimeInterval: 0.08)
        up.post(tap: .cghidEventTap)
        Thread.sleep(forTimeInterval: 0.12)
    }
}

func shortcutTimestamp() -> String? {
    let path = "/tmp/com.nar.daily-note-window-\(getuid())/diagnostics.json"
    guard let data = FileManager.default.contents(atPath: path),
          let status = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
    return status["lastShortcutAt"] as? String
}

func dispatch(_ mode: DispatchMode) throws {
    if mode == .socket {
        try sendSocket()
    } else {
        let before = shortcutTimestamp()
        // Launcher diagnostics record whole seconds; allow the next event a distinct timestamp.
        if let before {
            try waitFor("next launcher diagnostic second", timeout: 2) {
                shortcutTimestamp() != before || ISO8601DateFormatter().string(from: Date()) != before
            }
        }
        try doubleOption()
        try waitFor("launcher shortcut dispatch") {
            guard let after = shortcutTimestamp() else { return false }
            return after != before
        }
    }
}

final class ForegroundControl {
    private let panel: NSPanel
    let title = "Daily Note Window integration foreground control \(UUID().uuidString)"

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        panel = NSPanel(contentRect: NSRect(x: 120, y: 120, width: 340, height: 180),
                        styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = title
        panel.level = .normal
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.moveToActiveSpace]
        panel.contentView = NSTextField(labelWithString: "Integration foreground control — do not type here")
        panel.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
        panel.orderFrontRegardless()
        pump()
    }

    func activate() {
        panel.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
        panel.orderFrontRegardless()
        pump()
    }

    func close() { panel.close() }
}

func pump() {
    RunLoop.current.run(until: Date().addingTimeInterval(0.2))
}

func foregroundEntry(_ control: ForegroundControl, in items: [WindowInfo]) throws -> WindowInfo {
    let matches = items.filter { $0.ownerPID == getpid() && $0.name == control.title && $0.onScreen }
    guard matches.count == 1 else { throw CheckFailure("SKIP: Cannot establish unique harness-owned foreground window ID") }
    return matches[0]
}

func assertMainBehindControl(_ items: [WindowInfo], mainID: Int, controlID: Int) throws -> Bool {
    guard let main = items.first(where: { $0.id == mainID }) else {
        throw CheckFailure("Main window ID disappeared from CoreGraphics snapshot")
    }
    guard main.onScreen else {
        throw CheckFailure("Main window became hidden or left this Desktop")
    }
    guard let foreground = items.first(where: { $0.id == controlID && $0.ownerPID == getpid() }) else {
        throw CheckFailure("SKIP: Harness-owned foreground window disappeared from CoreGraphics snapshot")
    }
    return main.order > foreground.order
}

func assertMainBehindControl(mainID: Int, controlID: Int) throws -> Bool {
    try assertMainBehindControl(try snapshot([.optionOnScreenOnly, .excludeDesktopElements]),
                                mainID: mainID, controlID: controlID)
}

func run(_ config: Configuration) throws {
    let manager = FileManager.default
    try require(manager.isExecutableFile(atPath: config.launcher.path), "SKIP: Explicit launcher binary is not executable")
    guard let obsidian = NSRunningApplication.runningApplications(withBundleIdentifier: "md.obsidian").only,
          let launcher = NSWorkspace.shared.runningApplications.filter({ $0.executableURL?.resolvingSymlinksInPath() == config.launcher }).only else {
        throw CheckFailure("SKIP: Require one running Obsidian process and one running process matching the explicit launcher binary; close duplicate launcher processes.")
    }
    guard AXIsProcessTrusted() else {
        throw CheckFailure("SKIP: Grant the terminal Accessibility in System Settings → Privacy & Security → Accessibility, then restart it.")
    }
    if config.mode == .option {
        guard CGPreflightPostEventAccess(), CGPreflightListenEventAccess() else {
            throw CheckFailure("SKIP: Grant the terminal Accessibility and Input Monitoring in System Settings → Privacy & Security, then restart it.")
        }
    }
    let allAX = try windows(obsidian)
    let mainCandidates = allAX.filter { candidate in
        let title = text(candidate, kAXTitleAttribute) ?? ""
        return !title.isEmpty && !title.hasPrefix("Daily Note ·")
    }
    guard mainCandidates.count == 1 else {
        throw CheckFailure("SKIP: Expected exactly one identifiable Obsidian main window; close extra Vault windows or select a single-window session.")
    }
    let main = mainCandidates[0]
    let initialWindows = try snapshot()
    let mainID = try match(main, in: initialWindows, pid: obsidian.processIdentifier).id
    guard initialWindows.first(where: { $0.id == mainID })?.onScreen == true else {
        throw CheckFailure("SKIP: Main Obsidian window must be visible on this Desktop before testing")
    }
    // Electron's hide() removes the pop-out from AXWindows and Obsidian can reset its title.
    // Match the plugin's last recorded bounds only when exactly one offscreen CG window fits.
    let statePath = "/tmp/com.nar.daily-note-window-\(getuid())/window-state.json"
    guard let stateData = manager.contents(atPath: statePath),
          let state = try? JSONSerialization.jsonObject(with: stateData) as? [String: Any],
          state["stage"] as? String == "hidden",
          let windowState = state["window"] as? [String: Any],
          windowState["visible"] as? Bool == false,
          let bounds = windowState["bounds"] as? [String: CGFloat],
          let x = bounds["x"], let y = bounds["y"],
          let width = bounds["width"], let height = bounds["height"] else {
        throw CheckFailure("SKIP: No hidden Daily Note window diagnostics; summon then hide the pop-out first.")
    }
    let hiddenDailyWindows = initialWindows.filter {
        $0.ownerPID == obsidian.processIdentifier && !$0.onScreen
            && $0.bounds.width == width && $0.bounds.height == height
            && abs($0.bounds.minX - x) < 8 && abs($0.bounds.minY - y) < 8
    }
    guard hiddenDailyWindows.count == 1 else {
        throw CheckFailure("SKIP: Hidden Daily Note CG identity is ambiguous (\(hiddenDailyWindows.count) matches to recorded bounds).")
    }
    let dailyID = hiddenDailyWindows[0].id
    let originalMainBounds = initialWindows.first(where: { $0.id == mainID })!.bounds
    try require(dailyID != mainID, "Main and Daily Note resolved to the same window ID")
    if config.mode == .option {
        let diagnosticsPath = "/tmp/com.nar.daily-note-window-\(getuid())/diagnostics.json"
        guard let data = manager.contents(atPath: diagnosticsPath),
              let status = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              status["processIdentifier"] as? Int == Int(launcher.processIdentifier),
              status["flagsMonitorInstalled"] as? Bool == true else {
            throw CheckFailure("SKIP: Explicit launcher has no matching process or installed flags monitor diagnostics; restart the launcher.")
        }
    }
    let previous = NSWorkspace.shared.frontmostApplication
    defer {
        if let previous, !previous.isTerminated {
            _ = previous.activate(options: [])
            print("Restored prior foreground application: \(previous.localizedName ?? "unknown")")
        }
    }
    print("Observing current Obsidian session; launcher PID \(launcher.processIdentifier), main CG ID \(mainID), Daily Note CG ID \(dailyID), dispatch \(config.mode.rawValue)")
    let control = ForegroundControl()
    defer { control.close() }
    var panelStatus = "foreground panel not found"
    do {
        try waitFor("harness-owned foreground panel") {
            let items = try snapshot([.optionOnScreenOnly, .excludeDesktopElements])
            guard let foreground = try? foregroundEntry(control, in: items),
                  let main = items.first(where: { $0.id == mainID }) else { return false }
            let frontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier
            panelStatus = "main onScreen=\(main.onScreen), main order=\(main.order), panel order=\(foreground.order), frontmost PID=\(frontmost ?? -1), harness PID=\(getpid())"
            return main.onScreen && main.order > foreground.order && frontmost == getpid()
        }
    } catch let error as CheckFailure where error.description.hasPrefix("Timed out") {
        throw CheckFailure("\(error); last observation: \(panelStatus)")
    }
    let controlID = try foregroundEntry(control, in: try snapshot([.optionOnScreenOnly, .excludeDesktopElements])).id
    print("Foreground control CG ID \(controlID); main window starts behind it")
    var editorFocusUnavailable = false
    func checkSummon(_ label: String) throws {
        var lastObservation = "Daily Note window did not become visible"
        do {
            try waitFor(label) {
                let items = try snapshot()
                guard items.first(where: { $0.id == dailyID })?.onScreen == true else { return false }
                lastObservation = "Daily Note visible; checking main-window order"
                guard try assertMainBehindControl(mainID: mainID, controlID: controlID) else {
                    throw CheckFailure("Main window moved in front of foreground control on \(label)")
                }
                guard let daily = try visibleDailyWindow(obsidian, in: items, id: dailyID) else {
                    lastObservation = "Daily Note visible but not uniquely matched in Accessibility"
                    return false
                }
                do {
                    if !(try focusedEditor(obsidian, popout: daily)) { editorFocusUnavailable = true }
                    return true
                } catch {
                    lastObservation = String(describing: error)
                    return false
                }
            }
        } catch let error as CheckFailure where error.description.hasPrefix("Timed out") {
            throw CheckFailure("\(error); last observation: \(lastObservation)")
        }
    }
    try dispatch(config.mode)
    try checkSummon("background Daily Note summon and window focus")
    print("PASS: first summon focused the existing Daily Note window without raising the main window")
    try dispatch(config.mode)
    try waitFor("focused Daily Note to hide") {
        let items = try snapshot()
        guard items.first(where: { $0.id == dailyID })?.onScreen != true else { return false }
        control.activate()
        return try assertMainBehindControl(mainID: mainID, controlID: controlID)
    }
    control.activate()
    try waitFor("panel foreground before second summon") {
        NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid()
    }
    try dispatch(config.mode)
    try checkSummon("same Daily Note to reappear with window focus")
    try dispatch(config.mode)
    try waitFor("second focused dismissal") {
        let items = try snapshot()
        return items.first(where: { $0.id == dailyID })?.onScreen != true
    }
    control.activate()
    try waitFor("main behind panel before negative control") {
        try assertMainBehindControl(mainID: mainID, controlID: controlID)
    }
    // Prove the same order assertion detects a raised main window without changing a real window.
    var simulated = try snapshot([.optionOnScreenOnly, .excludeDesktopElements])
    guard let foreground = simulated.first(where: { $0.id == controlID }) else {
        throw CheckFailure("Foreground control disappeared before negative control")
    }
    guard let mainIndex = simulated.firstIndex(where: { $0.id == mainID }) else {
        throw CheckFailure("Main Obsidian window disappeared before negative control")
    }
    let actualMain = simulated[mainIndex]
    simulated[mainIndex] = WindowInfo(id: actualMain.id, ownerPID: actualMain.ownerPID,
                                      name: actualMain.name, layer: actualMain.layer,
                                      onScreen: actualMain.onScreen, order: foreground.order - 1,
                                      bounds: actualMain.bounds)
    let simulatedOrderPasses = try assertMainBehindControl(simulated, mainID: mainID, controlID: controlID)
    try require(!simulatedOrderPasses, "Negative control did not detect simulated main-window raise")
    print("PASS: simulated main-window raise invalidated the same foreground-order assertion")
    try dispatch(config.mode)
    try checkSummon("third summon reuses Daily Note window")
    let final = try snapshot()
    try require(final.first(where: { $0.id == mainID })?.bounds == originalMainBounds,
                "Main Obsidian window bounds changed during summon/dismiss")
    guard let dailyBounds = final.first(where: { $0.id == dailyID })?.bounds else {
        throw CheckFailure("Daily Note window ID disappeared before final verification")
    }
    let ids = Set(final.filter { $0.ownerPID == obsidian.processIdentifier
        && ($0.name.hasPrefix("Daily Note ·") || ($0.id != mainID && $0.bounds == dailyBounds
            && $0.bounds != originalMainBounds && $0.onScreen)) }.map(\.id))
    try require(ids == [dailyID], "Daily Note window was duplicated or replaced: \(ids)")
    control.activate()
    let finalControl = try snapshot().first(where: { $0.id == controlID && $0.ownerPID == getpid() })
    try require(finalControl?.onScreen == true, "Foreground control ID changed or disappeared")
    print("PASS: window order, focused-window summon/hide/resummon, negative control, stable CG window ID \(dailyID)")
    if editorFocusUnavailable {
        print("UNVERIFIED: Obsidian did not expose AXFocusedUIElement; editor keyboard focus requires separate manual confirmation")
    } else {
        print("PASS: editor focus exposed through Accessibility on every summon")
    }
}

extension Collection {
    var only: Element? { count == 1 ? first : nil }
}

do {
    let config = try Configuration(Array(CommandLine.arguments.dropFirst()))
    try run(config)
} catch {
    fputs("\(error)\n", stderr)
    exit(1)
}
