import XCTest

final class DungeonIntroductionUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "Swift-Beginners-app.it")

    override func setUp() {
        continueAfterFailure = false
        executionTimeAllowance = 90
        XCUIDevice.shared.orientation = .portrait
    }

    private func launch(_ extra: [String] = []) {
        app.launchArguments = ["-DungeonIntroductionPreview"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["dungeon.preview.open"].waitForExistence(timeout: 20))
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testFirstVisitOnlyAndPersistsAfterRelaunch() {
        launch(["-DungeonIntroductionQAReset"])
        let open = app.buttons["dungeon.preview.open"]
        open.tap()
        let start = app.buttons["dungeon.introduction.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertTrue(start.isHittable)
        XCTAssertTrue(app.staticTexts["ダンジョンの進め方"].exists)
        XCTAssertTrue(app.staticTexts["戦闘1回につきスタミナを10使います"].exists)
        capture("ITクエスト・ダンジョンの初回説明")
        start.tap()
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        open.tap()
        XCTAssertFalse(start.waitForExistence(timeout: 2))
        app.terminate()
        launch()
        app.buttons["dungeon.preview.open"].tap()
        XCTAssertFalse(start.waitForExistence(timeout: 2))
        capture("ITクエスト・再起動後は案内を繰り返さない")
    }

    func testPreviousGuideSeenDoesNotShowReplacement() {
        launch(["-DungeonIntroductionQAReset", "-DungeonIntroductionQALegacySeen"])
        app.buttons["dungeon.preview.open"].tap()
        XCTAssertFalse(app.buttons["dungeon.introduction.start"].waitForExistence(timeout: 2))
    }

    // Run this case with the simulator content_size set to accessibility-extra-extra-extra-large.
    // Restore the previous simulator setting after the case completes.
    func testLargeTextKeepsStartAccessible() {
        launch(["-DungeonIntroductionQAReset", "-DungeonIntroductionQALargeText"])
        app.buttons["dungeon.preview.open"].tap()
        let start = app.buttons["dungeon.introduction.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertTrue(start.isHittable)
        XCTAssertGreaterThan(app.staticTexts["ダンジョンの進め方"].frame.height, 40,
                             "文字サイズが実際に拡大されていること")
        capture("ITクエスト・大きな文字でも開始ボタンを表示")
        start.tap()
        XCTAssertTrue(app.buttons["dungeon.preview.open"].waitForExistence(timeout: 5))
    }
}
