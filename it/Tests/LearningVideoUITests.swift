import XCTest

final class WeaknessLearningVideoUITests: XCTestCase {
    func testVideoEntryOpensLibraryAndReturnsAcrossRecoveryStates() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "Swift-Beginners-app.it")
        for scenario in ["firstRun", "reviewDue", "allClear"] {
            app.launchArguments = ["-WeaknessCoursePreview", "-ReviewHomeScenario", scenario]
            app.launch()
            let entry = app.buttons["reviewHome.videos"]
            XCTAssertTrue(entry.waitForExistence(timeout: 15), scenario)
            for _ in 0..<6 {
                if entry.isHittable { break }
                app.swipeUp()
            }
            XCTAssertTrue(entry.isHittable, scenario)
            let before = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            before.name = "weakness-video-entry-" + scenario
            before.lifetime = .keepAlways
            add(before)
            entry.tap()
            XCTAssertTrue(app.buttons["videos.toggleSearch"].waitForExistence(timeout: 15), scenario)
            app.buttons["videos.closeLibrary"].tap()
            XCTAssertTrue(entry.waitForExistence(timeout: 10), scenario)
            XCTAssertFalse(app.buttons["videos.toggleSearch"].exists, scenario)
            app.terminate()
        }
    }
}

final class LearningVideoUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "Swift-Beginners-app.it")

    override func setUp() {
        continueAfterFailure = false
        executionTimeAllowance = 90
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-LearningVideoPreview", "-VideoQAAccount", UUID().uuidString]
        app.launch()
        // Release-source snapshots omit the Debug-only direct-entry route.
        // Exercise the real home entry when that route is unavailable.
        let homeEntry = app.buttons["home.mode.動画で学ぶ"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            homeEntry.exists || self.app.buttons["videos.toggleSearch"].exists
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 30), .completed)
        if homeEntry.exists { homeEntry.tap() }
        XCTAssertTrue(app.buttons["videos.toggleSearch"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["videos.topic.dns"].waitForExistence(timeout: 30))
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func assertShortTitle(_ title: String) {
        let surface = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND label CONTAINS %@", "videos.shortSurface", title)).firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 10))
    }

    private func showControls() {
        // The inline player stays centered when the device is in landscape.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
    }

    private func reveal(_ element: XCUIElement, scrollingUp: Bool = true) {
        for _ in 0..<4 {
            if element.exists && element.isHittable { return }
            if scrollingUp { app.swipeUp() } else { app.swipeDown() }
        }
        XCTAssertTrue(element.exists && element.isHittable)
    }

    private func waitForControls() {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.buttons["videos.mainPlayPause"].exists
                && self.app.buttons["videos.mainPlayPause"].isEnabled
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 25), .completed)
    }

    func testAll26AdditionalThemesAreSearchable() throws {
        XCTAssertEqual(app.descendants(matching: .any)["videos.topicsHeading"].value as? String, "72テーマ")
        capture("72-themes-library")
        let additions = [
            ("finance", "財務諸表"), ("privacy", "個人情報保護法"), ("labor", "労働関連"),
            ("crm_scm", "CRM"), ("dx", "DX"), ("mix4p", "マーケティング"),
            ("arrow", "アローダイアグラム"), ("incident", "インシデント"),
            ("internal", "内部統制"), ("fp", "ファンクションポイント"),
            ("logic", "論理演算"), ("firewall", "ファイアウォール"), ("auth", "認証"),
            ("cloud", "クラウド"), ("er", "正規化"), ("isms", "ISMS"),
            ("bsc", "バランススコアカード"), ("rfp", "調達"), ("fintech", "フィンテック"),
            ("pmbok", "PMBOK"), ("facility", "ファシリティ"), ("iot", "IoT"),
            ("ml", "機械学習"), ("soceng", "ソーシャルエンジニアリング"),
            ("pseudo", "擬似言語"), ("sheet", "表計算")
        ]
        app.buttons["videos.toggleSearch"].tap()
        let search = app.textFields["videos.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        for (id, keyword) in additions {
            search.tap()
            search.typeText(keyword + "\n")
            let topic = app.buttons["videos.topic." + id]
            XCTAssertTrue(topic.waitForExistence(timeout: 5), id)
            if ["finance", "arrow", "sheet"].contains(id) {
                capture("additional-" + id + "-search")
                topic.tap()
                let main = app.buttons["videos.play." + id + "_r20261211.mp4"]
                XCTAssertTrue(main.waitForExistence(timeout: 5))
                reveal(app.buttons["videos.play." + id + "_short1.mp4"])
                XCTAssertTrue(app.buttons["videos.play." + id + "_short2.mp4"].exists)
                XCTAssertTrue(app.buttons["videos.play." + id + "_short3.mp4"].exists)
                capture("additional-" + id + "-main-and-shorts")
                if id == "sheet" {
                    app.buttons["videos.play.sheet_short1.mp4"].tap()
                    let advances = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                        (Int(self.app.staticTexts["videos.shortElapsed"].label.replacingOccurrences(of: "秒", with: "")) ?? 0) > 0
                    }, object: app)
                    XCTAssertEqual(XCTWaiter.wait(for: [advances], timeout: 25), .completed)
                    capture("additional-sheet-short-one-playing")
                    app.buttons["videos.nextShort"].tap()
                    XCTAssertTrue(app.buttons["videos.premiumPlan"].waitForExistence(timeout: 10))
                    capture("additional-sheet-short-two-premium")
                    app.buttons["videos.close"].tap()
                }
                app.navigationBars.buttons["動画で学ぶ"].tap()
            }
            app.buttons["検索をクリア"].tap()
        }
    }

    func testAdditionalMainPreviewStopsAtPremiumGate() {
        app.buttons["videos.toggleSearch"].tap()
        let search = app.textFields["videos.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("表計算\n")
        app.buttons["videos.topic.sheet"].tap()
        let main = app.buttons["videos.play.sheet_r20261211.mp4"]
        XCTAssertTrue(main.waitForExistence(timeout: 10))
        main.tap()
        waitForControls()
        capture("additional-sheet-main-preview-playing")
        XCTAssertTrue(app.buttons["videos.premiumPlan"].waitForExistence(timeout: 40))
        XCTAssertTrue(app.buttons["videos.replayFreePart"].exists)
        capture("additional-sheet-main-premium-gate")
        app.buttons["videos.close"].tap()
        XCTAssertTrue(main.waitForExistence(timeout: 10))
        XCTAssertTrue(main.label.contains("続きから再生"))
        XCTAssertFalse(main.label.contains("視聴済み"))
    }

    func test55ThemesAcrossThreeFields() {
        XCTAssertEqual(app.descendants(matching: .any)["videos.topicsHeading"].value as? String, "72テーマ")
        let first = app.buttons["videos.topic.dns"]
        let second = app.buttons["videos.topic.raid"]
        XCTAssertEqual(first.frame.minY, second.frame.minY, accuracy: 1)
        XCTAssertLessThan(first.frame.maxX, second.frame.minX)
        XCTAssertFalse(first.label.contains("ショート"))
        XCTAssertFalse(app.buttons["videos.resume"].exists)
        capture("72-themes-technology")
        app.buttons["videos.categories"].tap()
        let strategyCategory = app.buttons["videos.category.ストラテジ系"]
        XCTAssertTrue(strategyCategory.waitForExistence(timeout: 5))
        strategyCategory.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND label == %@", "videos.topicsHeading", "15テーマ"
        )).firstMatch.waitForExistence(timeout: 10))
        let strategy = app.buttons["videos.topic.breakeven"]
        reveal(strategy)
        capture("strategy-15-themes")
        strategy.tap()
        let main = app.buttons["videos.play.breakeven_r20261211.mp4"]
        XCTAssertTrue(main.waitForExistence(timeout: 10))
        capture("strategy-main-and-three-shorts")
        main.tap()
        waitForControls()
        capture("strategy-main-playing")
        app.buttons["videos.close"].tap()
        app.navigationBars.buttons["動画で学ぶ"].tap()
        app.buttons["videos.categories"].tap()
        let management = app.buttons["videos.category.マネジメント系"]
        XCTAssertTrue(management.waitForExistence(timeout: 10))
        management.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND label == %@", "videos.topicsHeading", "11テーマ"
        )).firstMatch.waitForExistence(timeout: 10))
        capture("management-11-themes")
        let wbs = app.buttons["videos.topic.wbs"]
        reveal(wbs)
        wbs.tap()
        let short = app.buttons["videos.play.wbs_short1.mp4"]
        reveal(short)
        capture("management-main-and-three-shorts")
        short.tap()
        let advances = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            (Int(self.app.staticTexts["videos.shortElapsed"].label.replacingOccurrences(of: "秒", with: "")) ?? 0) > 0
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [advances], timeout: 25), .completed)
        let size = XCUIScreen.main.screenshot().image.size
        XCTAssertGreaterThan(size.height, size.width)
        capture("management-short-portrait-fullscreen")
        app.buttons["videos.close"].tap()
    }

    func testMainFullscreenLandscapeAndResume() {
        capture("catalog")
        // A previous manual run may already have completed DNS on this account.
        let topic = app.buttons["videos.topic.binary"]
        let play = app.buttons["videos.play.binary_r20261211.mp4"]
        reveal(topic)
        topic.tap()
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        reveal(play)
        play.tap()
        // The first HTTP request can include TLS setup and progressive MP4 indexing.
        waitForControls()
        app.buttons["videos.mainPlayPause"].tap()
        app.sliders["videos.mainPosition"].adjust(toNormalizedSliderPosition: 0.25)
        capture("main-inline")
        waitForControls()
        app.buttons["videos.orientation"].tap()
        XCUIDevice.shared.orientation = .landscapeLeft
        let landscape = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let size = XCUIScreen.main.screenshot().image.size
            return size.width > size.height
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [landscape], timeout: 10), .completed)
        waitForControls()
        XCTAssertTrue(app.staticTexts["videos.mainElapsed"].exists)
        capture("main-landscape-fullscreen")
        waitForControls()
        app.buttons["videos.orientation"].tap()
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.buttons["videos.close"].waitForExistence(timeout: 10))
        app.buttons["videos.close"].tap()
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        XCTAssertTrue(play.label.contains("続きから再生"))
        play.tap()
        waitForControls()
        XCTAssertTrue(app.staticTexts["videos.mainElapsed"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["videos.mainElapsed"].label.contains("0:00"))
        capture("main-resumed")
        app.buttons["videos.close"].tap()
        app.navigationBars.buttons["動画で学ぶ"].tap()
        let resume = app.buttons["videos.resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        XCTAssertTrue(resume.label.contains("2進数"))
        reveal(topic)
        XCTAssertTrue((topic.value as? String)?.hasSuffix("視聴中") == true)
        let initial = resume.frame
        XCTAssertGreaterThan(initial.midY, app.frame.height * 0.75)
        let scroll = app.scrollViews["videos.libraryScroll"]
        let originalTopicY = topic.frame.minY
        scroll.swipeUp()
        if topic.exists { XCTAssertLessThan(topic.frame.minY, originalTopicY) }
        XCTAssertTrue(resume.isHittable)
        XCTAssertEqual(initial.minY, resume.frame.minY, accuracy: 1)
        app.buttons["videos.toggleSearch"].tap()
        XCTAssertTrue(app.textFields["videos.search"].waitForExistence(timeout: 5))
        XCTAssertFalse(resume.exists)
        app.buttons["videos.toggleSearch"].tap()
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        capture("library-with-resume")
        resume.tap()
        XCTAssertTrue(app.buttons["videos.close"].waitForExistence(timeout: 10))
        app.buttons["videos.close"].tap()
    }

    func testShortPlaybackAndVerticalSwipe() {
        app.buttons["videos.topic.dns"].tap()
        let firstShort = app.buttons["videos.play.dns_short1.mp4"]
        reveal(firstShort)
        capture("topic-overlay-dns")
        firstShort.tap()
        assertShortTitle("DNSって何？")
        let shortPlaying = app.buttons["videos.shortPlayPause"]
        XCTAssertTrue(shortPlaying.waitForExistence(timeout: 15))
        let advances = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            (Int(self.app.staticTexts["videos.shortElapsed"].label.replacingOccurrences(of: "秒", with: "")) ?? 0) > 0
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [advances], timeout: 20), .completed)
        capture("short-first")
        // Swipe outside the seek bar and playback controls.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.7))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.25)))
        assertShortTitle("URLの裏で何が起きてる？")
        XCTAssertTrue(app.staticTexts["2 / 165"].waitForExistence(timeout: 10))
        capture("short-swiped-second")
        let next = app.buttons.matching(identifier: "videos.nextShort").allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertNotNil(next)
        next?.tap()
        XCTAssertTrue(app.staticTexts["3 / 165"].waitForExistence(timeout: 10))
        assertShortTitle("この問題わかる？")
        app.buttons["videos.close"].tap()
    }

    func testLibrarySearchAndSelectedShortEntry() {
        capture("library-without-introduction")
        XCTAssertFalse(app.staticTexts["見てわかる、ITのしくみ"].exists)
        XCTAssertFalse(app.staticTexts["ショートでひとつ学ぶ"].exists)
        XCTAssertFalse(app.buttons["videos.allShorts"].exists)
        app.buttons["videos.toggleSearch"].tap()
        let search = app.textFields["videos.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("RAID\n")
        reveal(app.buttons["videos.topic.raid"])
        XCTAssertTrue(app.buttons["videos.topic.raid"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["videos.topic.dns"].exists)
        capture("library-search")
        app.buttons["検索をクリア"].tap()
        XCTAssertTrue(app.buttons["videos.topic.dns"].waitForExistence(timeout: 5))
        app.buttons["videos.categories"].tap()
        XCTAssertTrue(app.buttons["videos.category.テクノロジ系"].waitForExistence(timeout: 5))
        app.buttons["videos.category.テクノロジ系"].tap()
        XCTAssertTrue(app.buttons["videos.topic.raid"].exists)
        app.buttons["videos.topic.raid"].tap()
        let selectedShort = app.buttons["videos.play.raid_short1.mp4"]
        reveal(selectedShort)
        selectedShort.tap()
        assertShortTitle("RAIDって何？")
        XCTAssertTrue(app.staticTexts["4 / 165"].waitForExistence(timeout: 10))
        capture("selected-theme-short")
        app.buttons["videos.close"].tap()
        XCTAssertTrue(selectedShort.waitForExistence(timeout: 10))
        app.navigationBars.buttons["動画で学ぶ"].tap()
        let raid = app.buttons["videos.topic.raid"]
        XCTAssertTrue(raid.waitForExistence(timeout: 10))
        XCTAssertTrue((raid.value as? String)?.hasSuffix("未視聴") == true)
    }
}
