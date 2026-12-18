import XCTest

/// Runs against the signed-in development iPhone, using its existing premium override.
/// Unlike preview UI tests, this exercises real Firebase video authorization and media.
final class LearningVideoDeveloperUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "Swift-Beginners-app.it")

    func testRegisteredDeveloperPlaysPremiumShortsAndMain() {
        continueAfterFailure = false
        executionTimeAllowance = 180
        app.launchArguments = []
        app.launch()
        let home = app.buttons["home.mode.動画で学ぶ"]
        XCTAssertTrue(home.waitForExistence(timeout: 40), app.debugDescription)
        home.tap()
        let topic = app.buttons["videos.topic.dns"]
        XCTAssertTrue(topic.waitForExistence(timeout: 30))
        topic.tap()
        let second = app.buttons["videos.play.dns_short2.mp4"]
        if !second.isHittable { app.swipeUp() }
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        second.tap()
        assertShortAdvances("developer-short-two")
        app.buttons["videos.nextShort"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND label CONTAINS %@", "videos.shortSurface", "この問題わかる？")).firstMatch.waitForExistence(timeout: 10))
        assertShortAdvances("developer-short-three")
        app.buttons["videos.close"].tap()
        let main = app.buttons["videos.play.dns.mp4"]
        if !main.isHittable { app.swipeDown() }
        main.tap()
        let playing = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let button = self.app.buttons["videos.mainPlayPause"]
            return button.exists && ["Pause", "一時停止"].contains(button.label)
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [playing], timeout: 25), .completed, app.debugDescription)
        let elapsed = app.staticTexts["videos.mainElapsed"]
        let initial = elapsed.label
        let advancing = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            elapsed.exists && elapsed.label != initial
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [advancing], timeout: 10), .completed)
        XCTAssertFalse(app.buttons["videos.premiumPlan"].exists)
        capture("developer-main")
        app.buttons["videos.close"].tap()
        if app.buttons["videos.closeLibrary"].exists { app.buttons["videos.closeLibrary"].tap() }
    }

    private func assertShortAdvances(_ name: String) {
        let elapsed = app.staticTexts["videos.shortElapsed"]
        let playing = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            elapsed.exists && (Int(elapsed.label.replacingOccurrences(of: "秒", with: "")) ?? 0) >= 2
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [playing], timeout: 30), .completed, app.debugDescription)
        XCTAssertFalse(app.buttons["videos.premiumPlan"].exists)
        XCTAssertFalse(app.staticTexts["会員情報を確認できませんでした。通信状況を確認して再試行してください。"].exists)
        capture(name)
    }

    private func capture(_ name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
