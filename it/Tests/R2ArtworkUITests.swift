import XCTest

final class R2ArtworkUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "local.itquest.artwork.qa20261120")

    private func check(_ mode: String, arguments: [String]) {
        continueAfterFailure = false
        app.launchArguments = ["-R2ArtworkQA", "-R2QAGallery", "-R2QAClearCache"] + arguments
        app.launch()
        let result = app.staticTexts["qa.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 30))
        let completed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH 'PASS:' OR label BEGINSWITH 'FAIL:'"), object: result)
        XCTAssertEqual(XCTWaiter.wait(for: [completed], timeout: 120), .completed, result.label)
        XCTAssertTrue(result.label.hasPrefix("PASS:"), result.label)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = mode
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.terminate()
    }

    func testEmptyCacheOffline() {
        check("empty-cache-offline", arguments: ["-ForceOfflineMode"])
    }

    func testEmptyCacheArtworkStopped() {
        check("empty-cache-http429", arguments: ["-R2QAStopArtwork"])
    }

    func testEmptyCacheOnline() {
        check("empty-cache-online", arguments: [])
    }
}
