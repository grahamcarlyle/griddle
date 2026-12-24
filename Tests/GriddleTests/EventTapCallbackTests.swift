import CoreGraphics
import Testing
@testable import GriddleLib

@Suite("Event tap callback")
struct EventTapCallbackTests {
    /// Runs the callback `count` times and returns how much the event's retain count grew.
    private func retainGrowth(type: CGEventType, count: Int) throws -> Int {
        let source = RealInputSource(modifierKeys: ["ctrl", "alt"])
        let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true))
        let proxy = try #require(CGEventTapProxy(bitPattern: 1))  // unused by the callback
        let refcon = Unmanaged.passUnretained(source).toOpaque()

        let before = CFGetRetainCount(event)
        for _ in 0..<count {
            let returned = RealInputSource.eventTapCallback(proxy, type, event, refcon)
            #expect(returned?.toOpaque() == Unmanaged.passUnretained(event).toOpaque())
        }
        return withExtendedLifetime(source) { CFGetRetainCount(event) - before }
    }

    @Test("passing an event through doesn't leak it", arguments: [CGEventType.keyDown, .keyUp])
    func passThrough(type: CGEventType) throws {
        // A leak grows with every call; the compiler's own temporary references can be off by a few.
        let growth = try retainGrowth(type: type, count: 100)
        #expect(abs(growth) < 10)
    }
}
