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
