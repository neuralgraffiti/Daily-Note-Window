import Darwin
import Testing
@testable import DailyNoteWindowV2Launcher

@Test func cleanDoubleOptionTriggersOnce() {
    var detector = OptionTapDetector()
    let firstDown = detector.flagsChanged(timestamp: 1.00, optionIsDown: true, hasOtherModifiers: false)
    let firstUp = detector.flagsChanged(timestamp: 1.10, optionIsDown: false, hasOtherModifiers: false)
    let secondDown = detector.flagsChanged(timestamp: 1.24, optionIsDown: true, hasOtherModifiers: false)
    let secondUp = detector.flagsChanged(timestamp: 1.34, optionIsDown: false, hasOtherModifiers: false)
    #expect(!firstDown)
    #expect(!firstUp)
    #expect(!secondDown)
    #expect(secondUp)
}

@Test func optionChordDoesNotTrigger() {
    var detector = OptionTapDetector()
    let chordDown = detector.flagsChanged(timestamp: 1.00, optionIsDown: true, hasOtherModifiers: true)
    let chordUp = detector.flagsChanged(timestamp: 1.10, optionIsDown: false, hasOtherModifiers: false)
    let cleanDown = detector.flagsChanged(timestamp: 1.20, optionIsDown: true, hasOtherModifiers: false)
    let cleanUp = detector.flagsChanged(timestamp: 1.30, optionIsDown: false, hasOtherModifiers: false)
    #expect(!chordDown)
    #expect(!chordUp)
    #expect(!cleanDown)
    #expect(!cleanUp)
}

@Test func packagedRuntimeRecognizesBundleIdentifierOrAppPath() {
    #expect(LauncherRuntime.isPackagedApp(
        bundleIdentifier: "com.nar.DailyNoteWindowStandalone",
        executablePath: "/tmp/DailyNoteWindowV2Launcher"
    ))
    #expect(LauncherRuntime.isPackagedApp(
        bundleIdentifier: nil,
        executablePath: "/Applications/Daily Note Window.app/Contents/MacOS/DailyNoteWindowV2Launcher"
    ))
    #expect(!LauncherRuntime.isPackagedApp(
        bundleIdentifier: nil,
        executablePath: "/tmp/DailyNoteWindowV2Launcher"
    ))
}

@Test func socketProtocolDistinguishesShowAndToggle() {
    #expect(DailyNoteSocketClient.socketPath == "/tmp/com.nar.daily-note-window-\(getuid())/command.sock")
    #expect(DailyNoteSocketClient.message(for: .show) == "{\"action\":\"show\"}\n")
    #expect(DailyNoteSocketClient.message(for: .toggle) == "{\"action\":\"toggle\"}\n")
}
