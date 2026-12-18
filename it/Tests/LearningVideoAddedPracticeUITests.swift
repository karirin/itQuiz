import XCTest

final class LearningVideoAddedPracticeUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "Swift-Beginners-app.it")
    override func setUp() {
        continueAfterFailure = false
        executionTimeAllowance = 120
        XCUIDevice.shared.orientation = .portrait
    }
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    private struct Item: Decodable {
        let question: String
        let choices: [String]
        let correctAnswerIndex: Int
    }

    private func exercise(exam: String, topic: String, search: String, correct: String) {
        app.launchArguments = ["-LearningVideoPreview", "-VideoQAAccount", UUID().uuidString,
                               "-VideoQAExam", exam]
        app.launch()
        XCTAssertTrue(app.buttons["videos.toggleSearch"].waitForExistence(timeout: 30))
        app.buttons["videos.toggleSearch"].tap()
        let field = app.textFields["videos.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        field.tap(); field.typeText(search)
        let row = app.buttons["videos.topic." + topic]
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        row.tap()
        let short = app.buttons["videos.play." + topic + "_short1.mp4"]
        XCTAssertTrue(short.waitForExistence(timeout: 10))
        for _ in 0..<4 { if short.isHittable { break }; app.swipeUp() }
        short.tap()
        let elapsed = app.staticTexts["videos.shortElapsed"]
        let advanced = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            elapsed.exists && (Int(elapsed.label.replacingOccurrences(of: "秒", with: "")) ?? 0) >= 1
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [advanced], timeout: 35), .completed)
        let position = app.sliders["videos.shortPosition"]
        if !position.exists { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap() }
        XCTAssertTrue(position.waitForExistence(timeout: 8))
        position.adjust(toNormalizedSliderPosition: 1)
        let practice = app.buttons["videos.startPractice"]
        XCTAssertTrue(practice.waitForExistence(timeout: 15))
        capture(topic + "-practice-entry")
        practice.tap()
        guard let url = Bundle(for: Self.self).url(forResource: "LearningVideoPracticeBank", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let bank = try? JSONDecoder().decode([String: [[Item]]].self, from: data),
              let groups = bank[topic] else {
            XCTFail("Missing practice questions for \(topic)")
            return
        }
        let byPrompt = Dictionary(uniqueKeysWithValues: groups.flatMap { $0 }.map {
            ($0.question, $0.choices[$0.correctAnswerIndex])
        })
        let progress = app.descendants(matching: .any).matching(identifier: "review.questionProgress").firstMatch
        let card = app.descendants(matching: .any).matching(identifier: "review.question").firstMatch
        var seen = Set<String>()
        for index in 1...5 {
            XCTAssertTrue(progress.waitForExistence(timeout: 10))
            XCTAssertEqual(progress.value as? String, "全5問中\(index)問目")
            XCTAssertTrue(card.waitForExistence(timeout: 10))
            guard let prompt = card.value as? String, !prompt.isEmpty else {
                XCTFail("Missing question text")
                return
            }
            XCTAssertTrue(seen.insert(prompt).inserted)
            // Only the original script question is outside the generated resource.
            let choice = app.buttons[byPrompt[prompt] ?? correct]
            XCTAssertTrue(choice.waitForExistence(timeout: 10))
            if index == 1 { capture(topic + "-question") }
            choice.tap()
            XCTAssertTrue(app.buttons["videoPractice.reviewVideo"].waitForExistence(timeout: 10))
            if index == 1 { capture(topic + "-explanation") }
            let next = app.buttons["quiz.explanation.continue"]
            XCTAssertTrue(next.waitForExistence(timeout: 10))
            next.tap()
        }
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "全問正解")).firstMatch.waitForExistence(timeout: 10))
        capture(topic + "-result")
        app.buttons["もう5問解く"].tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 10))
        XCTAssertEqual(progress.value as? String, "全5問中1問目")
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        XCTAssertFalse(seen.contains(card.value as? String ?? ""))
        app.terminate()
    }
    func test_internal() {
        exercise(exam: "itPassport", topic: "internal", search: "内部統制・ITガバナンス",
                 correct: "内部統制")
    }
    func test_fe_mm1() {
        exercise(exam: "basicInfo", topic: "fe_mm1", search: "待ち行列（M/M/1）",
                 correct: "32分")
    }
    func test_fe_uml() {
        exercise(exam: "basicInfo", topic: "fe_uml", search: "UMLのクラス図・シーケンス図",
                 correct: "コンポジション")
    }
    func test_fe_coverage() {
        exercise(exam: "basicInfo", topic: "fe_coverage", search: "ホワイトボックステストと網羅率",
                 correct: "x＝1 と x＝0")
    }
    func test_fe_lp() {
        exercise(exam: "basicInfo", topic: "fe_lp", search: "線形計画法",
                 correct: "10万円")
    }
    func test_fe_eoq() {
        exercise(exam: "basicInfo", topic: "fe_eoq", search: "経済的発注量と在庫管理",
                 correct: "400個")
    }
    func test_fe_radix() {
        exercise(exam: "basicInfo", topic: "fe_radix", search: "基数変換（2・8・16進）",
                 correct: "2F")
    }
    func test_fe_critical() {
        exercise(exam: "basicInfo", topic: "fe_critical", search: "クリティカルパス",
                 correct: "10日")
    }
    func test_fe_authn() {
        exercise(exam: "basicInfo", topic: "fe_authn", search: "認証方式と多要素認証",
                 correct: "パスワードとチャレンジから計算したハッシュ値")
    }
    func test_fe_interrupt() {
        exercise(exam: "basicInfo", topic: "fe_interrupt", search: "割込みとOS",
                 correct: "プログラム割込み")
    }
    func test_fe_testtech() {
        exercise(exam: "basicInfo", topic: "fe_testtech", search: "同値分割と限界値分析",
                 correct: "0, 1, 100, 101")
    }
}
