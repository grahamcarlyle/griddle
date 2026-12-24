import Testing
@testable import GriddleLib

@Suite("Modifier tap detection")
struct ModifierTapDetectorTests {
    @Test("pressing and releasing the modifiers alone is a tap")
    func tap() {
        var detector = ModifierTapDetector()
        #expect(detector.modifiersChanged(held: true) == false)
        #expect(detector.modifiersChanged(held: false) == true)
        #expect(detector.modifiersChanged(held: false) == false)
    }

    @Test("a key press while the modifiers are held is not a tap")
    func shortcut() {
        var detector = ModifierTapDetector()
        _ = detector.modifiersChanged(held: true)
        detector.cancel()
        #expect(detector.modifiersChanged(held: false) == false)
    }

    @Test("Shift changing while the modifiers stay held doesn't undo a cancel")
    func shiftAfterShortcut() {
        var detector = ModifierTapDetector()
        _ = detector.modifiersChanged(held: true)
        detector.cancel()
        #expect(detector.modifiersChanged(held: true) == false)
        #expect(detector.modifiersChanged(held: false) == false)
    }

    @Test("a tap after a shortcut still counts")
    func tapAfterShortcut() {
        var detector = ModifierTapDetector()
        _ = detector.modifiersChanged(held: true)
        detector.cancel()
        _ = detector.modifiersChanged(held: false)
        _ = detector.modifiersChanged(held: true)
        #expect(detector.modifiersChanged(held: false) == true)
    }

    @Test("a key press with no modifiers held doesn't affect the next tap")
    func typingBeforeTap() {
        var detector = ModifierTapDetector()
        detector.cancel()
        _ = detector.modifiersChanged(held: true)
        #expect(detector.modifiersChanged(held: false) == true)
    }
}
