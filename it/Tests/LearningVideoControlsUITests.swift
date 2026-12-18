import XCTest

final class LearningVideoControlsUITests: XCTestCase {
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
        XCTAssertTrue(app.buttons["videos.topic.dns"].waitForExistence(timeout: 30))
        app.buttons["videos.topic.dns"].tap()
        let play = app.buttons["videos.play.dns.mp4"]
        XCTAssertTrue(play.waitForExistence(timeout: 15))
        for _ in 0..<5 {
            if play.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(play.isHittable)
        play.tap()
        XCTAssertTrue(app.buttons["videos.mainPlayPause"].waitForExistence(timeout: 20))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.buttons["videos.mainPlayPause"].isEnabled
                && self.app.buttons["videos.mainPlayPause"].label == "一時停止"
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 25), .completed)
    }

    private func waitForPlaybackLabel(_ label: String) {
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.buttons["videos.mainPlayPause"].label == label
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 8), .completed)
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func assertLandscapeControlsStayInsideVideo() {
        let screen = app.frame
        let pictureWidth = min(screen.width, screen.height * 16 / 9)
        let pictureLeft = screen.midX - pictureWidth / 2
        let pictureRight = screen.midX + pictureWidth / 2
        let timeline = app.sliders["videos.mainPosition"].frame
        XCTAssertGreaterThanOrEqual(timeline.minX, pictureLeft + 22)
        XCTAssertLessThanOrEqual(timeline.maxX, pictureRight - 22)
        for identifier in ["videos.playbackRate", "videos.orientation", "videos.skip.-30",
                           "videos.skip.-10", "videos.mainPlayPause", "videos.skip.10", "videos.skip.30"] {
            let button = app.buttons[identifier]
            XCTAssertTrue(button.isHittable, identifier)
            XCTAssertGreaterThanOrEqual(button.frame.minX, pictureLeft + 20, identifier)
            XCTAssertLessThanOrEqual(button.frame.maxX, pictureRight - 20, identifier)
        }
        let speed = app.buttons["videos.playbackRate"].frame
        let back = app.buttons["videos.skip.-30"].frame
        XCTAssertFalse(speed.intersects(back), "Speed and transport must not overlap")
        let forward = app.buttons["videos.skip.30"].frame
        XCTAssertFalse(app.buttons["videos.orientation"].frame.intersects(forward))
    }

    func testPortraitControlsSeekingAndSpeed() {
        app.buttons["videos.mainPlayPause"].tap()
        waitForPlaybackLabel("再生")
        for seconds in [-30, -10, 10, 30] {
            XCTAssertTrue(app.buttons["videos.skip.\(seconds)"].isHittable)
        }
        XCTAssertFalse(app.staticTexts["全画面ボタンで大きく表示・横向きにも対応"].exists)
        app.buttons["videos.skip.10"].tap()
        let advanced = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.staticTexts["videos.mainElapsed"].label == "0:10"
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [advanced], timeout: 5), .completed)
        app.buttons["videos.skip.-30"].tap()
        let rewound = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.staticTexts["videos.mainElapsed"].label == "0:00"
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [rewound], timeout: 5), .completed)
        app.sliders["videos.mainPosition"].adjust(toNormalizedSliderPosition: 0.25)
        let scrubbed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.staticTexts["videos.mainElapsed"].label != "0:00"
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [scrubbed], timeout: 5), .completed)
        XCTAssertEqual(app.buttons["videos.mainPlayPause"].label, "再生")
        capture("portrait-bottom-controls")
        app.buttons["videos.playbackRate"].tap()
        capture("playback-speed-menu")
        app.buttons["videos.rate.1.5"].tap()
        XCTAssertEqual(app.buttons["videos.playbackRate"].value as? String, "1.5倍")
        XCTAssertEqual(app.buttons["videos.mainPlayPause"].label, "再生")
        app.buttons["videos.mainPlayPause"].tap()
        waitForPlaybackLabel("一時停止")
    }

    func testFullscreenButtonAndPhysicalRotationPreservePause() {
        app.buttons["videos.mainPlayPause"].tap()
        waitForPlaybackLabel("再生")
        app.buttons["videos.orientation"].tap()
        let rotated = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.frame.width > self.app.frame.height
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [rotated], timeout: 10), .completed)
        XCTAssertFalse(app.staticTexts["DNSのしくみ"].isHittable)
        XCTAssertEqual(app.buttons["videos.mainPlayPause"].label, "再生")
        let surface = app.descendants(matching: .any)["videos.mainSurface"]
        XCTAssertTrue(surface.exists)
        XCTAssertGreaterThanOrEqual(surface.frame.width, app.frame.width - 2)
        XCTAssertGreaterThanOrEqual(surface.frame.height, app.frame.height - 2)
        assertLandscapeControlsStayInsideVideo()
        capture("landscape-fullscreen-controls")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        XCTAssertFalse(app.buttons["videos.mainPlayPause"].exists)
        capture("landscape-fullscreen-video")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        app.buttons["videos.orientation"].tap()
        let portrait = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.frame.width < self.app.frame.height
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [portrait], timeout: 10), .completed)
        XCTAssertEqual(app.buttons["videos.mainPlayPause"].label, "再生")
        XCUIDevice.shared.orientation = .landscapeLeft
        let physical = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.frame.width > self.app.frame.height
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [physical], timeout: 10), .completed)
        assertLandscapeControlsStayInsideVideo()
        XCTAssertFalse(app.staticTexts["DNSのしくみ"].isHittable)
        app.buttons["videos.close"].tap()
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.buttons["videos.play.dns.mp4"].waitForExistence(timeout: 10))
    }

    func testFreePreviewLimitCannotBeBypassed() {
        app.buttons["videos.skip.30"].tap()
        XCTAssertTrue(app.buttons["videos.premiumPlan"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["videos.mainPlayPause"].isEnabled)
        app.buttons["videos.replayFreePart"].tap()
        let resumed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.buttons["videos.mainPlayPause"].isEnabled
                && self.app.buttons["videos.mainPlayPause"].label == "一時停止"
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [resumed], timeout: 20), .completed)
    }

    func testLandscapeControlsWithLargeText() {
        app.buttons["videos.mainPlayPause"].tap()
        app.buttons["videos.orientation"].tap()
        let rotated = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.frame.width > self.app.frame.height
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [rotated], timeout: 10), .completed)
        assertLandscapeControlsStayInsideVideo()
        capture("landscape-large-text-controls")
        app.buttons["videos.close"].tap()
        XCUIDevice.shared.orientation = .portrait
    }
}
