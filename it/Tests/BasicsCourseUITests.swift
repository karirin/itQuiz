import XCTest

/// 「基礎から学ぶ」が有効な内部テスト版で実行する。
final class BasicsCourseUITests: XCTestCase {
    func testSelectAreaAndOpenLesson() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "Swift-Beginners-app.it")
#if targetEnvironment(simulator)
        app.launchArguments = ["-BasicsCoursePreview"]
#endif
        app.launch()
        func capture(_ name: String) {
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = name
            screenshot.lifetime = .keepAlways
            add(screenshot)
        }
        func item(_ label: String) -> XCUIElement {
            app.webViews.firstMatch.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
        }
        func tap(_ label: String) {
            let button = item(label)
            XCTAssertTrue(button.waitForExistence(timeout: 10), label)
            XCTAssertTrue(button.isHittable, label)
            button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        func checkMap(_ title: String, _ name: String) {
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5), title)
            XCTAssertTrue(item(name).waitForExistence(timeout: 5), name)
            XCTAssertFalse(item(title).exists)
            for label in ["エリア一覧", "練習バトル", "メニュー", "前のレッスン", "次のレッスン"] {
                XCTAssertFalse(app.webViews.firstMatch.buttons[label].exists, label)
            }
        }
        func backToAreas() {
            let back = app.navigationBars.buttons["basics.backToAreas"]
            XCTAssertTrue(back.waitForExistence(timeout: 5))
            back.tap()
            XCTAssertTrue(item("エリア一覧").waitForExistence(timeout: 5))
            XCTAssertFalse(back.exists)
        }
        if !app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "ネットワークとクラウド")).firstMatch.waitForExistence(timeout: 4) {
            let menu = app.buttons["home.h1.menu"]
            XCTAssertTrue(menu.waitForExistence(timeout: 20))
            let basics = app.buttons["home.h1.menu.basics"]
            for _ in 0..<2 {
                if app.buttons["購入を復元"].exists && app.buttons["戻る"].isHittable {
                    app.buttons["戻る"].tap()
                }
                if !basics.exists { menu.tap() }
                if basics.waitForExistence(timeout: 3) { break }
            }
            XCTAssertTrue(basics.isHittable)
            basics.tap()
        }
        capture("areas")
        tap("ネットワークとクラウド")
        checkMap("ネットワークとクラウド", "森の小道")
        tap("アクセスポイント")
        XCTAssertTrue(item("レッスン 1の完了後に解放").waitForExistence(timeout: 5))
        capture("forest")
        backToAreas()
        tap("プログラムの仕組み")
        checkMap("プログラムの仕組み", "魔法の図書館")
        capture("library")
        backToAreas()
        tap("コンピュータの仕組み")
        checkMap("コンピュータの仕組み", "赤い風車の丘")
        capture("lessons")
        let firstComplete = item("レッスン 1　完了").exists
        if !item("レッスン 2を").exists {
            tap("コンピュータの基本機能")
        }
        let nextAction = firstComplete ? "レッスン 2を" : "レッスン 1の完了後に解放"
        XCTAssertTrue(item(nextAction).waitForExistence(timeout: 5))
        tap("身近なサイバー攻撃を知ろう")
        let launch = app.webViews.firstMatch.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "レッスン 1を")
        ).firstMatch
        XCTAssertTrue(launch.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(launch.frame.width, min(app.webViews.firstMatch.frame.width, 500) - 24)
        let homeTab = app.buttons["mainTab.home"]
        let hasMainTabs = homeTab.exists
        let mapHeight = app.webViews.firstMatch.frame.height
        launch.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).tap()
        if item("問題を解く").waitForExistence(timeout: 2) { tap("問題を解く") }
        XCTAssertTrue(item("クラウドスライム").waitForExistence(timeout: 5))
        XCTAssertTrue(item("偽サイト").exists)
        XCTAssertTrue(item("1 / 6").exists)
        XCTAssertFalse(item("試してみる").exists)
        XCTAssertFalse(homeTab.exists)
        XCTAssertFalse(app.navigationBars["コンピュータの仕組み"].exists)
        if hasMainTabs {
            XCTAssertGreaterThan(app.webViews.firstMatch.frame.height, mapHeight + 50)
        }
        capture("battle")
        tap("メニュー")
        tap("レッスン選択に戻る")
        checkMap("コンピュータの仕組み", "赤い風車の丘")
        if hasMainTabs { XCTAssertTrue(homeTab.waitForExistence(timeout: 5)) }
        capture("resume")
        backToAreas()
    }
}
