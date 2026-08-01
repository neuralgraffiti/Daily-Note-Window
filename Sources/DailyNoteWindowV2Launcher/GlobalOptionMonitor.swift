import AppKit
import ApplicationServices

struct GlobalMonitorStatus {
    let accessibilityTrusted: Bool
    let listenEventTrusted: Bool
    let flagsMonitorInstalled: Bool
    let keyMonitorInstalled: Bool
    let localMonitorInstalled: Bool
}

struct OptionTapDetector {
    private var optionDownAt: TimeInterval?
    private var lastCleanReleaseAt: TimeInterval?
    private var chordWasDirty = false

    mutating func markChordDirty() {
        chordWasDirty = true
    }

    mutating func flagsChanged(
        timestamp: TimeInterval,
        optionIsDown: Bool,
        hasOtherModifiers: Bool
    ) -> Bool {
        if optionIsDown {
            if optionDownAt == nil {
                optionDownAt = timestamp
                chordWasDirty = hasOtherModifiers
            }
            return false
        }

        guard let pressedAt = optionDownAt else { return false }
        optionDownAt = nil
        let wasTap = timestamp - pressedAt <= 0.28 && !chordWasDirty
        chordWasDirty = false
        guard wasTap else {
            lastCleanReleaseAt = nil
            return false
        }

        if let lastRelease = lastCleanReleaseAt, timestamp - lastRelease <= 0.4 {
            lastCleanReleaseAt = nil
            return true
        }
        lastCleanReleaseAt = timestamp
        return false
    }
}

@MainActor
final class GlobalOptionMonitor {
    private var globalFlagsMonitor: Any?
    private var globalKeyMonitor: Any?
    private var localFlagsMonitor: Any?
    private var localKeyMonitor: Any?
    private var detector = OptionTapDetector()
    private let callback: () -> Void

    init(callback: @escaping () -> Void) {
        self.callback = callback
    }

    @discardableResult
    func start(promptForPermission: Bool) -> GlobalMonitorStatus {
        stop()
        let accessibilityTrusted: Bool
        if promptForPermission {
            accessibilityTrusted = AXIsProcessTrustedWithOptions(
                ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            )
        } else {
            accessibilityTrusted = AXIsProcessTrusted()
        }

        var listenEventTrusted = CGPreflightListenEventAccess()
        if promptForPermission && !listenEventTrusted {
            listenEventTrusted = CGRequestListenEventAccess()
        }

        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            Task { @MainActor in self?.handleFlags(event) }
        }
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.keyDown, .leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor in self?.detector.markChordDirty() }
        }
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlags(event)
            return event
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.keyDown, .leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            self?.detector.markChordDirty()
            return event
        }

        return GlobalMonitorStatus(
            accessibilityTrusted: accessibilityTrusted,
            listenEventTrusted: listenEventTrusted,
            flagsMonitorInstalled: globalFlagsMonitor != nil,
            keyMonitorInstalled: globalKeyMonitor != nil,
            localMonitorInstalled: localFlagsMonitor != nil && localKeyMonitor != nil
        )
    }

    func stop() {
        [globalFlagsMonitor, globalKeyMonitor].compactMap { $0 }.forEach(NSEvent.removeMonitor)
        [localFlagsMonitor, localKeyMonitor].compactMap { $0 }.forEach(NSEvent.removeMonitor)
        globalFlagsMonitor = nil
        globalKeyMonitor = nil
        localFlagsMonitor = nil
        localKeyMonitor = nil
    }

    private func handleFlags(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let otherModifiers: NSEvent.ModifierFlags = [.command, .control, .shift]
        if detector.flagsChanged(
            timestamp: event.timestamp,
            optionIsDown: flags.contains(.option),
            hasOtherModifiers: !flags.intersection(otherModifiers).isEmpty
        ) {
            callback()
        }
    }
}
