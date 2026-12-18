import XCTest

final class LearningVideoMultiExamUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "Swift-Beginners-app.it")
    override func setUp() {
        continueAfterFailure = false
        executionTimeAllowance = 150
        XCUIDevice.shared.orientation = .portrait
    }
    private func launch(_ exam: String) {
        app.launchArguments = ["-LearningVideoPreview", "-VideoQAAccount", UUID().uuidString,
                               "-VideoQAExam", exam]
        app.launch()
        XCTAssertTrue(app.buttons["videos.toggleSearch"].waitForExistence(timeout: 30))
    }
    private func capture(_ name: String) {
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = name; image.lifetime = .keepAlways; add(image)
    }
    private func awaitProgress(short: Bool) {
        let elapsed = app.staticTexts[short ? "videos.shortElapsed" : "videos.mainElapsed"]
        let advanced = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard elapsed.exists else { return false }
            let value = elapsed.label
            if short { return (Int(value.replacingOccurrences(of: "秒", with: "")) ?? 0) >= 2 }
            let parts = value.split(separator: ":").compactMap { Int($0) }
            return parts.count == 2 && parts[0] * 60 + parts[1] >= 2
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [advanced], timeout: 40), .completed)
        XCTAssertFalse(app.buttons["videos.retryPlayback"].exists)
    }
    private func exercise(exam: String, topic: String, main: String, count: Int) {
        launch(exam)
        let row = app.buttons["videos.topic." + topic]
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        XCTAssertEqual(app.descendants(matching: .any)["videos.topicsHeading"].value as? String, "\(count)テーマ")
        capture(exam + "-library")
        row.tap()
        let mainButton = app.buttons["videos.play." + main]
        XCTAssertTrue(mainButton.waitForExistence(timeout: 10))
        mainButton.tap()
        awaitProgress(short: false)
        capture(exam + "-main-playing")
        app.buttons["videos.close"].tap()
        let short = app.buttons["videos.play." + topic + "_short1.mp4"]
        XCTAssertTrue(short.waitForExistence(timeout: 10))
        for _ in 0..<3 { if short.isHittable { break }; app.swipeUp() }
        short.tap()
        awaitProgress(short: true)
        capture(exam + "-short-playing")
        // Use the real public short's end to verify the existing question route.
        let position = app.sliders["videos.shortPosition"]
        if !position.exists { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap() }
        XCTAssertTrue(position.waitForExistence(timeout: 8))
        position.adjust(toNormalizedSliderPosition: 1)
        let practice = app.buttons["videos.startPractice"]
        XCTAssertTrue(practice.waitForExistence(timeout: 12))
        capture(exam + "-end-recommendations")
        practice.tap()
        let question = app.descendants(matching: .any).matching(identifier: "review.question").firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        let correctChoice = app.buttons.matching(NSPredicate(format: "label CONTAINS %@",
            exam == "basicInfo" ? "-42" : "ドメイン名と IP アドレス")).firstMatch
        XCTAssertTrue(correctChoice.waitForExistence(timeout: 10))
        capture(exam + "-practice")
        correctChoice.tap()
        let reviewVideo = app.buttons["videoPractice.reviewVideo"]
        XCTAssertTrue(reviewVideo.waitForExistence(timeout: 10))
        capture(exam + "-practice-explanation")
        app.terminate()
    }
    func testITPassportMainShortAndPractice() {
        exercise(exam: "itPassport", topic: "dns", main: "dns_r20261211.mp4", count: 72)
    }
    func testFundamentalMainShortAndPractice() {
        exercise(exam: "basicInfo", topic: "fe_complement", main: "fe_complement.mp4", count: 69)
    }

    func testTopicPracticeRecordsFullRoundAndReturnsWithoutWatching() {
        launch("itPassport")
        let dns = app.buttons["videos.topic.dns"]
        XCTAssertTrue(dns.waitForExistence(timeout: 30))
        dns.tap()
        let title = app.navigationBars["DNSのしくみ"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        let watched = app.descendants(matching: .any)["videos.topicWatched"]
        let accuracy = app.descendants(matching: .any)["videos.topicAccuracy"]
        let practice = app.buttons["videos.topicPractice"]
        let main = app.buttons["videos.play.dns_r20261211.mp4"]
        let short = app.buttons["videos.play.dns_short1.mp4"]
        XCTAssertTrue(main.waitForExistence(timeout: 10))
        XCTAssertTrue(practice.isHittable)
        XCTAssertFalse(app.staticTexts["関連動画"].exists)
        XCTAssertEqual(watched.value as? String, "4本中0本")
        XCTAssertEqual(accuracy.value as? String, "未挑戦")
        XCTAssertLessThanOrEqual(watched.frame.maxX, accuracy.frame.minX)
        XCTAssertLessThan(max(watched.frame.maxY, accuracy.frame.maxY), practice.frame.minY)
        XCTAssertLessThan(practice.frame.maxY, main.frame.minY)
        XCTAssertLessThan(main.frame.maxY, short.frame.minY)
        capture("topic-practice-first-visit")
        practice.tap()
        let question = app.descendants(matching: .any)["review.questionProgress"]
        let next = app.buttons["review.explanation.continue"]
        for number in 1...5 {
            XCTAssertTrue(question.waitForExistence(timeout: 10))
            XCTAssertEqual(question.value as? String, "全5問中\(number)問目")
            app.buttons["review.dontKnow"].tap()
            XCTAssertTrue(next.waitForExistence(timeout: 10))
            next.tap()
        }
        let back = app.buttons["テーマの動画に戻る"]
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        back.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertEqual(accuracy.value as? String, "0%、5問中0問正解")
        XCTAssertEqual(watched.value as? String, "4本中0本")
        capture("topic-practice-completed")
        practice.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        app.buttons["閉じる"].tap()
        XCTAssertTrue(practice.waitForExistence(timeout: 10))
        XCTAssertEqual(accuracy.value as? String, "0%、5問中0問正解")
    }
    func testAppliedQualificationListsAndPlaysLesson() {
        launch("appliedInfo")
        let row = app.buttons["videos.topic.ap_amdahl"]
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["videos.exam.appliedInfo"].isSelected)
        XCTAssertEqual(app.descendants(matching: .any)["videos.topicsHeading"].value as? String, "58テーマ")
        capture("ap-library")
        row.tap()
        let play = app.buttons["videos.play.ap_amdahl.mp4"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["videos.topicPractice"].label, "確認問題を1問解く")
        play.tap()
        awaitProgress(short: false)
        capture("ap-main-playing")
        app.buttons["videos.close"].tap()
        let practice = app.buttons["videos.topicPractice"]
        XCTAssertTrue(practice.waitForExistence(timeout: 10))
        practice.tap()
        XCTAssertTrue(app.descendants(matching: .any)["review.question"].waitForExistence(timeout: 10))
        capture("ap-practice")
    }

    // ITストラテジスト(試作4テーマ)。manifest-st.json の配信後、または ITQuestSTVideoManifestURL で差し替えて実行する
    func testStrategistQualificationListsAndPlaysLesson() {
        launch("strategy")
        let row = app.buttons["videos.topic.st_governance"]
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["videos.exam.strategy"].isSelected)
        XCTAssertEqual(app.descendants(matching: .any)["videos.topicsHeading"].value as? String, "4テーマ")
        capture("st-library")
        row.tap()
        let play = app.buttons["videos.play.st_governance.mp4"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["videos.topicPractice"].label, "確認問題を1問解く")
        play.tap()
        awaitProgress(short: false)
        capture("st-main-playing")
        app.buttons["videos.close"].tap()
        let practice = app.buttons["videos.topicPractice"]
        XCTAssertTrue(practice.waitForExistence(timeout: 10))
        practice.tap()
        XCTAssertTrue(app.descendants(matching: .any)["review.question"].waitForExistence(timeout: 10))
        capture("st-practice")
    }

    func testUnsupportedQualificationOpensITPassport() {
        app.launchArguments = ["-LearningVideoPreview", "-VideoQAAccount", UUID().uuidString,
                               "-learningVideo.qualification", "embedded"]
        app.launch()
        XCTAssertTrue(app.buttons["videos.topic.dns"].waitForExistence(timeout: 30))
        assertExamTabs(basicInfoSelected: false)
        XCTAssertEqual(app.descendants(matching: .any)["videos.topicsHeading"].value as? String, "72テーマ")
        XCTAssertFalse(app.buttons["videos.retryCatalog"].exists)
    }

    private func assertExamTabs(basicInfoSelected: Bool) {
        let passport = app.buttons["videos.exam.itPassport"]
        let basic = app.buttons["videos.exam.basicInfo"]
        XCTAssertTrue(passport.isHittable && basic.isHittable)
        XCTAssertEqual(passport.isSelected, !basicInfoSelected)
        XCTAssertEqual(basic.isSelected, basicInfoSelected)
        XCTAssertLessThan(passport.frame.midX, basic.frame.midX)
        XCTAssertEqual(passport.frame.width, basic.frame.width, accuracy: 1)
        XCTAssertFalse(app.textFields["videos.search"].exists)
        let categories = app.buttons["videos.categories"]
        XCTAssertTrue(categories.waitForExistence(timeout: 15))
        XCTAssertLessThanOrEqual(max(passport.frame.maxY, basic.frame.maxY), categories.frame.minY)
    }
    func testSwipingLibrarySwitchesExamsAndKeepsVerticalScrolling() {
        launch("itPassport")
        let library = app.scrollViews["videos.libraryScroll"]
        let dns = app.buttons["videos.topic.dns"]
        let complement = app.buttons["videos.topic.fe_complement"]
        XCTAssertTrue(dns.waitForExistence(timeout: 30))
        library.swipeRight()
        assertExamTabs(basicInfoSelected: false)

        let originalY = dns.frame.minY
        library.swipeUp()
        XCTAssertTrue(app.buttons["videos.exam.itPassport"].isSelected)
        if dns.exists { XCTAssertLessThan(dns.frame.minY, originalY) }

        library.swipeLeft()
        XCTAssertTrue(complement.waitForExistence(timeout: 30))
        assertExamTabs(basicInfoSelected: true)
        XCTAssertFalse(dns.exists)
        XCTAssertTrue(complement.isHittable)
        capture("swipe-to-fundamental")

        app.buttons["videos.toggleSearch"].tap()
        let search = app.textFields["videos.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("XYZ")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND label == %@", "videos.topicsHeading", "0テーマ"
        )).firstMatch.waitForExistence(timeout: 5))
        library.swipeRight()
        XCTAssertTrue(dns.waitForExistence(timeout: 30))
        assertExamTabs(basicInfoSelected: false)
        XCTAssertFalse(complement.exists)
        capture("swipe-back-to-itpassport")
        dns.tap()
        XCTAssertTrue(app.navigationBars["DNSのしくみ"].waitForExistence(timeout: 10))
    }

    func testSwitchingExamsReplacesCatalog() {
        launch("itPassport")
        XCTAssertTrue(app.buttons["videos.topic.dns"].waitForExistence(timeout: 30))
        assertExamTabs(basicInfoSelected: false)
        app.buttons["videos.categories"].tap()
        XCTAssertTrue(app.buttons["videos.category.テクノロジ系"].waitForExistence(timeout: 5))
        app.buttons["videos.category.テクノロジ系"].tap()
        app.buttons["videos.exam.basicInfo"].tap()
        XCTAssertTrue(app.buttons["videos.topic.fe_complement"].waitForExistence(timeout: 30))
        assertExamTabs(basicInfoSelected: true)
        XCTAssertFalse(app.buttons["videos.topic.dns"].exists)
        XCTAssertEqual(app.descendants(matching: .any)["videos.topicsHeading"].value as? String, "69テーマ")
        capture("switch-to-fundamental")
        app.buttons["videos.toggleSearch"].tap()
        let search = app.textFields["videos.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("XYZ")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND label == %@", "videos.topicsHeading", "0テーマ"
        )).firstMatch.waitForExistence(timeout: 5))
        app.buttons["videos.exam.itPassport"].tap()
        XCTAssertTrue(app.buttons["videos.topic.dns"].waitForExistence(timeout: 30))
        assertExamTabs(basicInfoSelected: false)
        XCTAssertFalse(app.buttons["videos.topic.fe_complement"].exists)
        XCTAssertEqual(app.descendants(matching: .any)["videos.topicsHeading"].value as? String, "72テーマ")
        capture("switch-back-to-itpassport")
        app.buttons["videos.exam.appliedInfo"].tap()
        XCTAssertTrue(app.buttons["videos.topic.ap_amdahl"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["videos.topic.dns"].exists)
        XCTAssertTrue(app.buttons["videos.exam.appliedInfo"].isSelected)
    }
    func testVideoTabSurvivesRelaunchWithDifferentLearningTab() {
        launch("itPassport")
        app.buttons["videos.exam.basicInfo"].tap()
        XCTAssertTrue(app.buttons["videos.topic.fe_complement"].waitForExistence(timeout: 30))
        app.terminate()
        app.launchArguments = ["-LearningVideoPreview", "-learning.qualification", "itPassport"]
        app.launch()
        XCTAssertTrue(app.buttons["videos.exam.basicInfo"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["videos.exam.basicInfo"].isSelected)
    }

    func testWeaknessEntryUsesSavedVideoTab() {
        app.launchArguments = ["-WeaknessCoursePreview", "-ReviewHomeScenario", "allClear",
                               "-learning.qualification", "itPassport", "-learningVideo.qualification", "basicInfo"]
        app.launch()
        let entry = app.buttons["reviewHome.videos"]
        XCTAssertTrue(entry.waitForExistence(timeout: 20))
        for _ in 0..<6 { if entry.isHittable { break }; app.swipeUp() }
        entry.tap()
        XCTAssertTrue(app.buttons["videos.toggleSearch"].waitForExistence(timeout: 15))
        assertExamTabs(basicInfoSelected: true)
        XCTAssertTrue(app.buttons["videos.topic.fe_complement"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["videos.topic.dns"].exists)
        capture("weakness-entry-fundamental")
        app.buttons["videos.closeLibrary"].tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
    }

}
