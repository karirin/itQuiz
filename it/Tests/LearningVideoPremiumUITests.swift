import XCTest

final class LearningVideoPremiumUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "Swift-Beginners-app.it")

    override func setUp() {
        continueAfterFailure = false
        executionTimeAllowance = 100
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-LearningVideoPreview", "-VideoQAAccount", UUID().uuidString]
        app.launch()
        XCTAssertTrue(app.buttons["videos.topic.dns"].waitForExistence(timeout: 30))
        app.buttons["videos.topic.dns"].tap()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func waitForControls() {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.buttons["videos.premiumPlan"].exists
                || (self.app.sliders["videos.mainPosition"].exists
                    && self.app.sliders["videos.mainPosition"].isEnabled)
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 25), .completed)
    }

    private func reachPreviewEnd(naturally: Bool = false) {
        if naturally {
            XCTAssertTrue(app.buttons["videos.premiumPlan"].waitForExistence(timeout: 45))
            return
        }
        waitForControls()
        let scrubber = app.sliders["videos.mainPosition"]
        XCTAssertTrue(scrubber.waitForExistence(timeout: 5))
        scrubber.adjust(toNormalizedSliderPosition: 1)
        XCTAssertTrue(app.buttons["videos.premiumPlan"].waitForExistence(timeout: 12))
    }

    func testFreeShortAndLockedContinuation() {
        let first = app.buttons["videos.play.dns_short1.mp4"]
        if !first.isHittable { app.swipeUp() }
        first.tap()
        let advances = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            (Int(self.app.staticTexts["videos.shortElapsed"].label.replacingOccurrences(of: "秒", with: "")) ?? 0) > 0
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [advances], timeout: 25), .completed)
        XCTAssertFalse(app.buttons["videos.premiumPlan"].exists)
        capture("short-one-free")
        app.buttons["videos.nextShort"].tap()
        XCTAssertTrue(app.buttons["videos.premiumPlan"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND label CONTAINS %@", "videos.shortSurface", "URLの裏で何が起きてる？")).firstMatch.exists)
        capture("short-two-premium")
        app.buttons["videos.nextShort"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND label CONTAINS %@", "videos.shortSurface", "この問題わかる？")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["videos.premiumPlan"].exists)
        capture("short-three-premium")
    }

    func testTopicPremiumShortsOpenPlanDirectly() {
        app.terminate()
        app.launchArguments += ["-debug.premiumPlanOverride", "NO"]
        app.launch()
        XCTAssertTrue(app.buttons["videos.topic.dns"].waitForExistence(timeout: 30))
        app.buttons["videos.topic.dns"].tap()

        for number in [2, 3] {
            let card = app.buttons["videos.play.dns_short\(number).mp4"]
            if !card.isHittable { app.swipeUp() }
            XCTAssertTrue(card.waitForExistence(timeout: 10))
            XCTAssertFalse(card.label.contains("会員限定"))
            XCTAssertTrue(card.label.contains("プレミアムプラン"))
            capture("topic-premium-short-\(number)-crown")
            card.tap()
            XCTAssertTrue(app.staticTexts["すべての動画を最後まで視聴"].waitForExistence(timeout: 10))
            XCTAssertFalse(app.buttons["videos.premiumPlan"].exists)
            XCTAssertFalse(app.buttons["videos.shortPlayPause"].exists)
            capture("topic-premium-short-\(number)-direct-plan")
            app.buttons["戻る"].tap()
            XCTAssertTrue(card.waitForExistence(timeout: 10))
        }

        let first = app.buttons["videos.play.dns_short1.mp4"]
        first.tap()
        XCTAssertTrue(app.buttons["videos.shortPlayPause"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["すべての動画を最後まで視聴"].exists)
    }

    func testMainFreePreviewReplayAndProgress() {
        app.buttons["videos.play.dns.mp4"].tap()
        reachPreviewEnd(naturally: true)
        XCTAssertEqual(app.staticTexts["videos.premiumContinuation"].label,
                       "この先では、DNSサーバへの問い合わせの流れを詳しく解説します。")
        capture("main-preview-premium-gate")
        let replay = app.buttons["videos.replayFreePart"]
        XCTAssertTrue(replay.isHittable)
        replay.tap()
        XCTAssertFalse(app.buttons["videos.premiumPlan"].exists)
        waitForControls()
        capture("main-free-preview-replay")
        reachPreviewEnd()
        app.buttons["videos.close"].tap()
        let main = app.buttons["videos.play.dns.mp4"]
        XCTAssertTrue(main.waitForExistence(timeout: 10))
        XCTAssertTrue(main.label.contains("続きから再生"))
        XCTAssertFalse(main.label.contains("視聴済み"))
        main.tap()
        XCTAssertTrue(app.buttons["videos.premiumPlan"].waitForExistence(timeout: 10))
        capture("main-free-preview-resume-gate")
    }

    func testLandscapeGateOpensExistingPlan() {
        app.buttons["videos.play.dns.mp4"].tap()
        waitForControls()
        app.buttons["videos.orientation"].tap()
        XCUIDevice.shared.orientation = .landscapeLeft
        reachPreviewEnd()
        capture("main-landscape-premium-gate")
        XCTAssertTrue(app.staticTexts["videos.premiumContinuation"].isHittable)
        XCTAssertTrue(app.buttons["videos.replayFreePart"].isHittable)
        XCTAssertFalse(app.sliders["videos.mainPosition"].exists)
        XCTAssertFalse(app.buttons["videos.mainPlayPause"].exists)
        XCTAssertEqual(app.buttons.matching(identifier: "videos.orientation").count, 1)
        app.buttons["videos.premiumPlan"].tap()
        XCTAssertTrue(app.staticTexts["すべての動画を最後まで視聴"].waitForExistence(timeout: 10))
        capture("video-premium-plan")
        app.buttons["戻る"].tap()
        XCTAssertTrue(app.buttons["videos.premiumPlan"].waitForExistence(timeout: 10))
        app.buttons["videos.orientation"].tap()
        XCTAssertTrue(app.buttons["videos.close"].waitForExistence(timeout: 10))
        app.buttons["videos.close"].tap()
        XCTAssertTrue(app.buttons["videos.play.dns.mp4"].waitForExistence(timeout: 10))
    }

    func testMainPreviewFadeAndReplay() {
        app.buttons["videos.play.dns.mp4"].tap()
        waitForControls()
        let playing = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.buttons["videos.mainPlayPause"].label == "一時停止"
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [playing], timeout: 15), .completed)
        app.buttons["videos.mainPlayPause"].tap()
        let scrubber = app.sliders["videos.mainPosition"]
        scrubber.adjust(toNormalizedSliderPosition: 0.96)
        capture("main-preview-fading")
        XCTAssertFalse(app.buttons["videos.premiumPlan"].exists)
        app.buttons["videos.mainPlayPause"].tap()
        XCTAssertTrue(app.buttons["videos.premiumPlan"].waitForExistence(timeout: 12))
        capture("main-preview-faded-gate")
        app.buttons["videos.replayFreePart"].tap()
        waitForControls()
        XCTAssertFalse(app.buttons["videos.premiumPlan"].exists)
        capture("main-preview-fade-cleared")
    }

    func testMainGateLargeTextKeepsActionsReachable() {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.buttons["videos.topic.dns"].waitForExistence(timeout: 30))
        app.buttons["videos.topic.dns"].tap()
        app.buttons["videos.play.dns.mp4"].tap()
        reachPreviewEnd()
        let continuation = app.staticTexts["videos.premiumContinuation"]
        XCTAssertTrue(continuation.exists)
        capture("main-preview-gate-large-text")
        let plan = app.buttons["videos.premiumPlan"]
        for _ in 0..<5 where !plan.isHittable { app.swipeUp() }
        XCTAssertTrue(plan.isHittable)
        plan.tap()
        XCTAssertTrue(app.staticTexts["すべての動画を最後まで視聴"].waitForExistence(timeout: 10))
    }
}
