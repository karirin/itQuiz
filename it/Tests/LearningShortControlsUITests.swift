import XCTest

final class LearningShortControlsUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "Swift-Beginners-app.it")

    override func setUp() {
        continueAfterFailure = false
        executionTimeAllowance = 120
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-LearningVideoPreview", "-VideoQAAccount", UUID().uuidString]
        if name.contains("LargeText") {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        let topic = app.buttons["videos.topic.dns"]
        XCTAssertTrue(topic.waitForExistence(timeout: 30))
        topic.tap()
        let short = app.buttons["videos.play.dns_short1.mp4"]
        XCTAssertTrue(short.waitForExistence(timeout: 10))
        for _ in 0..<5 {
            if short.isHittable { break }
            app.swipeUp()
        }
        short.tap()
        let play = app.buttons["videos.shortPlayPause"]
        XCTAssertTrue(play.waitForExistence(timeout: 20))
        waitFor { play.isEnabled && play.label == "一時停止" }
    }

    private func waitFor(_ condition: @escaping () -> Bool, timeout: TimeInterval = 10) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: timeout), .completed)
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private var position: Int {
        Int(app.staticTexts["videos.shortElapsed"].label.replacingOccurrences(of: "秒", with: "")) ?? -1
    }

    private func assertInsideScreen(_ element: XCUIElement) {
        XCTAssertTrue(element.exists && element.isHittable, element.identifier)
        let screen = app.frame.insetBy(dx: -1, dy: -1)
        XCTAssertTrue(screen.contains(element.frame), "\(element.identifier): \(element.frame), screen: \(screen)")
    }

    func testFullscreenControlsSeekSpeedAndHidePreservePause() {
        let surface = app.descendants(matching: .any)["videos.shortSurface"]
        XCTAssertTrue(surface.exists)
        XCTAssertEqual(surface.frame.width, app.frame.width, accuracy: 2)
        XCTAssertEqual(surface.frame.height, app.frame.height, accuracy: 2)
        let play = app.buttons["videos.shortPlayPause"]
        play.tap()
        waitFor { play.label == "再生" }
        app.sliders["videos.shortPosition"].adjust(toNormalizedSliderPosition: 0)
        waitFor { self.position == 0 }
        for (skip, expected) in [(10, 10), (-10, 0)] {
            let button = app.buttons["videos.skip.\(skip)"]
            assertInsideScreen(button)
            button.tap()
            waitFor { self.position == expected }
            XCTAssertEqual(play.label, "再生")
        }
        // DNS's free short is about 27 seconds; +30 must clamp at its end.
        app.buttons["videos.skip.30"].tap()
        waitFor { self.position >= 26 && self.position <= 28 }
        XCTAssertEqual(play.label, "再生")
        app.buttons["videos.skip.-30"].tap()
        waitFor { self.position == 0 }
        XCTAssertEqual(play.label, "再生")
        let speed = app.buttons["videos.playbackRate"]
        assertInsideScreen(speed)
        speed.tap()
        let faster = app.buttons["videos.rate.1.5"]
        XCTAssertTrue(faster.waitForExistence(timeout: 5))
        faster.tap()
        XCTAssertEqual(speed.value as? String, "1.5倍")
        XCTAssertEqual(play.label, "再生")
        app.sliders["videos.shortPosition"].adjust(toNormalizedSliderPosition: 0.4)
        waitFor { self.position > 0 }
        capture("short-controls-visible")

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42)).tap()
        XCTAssertFalse(play.exists)
        let seek = app.sliders["videos.shortPosition"]
        assertInsideScreen(seek)
        XCTAssertGreaterThanOrEqual(seek.frame.height, 40)
        seek.adjust(toNormalizedSliderPosition: 0.2)
        XCTAssertTrue(app.staticTexts["1 / 165"].exists, "Scrubbing must not navigate to another short")
        capture("short-controls-hidden-thin-timeline")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42)).tap()
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        XCTAssertEqual(play.label, "再生")
        XCTAssertEqual(speed.value as? String, "1.5倍")
        app.buttons["videos.close"].tap()
    }

    func testVerticalNavigationKeepsPremiumGate() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.63))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.28)))
        XCTAssertTrue(app.staticTexts["2 / 165"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["videos.premiumPlan"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["videos.shortPlayPause"].isEnabled)
        XCTAssertFalse(app.buttons["videos.playbackRate"].isEnabled)
        capture("short-second-premium-gate")
        app.buttons["videos.nextShort"].tap()
        XCTAssertTrue(app.staticTexts["3 / 165"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["videos.premiumPlan"].exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.28))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.63)))
        XCTAssertTrue(app.staticTexts["2 / 165"].waitForExistence(timeout: 10))
        app.buttons["videos.close"].tap()
    }

    func testLargeTextButtonsRemainInsideScreen() {
        for identifier in ["videos.skip.-30", "videos.skip.-10", "videos.shortPlayPause",
                           "videos.skip.10", "videos.skip.30", "videos.playbackRate", "videos.nextShort"] {
            assertInsideScreen(app.buttons[identifier])
        }
        assertInsideScreen(app.sliders["videos.shortPosition"])
        XCTAssertFalse(app.buttons["videos.playbackRate"].frame.intersects(app.buttons["videos.nextShort"].frame))
        XCTAssertFalse(app.buttons["videos.shortPlayPause"].frame.intersects(app.buttons["videos.skip.10"].frame))
        capture("short-controls-largest-text")
        app.buttons["videos.close"].tap()
    }
}
