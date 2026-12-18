import XCTest

final class LearningVideoAutoplayUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "Swift-Beginners-app.it")

    override func setUp() {
        continueAfterFailure = false
        executionTimeAllowance = 120
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-LearningVideoPreview", "-VideoQAAccount", UUID().uuidString]
        app.launch()
        XCTAssertTrue(app.buttons["videos.topic.dns"].waitForExistence(timeout: 30))
        app.buttons["videos.topic.dns"].tap()
    }

    private func controls() {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.buttons["videos.premiumPlan"].exists
                || (self.app.sliders["videos.mainPosition"].exists
                    && self.app.sliders["videos.mainPosition"].isEnabled)
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 25), .completed)
    }

    private func capture(_ name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private var displayedPosition: String {
        let rawValue = String(describing: app.sliders["videos.mainPosition"].value ?? "")
        let value = rawValue.isEmpty ? app.staticTexts["videos.mainElapsed"].label : rawValue
        XCTAssertFalse(value.isEmpty, "The visible timeline must expose its playback position")
        return value
    }

    func testMainAutoplayThenPremiumPlan() {
        app.buttons["videos.play.dns.mp4"].tap()
        controls()
        let elapsed = displayedPosition
        Thread.sleep(forTimeInterval: 2)
        controls()
        XCTAssertNotEqual(displayedPosition, elapsed,
                          "A single card tap must start playback without pressing play again")
        capture("main-autoplay")

        let plan = app.buttons["videos.premiumPlan"]
        for _ in 0..<4 {
            if plan.exists { break }
            controls()
            if plan.exists { break }
            let skip = app.buttons["videos.skip.10"]
            if skip.exists { skip.tap() }
        }
        XCTAssertTrue(plan.waitForExistence(timeout: 25))
        XCTAssertTrue(app.staticTexts["続きはプレミアムプランで"].exists)
        XCTAssertTrue(plan.isHittable)
        capture("premium-at-free-part-end")
        plan.tap()
        XCTAssertTrue(app.staticTexts["すべての動画を最後まで視聴"].waitForExistence(timeout: 10))
        capture("premium-plan-opened")
    }

    func testFreeShortAutoplayAndManualPause() {
        let first = app.buttons["videos.play.dns_short1.mp4"]
        if !first.isHittable { app.swipeUp() }
        let openedAt = Date()
        first.tap()
        let elapsed = app.staticTexts["videos.shortElapsed"]
        let advancing = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            elapsed.exists && (Int(elapsed.label.replacingOccurrences(of: "秒", with: "")) ?? 0) > 0
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [advancing], timeout: 8), .completed)
        let startup = Date().timeIntervalSince(openedAt)
        print("SHORT_STARTUP tap_to_elapsed_seconds=\(startup)")
        let pause = app.buttons["videos.shortPlayPause"]
        XCTAssertEqual(pause.label, "一時停止")
        pause.tap()
        XCTAssertEqual(pause.label, "再生")
        let stoppedAt = elapsed.label
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(elapsed.label, stoppedAt)
        capture("short-autoplay-then-manual-pause")
    }

    func testPauseSurvivesFullscreen() {
        app.buttons["videos.play.dns.mp4"].tap()
        controls()
        let pause = app.buttons["videos.mainPlayPause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 15))
        XCTAssertTrue(["一時停止", "Pause"].contains(pause.label), "The main video must already be playing")
        pause.tap()
        controls()
        let pausedAt = displayedPosition
        app.buttons["videos.orientation"].tap()
        XCUIDevice.shared.orientation = .landscapeLeft
        controls()
        XCTAssertTrue(app.buttons["videos.orientation"].waitForExistence(timeout: 10))
        app.buttons["videos.orientation"].tap()
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 2)
        controls()
        XCTAssertEqual(displayedPosition, pausedAt)
        capture("pause-preserved-after-fullscreen")
    }
}
