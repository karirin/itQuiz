import XCTest

final class VideoFeatureNoticeUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "Swift-Beginners-app.it")

    override func setUp() {
        continueAfterFailure = false
        executionTimeAllowance = 90
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-VideoFeatureNoticePreview"]
    }

    private func launch(extra: [String] = []) {
        app.launchArguments = ["-VideoFeatureNoticePreview"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["videoNotice.target"].waitForExistence(timeout: 25))
        XCTAssertTrue(app.staticTexts["videoNotice.title"].exists)
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func checkAlignment(name: String) {
        let target = app.buttons["videoNotice.target"].frame
        let card = app.descendants(matching: .any).matching(identifier: "videoNotice.card").firstMatch
        XCTAssertTrue(card.exists)
        // 登録済みの検証端末の画面幅に対応する安全な上端。アプリ側は固定値を使わない。
        let expectedSafeTops: [CGFloat: CGFloat] = [375: 20, 390: 47, 440: 62]
        if let safeTop = expectedSafeTops[app.frame.width] {
            print("VIDEO_NOTICE_CARD \(name) frame=\(card.frame) safeTop=\(safeTop)")
            XCTAssertGreaterThanOrEqual(card.frame.minY, safeTop, "カードがステータスバーや切り欠きに重ならないこと")
            if name == "accessibility" {
                XCTAssertLessThanOrEqual(card.frame.minY, safeTop + 16, "セーフエリアを二重に加算して表示領域を狭めないこと")
            }
        } else {
            XCTFail("検証端末の安全な上端を追加してください")
        }
        capture(name + "-spotlight")
        let later = app.buttons["videoNotice.later"]
        for _ in 0..<6 {
            if later.isHittable { break }
            app.scrollViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(later.isHittable)
        later.tap()
        let video = app.buttons["home.mode.動画で学ぶ"]
        XCTAssertTrue(video.waitForExistence(timeout: 5))
        let actual = video.frame
        let dx = target.minX - actual.minX, dy = target.minY - actual.minY
        print("VIDEO_NOTICE_ALIGNMENT \(name) screen=\(app.frame.size) target=\(target) video=\(actual) delta=(\(dx),\(dy))")
        XCTAssertEqual(target.minX, actual.minX, accuracy: 1, "横位置がずれている")
        XCTAssertEqual(target.minY, actual.minY, accuracy: 1, "縦位置がずれている")
        XCTAssertEqual(target.width, actual.width, accuracy: 1)
        XCTAssertEqual(target.height, actual.height, accuracy: 1)
        XCTAssertFalse(app.buttons["videoNotice.target"].exists)
        capture(name + "-home")
    }

    func testAlignmentAndLater() {
        launch()
        checkAlignment(name: "standard")
    }

    func testDarkAlignment() {
        launch(extra: ["-VideoNoticeQADark"])
        checkAlignment(name: "dark")
    }

    func testAccessibilityTextAlignmentAndDismissal() {
        launch(extra: ["-VideoNoticeQALargeText"])
        XCTAssertGreaterThan(app.staticTexts["videoNotice.title"].frame.height, 40, "文字サイズが実際に拡大されていること")
        checkAlignment(name: "accessibility")
    }

    func testBothVideoEntrancesOpenLibrary() {
        for identifier in ["videoNotice.open", "videoNotice.target"] {
            launch()
            let entrance = app.buttons[identifier]
            XCTAssertTrue(entrance.isHittable)
            entrance.tap()
            XCTAssertTrue(app.buttons["videos.toggleSearch"].waitForExistence(timeout: 15))
            capture(identifier + "-library")
            app.terminate()
        }
    }
}
