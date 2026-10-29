import XCTest

/// Scripts/test-swipe-back.sh builds these against the production gesture modifier.
final class SwipeBackGestureUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication(bundleIdentifier: "jp.itquiz.SwipeBackFixture")
        app.launch()
    }

    private func edgeSwipe(to x: CGFloat = 0.8, y: CGFloat = 0.4) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: y))
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)))
    }

    func testNestedPushAndRepeatedReturns() {
        app.buttons["Push"].tap()
        XCTAssertTrue(app.staticTexts["detail.1"].waitForExistence(timeout: 3))
        app.buttons["Next"].tap()
        XCTAssertTrue(app.staticTexts["detail.2"].waitForExistence(timeout: 3))
        edgeSwipe()
        XCTAssertTrue(app.staticTexts["detail.1"].waitForExistence(timeout: 3))
        edgeSwipe()
        XCTAssertTrue(app.staticTexts["home"].waitForExistence(timeout: 3))
        app.buttons["Push"].tap()
        edgeSwipe()
        XCTAssertTrue(app.staticTexts["home"].waitForExistence(timeout: 3))
    }

    func testModalAndNestedNavigationOnlyReturnOneScreen() {
        app.buttons["Modal"].tap()
        XCTAssertTrue(app.staticTexts["modal.root"].waitForExistence(timeout: 3))
        app.buttons["Modal next"].tap()
        XCTAssertTrue(app.staticTexts["detail.10"].waitForExistence(timeout: 3))
        edgeSwipe()
        XCTAssertTrue(app.staticTexts["modal.root"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["home"].isHittable)
        edgeSwipe()
        XCTAssertTrue(app.staticTexts["home"].waitForExistence(timeout: 3))
    }

    func testDisabledGestureAndCustomExitConfirmation() {
        app.buttons["Guarded"].tap()
        edgeSwipe()
        XCTAssertEqual(app.staticTexts["requests"].label, "Exit requests: 0")
        app.buttons["Enable"].tap()
        edgeSwipe()
        XCTAssertTrue(app.buttons["Confirm exit"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.staticTexts["requests"].label, "Exit requests: 1")
        XCTAssertTrue(app.staticTexts["guarded"].exists)
        app.buttons["Confirm exit"].tap()
        XCTAssertTrue(app.staticTexts["home"].waitForExistence(timeout: 3))
    }

    func testSharedHeaderDoesNotRunTheExitTwice() {
        app.buttons["Header only"].tap()
        edgeSwipe(y: 0.7)
        XCTAssertEqual(app.staticTexts["header.requests"].label, "Header requests: 1")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["home"].waitForExistence(timeout: 3))
    }

    func testScrollingAndShortEdgeSwipeDoNotNavigate() {
        app.buttons["Push"].tap()
        XCTAssertTrue(app.staticTexts["detail.1"].waitForExistence(timeout: 3))
        let horizontal = app.scrollViews["horizontal"]
        horizontal.swipeLeft()
        horizontal.swipeRight()
        app.scrollViews["vertical"].swipeUp()
        XCTAssertTrue(app.staticTexts["detail.1"].exists)
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: 0.4))
        edge.press(forDuration: 0.1,
                   thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.4)),
                   withVelocity: XCUIGestureVelocity(rawValue: 50), thenHoldForDuration: 0.4)
        XCTAssertTrue(app.staticTexts["detail.1"].exists)
        edgeSwipe()
        XCTAssertTrue(app.staticTexts["home"].waitForExistence(timeout: 3))
    }
}
