import XCTest

final class LearningVideoEndUITests: XCTestCase {
    // Copy a short local video into the app's tmp directory before running.
    // Progress and analytics stay isolated from the normal app account.
    private let app = XCUIApplication(bundleIdentifier: "Swift-Beginners-app.it")

    override func setUp() {
        continueAfterFailure = false
        executionTimeAllowance = 120
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-LearningVideoPreview", "-VideoEndQA", "-VideoQAAccount", UUID().uuidString]
        app.launch()
        XCTAssertTrue(app.buttons["videos.topic.dns"].waitForExistence(timeout: 30))
        app.buttons["videos.topic.dns"].tap()
        app.buttons[name.contains("Short") ? "videos.play.dns_short1.mp4" : "videos.play.dns.mp4"].tap()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func assertShortPosition(_ position: Int) {
        let counter = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "\(position) / ")).firstMatch
        XCTAssertTrue(counter.waitForExistence(timeout: 10))
    }

    func testEndOverlayKeepsPlayerOpenAndSwitchesLesson() {
        XCTAssertTrue(app.buttons["videos.mainPlayPause"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["videos.endSuggestion.dhcp_nat.mp4"].exists)
        XCTAssertTrue(app.buttons["videos.endSuggestion.dhcp_nat.mp4"].waitForExistence(timeout: 25))
        XCTAssertTrue(app.staticTexts["次の動画"].exists)
        XCTAssertTrue(app.staticTexts["おすすめ"].exists)
        XCTAssertTrue(app.buttons["videos.close"].exists)
        XCTAssertFalse(app.buttons["videos.toggleSearch"].exists)
        capture("end-suggestions-portrait")

        app.buttons["videos.hideEndSuggestions"].tap()
        XCTAssertFalse(app.buttons["videos.endSuggestion.dhcp_nat.mp4"].exists)
        XCTAssertTrue(app.buttons["videos.showEndSuggestions"].exists)
        app.buttons["videos.showEndSuggestions"].tap()
        XCTAssertTrue(app.buttons["videos.endSuggestion.dhcp_nat.mp4"].exists)
        app.buttons["videos.endSuggestion.dhcp_nat.mp4"].tap()
        XCTAssertTrue(app.staticTexts["DHCP・NAT"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["videos.close"].exists)
        XCTAssertFalse(app.buttons["videos.toggleSearch"].exists)
        capture("recommended-lesson-in-same-player")
    }

    func testLandscapeEndReplayAndReturnToTopic() {
        XCTAssertTrue(app.buttons["videos.orientation"].waitForExistence(timeout: 15))
        app.buttons["videos.orientation"].tap()
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["videos.endSuggestion.dhcp_nat.mp4"].waitForExistence(timeout: 25))
        let size = XCUIScreen.main.screenshot().image.size
        XCTAssertGreaterThan(size.width, size.height)
        XCTAssertTrue(app.buttons["videos.endSuggestion.subnet.mp4"].isHittable)
        capture("end-suggestions-landscape")
        app.buttons["videos.replayEnded"].tap()
        XCTAssertFalse(app.buttons["videos.endSuggestion.dhcp_nat.mp4"].exists)
        XCTAssertTrue(app.buttons["videos.endSuggestion.dhcp_nat.mp4"].waitForExistence(timeout: 25))
        capture("end-suggestions-after-replay")
        app.buttons["videos.close"].tap()
        XCUIDevice.shared.orientation = .portrait
        let main = app.buttons["videos.play.dns.mp4"]
        XCTAssertTrue(main.waitForExistence(timeout: 10))
        XCTAssertTrue(main.label.contains("視聴済み"))
        app.navigationBars.buttons["動画で学ぶ"].tap()
        let dns = app.buttons["videos.topic.dns"]
        XCTAssertTrue(dns.waitForExistence(timeout: 10))
        XCTAssertTrue((dns.value as? String)?.hasSuffix("視聴済み") == true)
        capture("library-completed-main")
    }

    func testShortEndNextRecommendationAndPagerStayInSync() {
        XCTAssertTrue(app.buttons["videos.shortPlayPause"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["videos.endSuggestion.dns_short2.mp4"].exists)
        XCTAssertTrue(app.buttons["videos.endSuggestion.dns_short2.mp4"].waitForExistence(timeout: 25))
        XCTAssertTrue(app.buttons["videos.endSuggestion.dhcp_nat_short1.mp4"].isHittable)
        XCTAssertTrue(app.staticTexts["次の動画"].exists)
        XCTAssertTrue(app.staticTexts["おすすめ"].exists)
        capture("short-end-next-and-recommendation")

        app.buttons["videos.endSuggestion.dns_short2.mp4"].tap()
        assertShortPosition(2)
        XCTAssertTrue(app.buttons["videos.endSuggestion.dns_short3.mp4"].waitForExistence(timeout: 25))
        app.buttons["videos.endSuggestion.dhcp_nat_short1.mp4"].tap()
        assertShortPosition(13)
        XCTAssertTrue(app.buttons["videos.endSuggestion.dhcp_nat_short2.mp4"].waitForExistence(timeout: 25))
        capture("short-recommendation-selected-in-same-player")

        app.buttons["videos.hideEndSuggestions"].tap()
        XCTAssertTrue(app.buttons["videos.showEndSuggestions"].exists)
        app.buttons["videos.showEndSuggestions"].tap()
        XCTAssertTrue(app.buttons["videos.endSuggestion.dhcp_nat_short2.mp4"].isHittable)
        app.buttons["videos.replayEnded"].tap()
        XCTAssertFalse(app.buttons["videos.endSuggestion.dhcp_nat_short2.mp4"].exists)
        XCTAssertTrue(app.buttons["videos.endSuggestion.dhcp_nat_short2.mp4"].waitForExistence(timeout: 25))
        app.buttons["videos.hideEndSuggestions"].tap()
        let surface = app.descendants(matching: .any).matching(identifier: "videos.shortSurface").firstMatch
        surface.swipeUp()
        assertShortPosition(14)
        XCTAssertTrue(app.buttons["videos.close"].exists)
        app.buttons["videos.close"].tap()
        XCTAssertTrue(app.buttons["videos.play.dns_short1.mp4"].waitForExistence(timeout: 10))
        app.buttons["videos.play.dns_short1.mp4"].tap()
        assertShortPosition(1)
        XCTAssertTrue(app.buttons["videos.endSuggestion.dns_short2.mp4"].waitForExistence(timeout: 25))
        capture("short-end-returning-to-completed-short")
    }

    func testShortEndLargeTextKeepsRecommendationsScrollable() {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.buttons["videos.topic.dns"].waitForExistence(timeout: 30))
        app.buttons["videos.topic.dns"].tap()
        let short = app.buttons["videos.play.dns_short1.mp4"]
        for _ in 0..<4 where !short.isHittable { app.swipeUp() }
        XCTAssertTrue(short.isHittable)
        short.tap()
        let next = app.buttons["videos.endSuggestion.dns_short2.mp4"]
        XCTAssertTrue(next.waitForExistence(timeout: 25))
        let recommendation = app.buttons["videos.endSuggestion.dhcp_nat_short1.mp4"]
        for _ in 0..<6 where !recommendation.isHittable { app.swipeUp() }
        XCTAssertTrue(recommendation.isHittable)
        capture("short-end-large-text-recommendation")
        recommendation.tap()
        assertShortPosition(13)
    }
}
