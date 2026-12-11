import XCTest
import RiskellWM

// The one line riskell switches in aerospace.toml while a native full-screen Space is up. Text in, text out: no file, no AeroSpace.
final class AeroSpaceMouseTests: XCTestCase {
    private let marker = "  # riskell: off while a native full-screen Space is up"
    private func pause(_ t: String) -> String? { AeroSpace.focusFollowsMouse(in: t, pause: true, marker: marker) }
    private func resume(_ t: String) -> String? { AeroSpace.focusFollowsMouse(in: t, pause: false, marker: marker) }

    func testDottedKeyPausesAndComesBackByteForByte() {
        let text = "config-version = 2\n\nfocus-follows-mouse.enabled = true   # mine\n\n[gaps]\ninner.horizontal = 7\n"
        let paused = pause(text)
        XCTAssertEqual(paused, "config-version = 2\n\nfocus-follows-mouse.enabled = false   # mine\(marker)\n\n[gaps]\ninner.horizontal = 7\n")
        XCTAssertEqual(paused.flatMap(resume), text)
    }

    func testTableFormIsFollowed() {
        let text = "[focus-follows-mouse]\nenabled = true\n[gaps]\nenabled = true\n"
        XCTAssertEqual(pause(text), "[focus-follows-mouse]\nenabled = false\(marker)\n[gaps]\nenabled = true\n")
    }

    func testNothingToDo() {
        XCTAssertNil(pause("focus-follows-mouse.enabled = false\n"), "off by the user's choice stays off")
        XCTAssertNil(resume("focus-follows-mouse.enabled = false\n"), "a false without the marker is never turned on")
        XCTAssertNil(pause("config-version = 2\n"), "no key, no change")
        XCTAssertNil(resume("focus-follows-mouse.enabled = true\n"), "already on")
        XCTAssertNil(pause("focus-follows-mouse.enabled = false\(marker)\n"), "already paused")
        XCTAssertNil(pause("[mode.main.binding]\nfocus-follows-mouse.enabled = true\n"), "the dotted key counts only at the top level")
    }
}
