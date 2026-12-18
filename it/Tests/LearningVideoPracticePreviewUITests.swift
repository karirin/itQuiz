import XCTest

final class LearningVideoPracticePreviewUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "Swift-Beginners-app.it")

    override func setUp() {
        continueAfterFailure = false
        executionTimeAllowance = 150
        app.launchArguments = ["-LearningVideoPracticePreview"]
        app.launch()
        XCTAssertTrue(app.buttons["videoPractice.start"].waitForExistence(timeout: 25))
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func answer(_ title: String) {
        let choice = app.buttons[title]
        XCTAssertTrue(choice.waitForExistence(timeout: 10))
        choice.tap()
        XCTAssertTrue(continueButton.waitForExistence(timeout: 10))
    }

    private var continueButton: XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier IN %@",
            ["quiz.explanation.continue", "review.explanation.continue"])).firstMatch
    }

    func testDNSResultAndWrongOnlyRetry() {
        capture("video-practice-end")
        app.buttons["videoPractice.start"].tap()
        XCTAssertTrue(app.buttons["DNS"].waitForExistence(timeout: 10))
        capture("video-practice-question")
        answer("DNS")
        capture("video-practice-explanation")
        app.buttons["動画で見直す"].tap()
        XCTAssertTrue(app.buttons["問題の解説に戻る"].waitForExistence(timeout: 10))
        app.buttons["問題の解説に戻る"].tap()
        continueButton.tap()
        answer("DHCP")
        continueButton.tap()
        answer("画面の解像度")
        continueButton.tap()
        XCTAssertTrue(app.staticTexts["不正解の問題を見直す"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["不正解、1問"].exists)
        capture("video-practice-result-two-of-three")
        app.buttons["正解、2問"].tap()
        XCTAssertTrue(app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "example.comのようなドメイン名から"))
            .firstMatch.waitForExistence(timeout: 10))
        app.buttons["すべて、3問"].tap()
        app.buttons["不正解の1問を解き直す"].tap()
        answer("DNSサーバの設定")
        continueButton.tap()
        XCTAssertTrue(app.staticTexts["全問正解"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["正解、3問"].exists)
        capture("video-practice-result-perfect")
    }

    func testUnknownAndPauseResume() {
        app.buttons["videoPractice.start"].tap()
        app.buttons["わからない・解説を見る"].tap()
        XCTAssertTrue(continueButton.waitForExistence(timeout: 10))
        capture("video-practice-unknown")
        continueButton.tap()
        app.buttons["設定"].tap()
        app.buttons["あとで続ける"].tap()
        XCTAssertTrue(app.buttons["videoPractice.start"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["videoPractice.start"].label, "続きから解く")
        app.buttons["videoPractice.start"].tap()
        XCTAssertTrue(app.buttons["DHCP"].waitForExistence(timeout: 10))
        capture("video-practice-resumed-second-question")
    }

    func testRealPlayerEndOpensDNSPracticeAndReviewReturnsToExplanation() {
        openDNSVideo(short: false)
        XCTAssertTrue(app.buttons["videos.startPractice"].waitForExistence(timeout: 30))
        capture("dns-real-player-end-practice-button")
        app.buttons["videos.startPractice"].tap()
        let progress = app.descendants(matching: .any).matching(identifier: "review.questionProgress").firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 10))
        XCTAssertEqual(progress.value as? String, "全5問中1問目")
        app.buttons["review.dontKnow"].tap()
        app.buttons["動画で見直す"].tap()
        XCTAssertTrue(app.buttons["videos.close"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["videos.replayEnded"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons.matching(identifier: "videos.startPractice")
            .allElementsBoundByIndex.filter(\.isHittable).isEmpty)
        let close = app.buttons.matching(identifier: "videos.close").allElementsBoundByIndex.first(where: \.isHittable)
        XCTAssertNotNil(close)
        close?.tap()
        XCTAssertTrue(continueButton.waitForExistence(timeout: 10))
        continueButton.tap()
        for i in 2...5 {
            XCTAssertTrue(progress.waitForExistence(timeout: 10))
            XCTAssertEqual(progress.value as? String, "全5問中\(i)問目")
            app.buttons["review.dontKnow"].tap()
            XCTAssertTrue(continueButton.waitForExistence(timeout: 10))
            continueButton.tap()
        }
        XCTAssertTrue(app.buttons["不正解の5問を解き直す"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["不正解の問題を見直す"].waitForExistence(timeout: 10))
        capture("dns-real-player-practice-result")
        app.buttons["テーマの動画に戻る"].tap()
        XCTAssertTrue(mainClip.waitForExistence(timeout: 10))
    }

    func testDNSShortEndAlsoOffersPractice() {
        openDNSVideo(short: true)
        XCTAssertTrue(app.buttons["videos.startPractice"].waitForExistence(timeout: 30))
        capture("dns-short-end-practice-button")
        app.buttons["videos.startPractice"].tap()
        let progress = app.descendants(matching: .any).matching(identifier: "review.questionProgress").firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 10))
        XCTAssertEqual(progress.value as? String, "全5問中1問目")
        let close = app.buttons.matching(NSPredicate(format: "label == %@", "閉じる"))
            .allElementsBoundByIndex.first(where: \.isHittable)
        XCTAssertNotNil(close)
        close?.tap()
        XCTAssertTrue(app.buttons["videos.startPractice"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["videos.close"].exists)
    }

    private var mainClip: XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier IN %@",
            ["videos.play.dns.mp4", "videos.play.dns_r20261211.mp4"])).firstMatch
    }

    private func openDNSVideo(short: Bool) {
        app.terminate()
        app.launchArguments = ["-LearningVideoPreview", "-VideoEndQA", "-VideoQAAccount", UUID().uuidString]
        app.launch()
        XCTAssertTrue(app.buttons["videos.topic.dns"].waitForExistence(timeout: 30))
        app.buttons["videos.topic.dns"].tap()
        let play = short ? app.buttons["videos.play.dns_short1.mp4"] : mainClip
        for _ in 0..<3 where !play.isHittable { app.swipeUp() }
        XCTAssertTrue(play.isHittable)
        play.tap()
    }
}
