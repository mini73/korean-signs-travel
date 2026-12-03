import XCTest

final class HomeBackgroundTests: XCTestCase {
    @MainActor
    func testHomeSummariesAndBottomVoiceCredit() throws {
        let app = XCUIApplication()
        app.launchEnvironment["KST_UI_TEST_STORAGE_ID"] = UUID().uuidString
        app.launchEnvironment["KST_UI_TEST_BUNDLED_CONTENT"] = "1"
        app.launch()
        XCTAssertTrue(app.buttons["home.background"].waitForExistence(timeout:15))
        XCTAssertFalse(app.buttons["nav.learn"].exists)
        XCTAssertTrue(app.staticTexts["home.learning.new"].waitForExistence(timeout:10))
        XCTAssertTrue(app.staticTexts["home.quiz.empty"].exists)
        capture(app,"Home-status-summary")
        app.buttons["tab.learn"].tap(); app.buttons["learning.start"].tap()
        XCTAssertTrue(app.otherElements["learning.card"].waitForExistence(timeout:5))
        XCTAssertFalse(app.otherElements["learning.card"].staticTexts["learning.audioCredit"].exists)
        let credit=app.staticTexts["learning.audioCredit"]
        // Hittable alone can be true for text behind the translucent tab bar.
        for _ in 0..<6 { if credit.isHittable && credit.frame.maxY < app.buttons["tab.learn"].frame.minY {break}; app.swipeUp() }
        XCTAssertTrue(credit.isHittable)
        XCTAssertLessThan(credit.frame.maxY,app.buttons["tab.learn"].frame.minY)
        XCTAssertEqual(credit.frame.midX,app.frame.midX,accuracy:4)
        capture(app,"Learn-bottom-credit")
    }

    @MainActor
    func testBundledQuizPhotoHeightForTwoAndFourChoices() throws {
        continueAfterFailure = false
        for count in ["2", "4"] {
            let app = XCUIApplication()
            app.launchEnvironment["KST_UI_TEST_STORAGE_ID"] = UUID().uuidString
            app.launchEnvironment["KST_UI_TEST_BUNDLED_CONTENT"] = "1"
            app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
            app.launch()
            XCTAssertTrue(app.buttons["tab.quiz"].waitForExistence(timeout:15))
            app.buttons["tab.quiz"].tap(); app.buttons["quiz.openSettings"].tap()
            app.segmentedControls.buttons[count].tap(); app.buttons["quiz.start"].tap()
            let photos = app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@", "quiz.option."))
            XCTAssertTrue(photos.firstMatch.waitForExistence(timeout:10))
            XCTAssertLessThanOrEqual(photos.firstMatch.frame.height,181)
            capture(app,"Real-photo-choices-" + count)
            let height = photos.firstMatch.frame.height
            app.descendants(matching: .any)["quiz.focus"].tap()
            XCTAssertEqual(photos.firstMatch.frame.height, height, accuracy: 1)
            capture(app,"Real-photo-choices-focus-off-" + count)
        }
    }

    @MainActor
    func testHomeTabsAndLearnHasNoDuplicateTrip() throws {
        let app = XCUIApplication()
        app.launchEnvironment["KST_UI_TEST_STORAGE_ID"] = UUID().uuidString
        app.launchEnvironment["KST_UI_TEST_BUNDLED_CONTENT"] = "1"
        app.launch()
        XCTAssertTrue(app.buttons["home.background"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["tab.trip"].exists)
        app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["learning.trip"].exists)
        app.buttons["tab.trip"].tap()
        XCTAssertTrue(app.buttons["trip.new"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testBackgroundSelectionPersistsAndScreensRemainReachable() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["KST_UI_TEST_STORAGE_ID"] = UUID().uuidString
        app.launchEnvironment["KST_UI_TEST_BUNDLED_CONTENT"] = "1"
        app.launchEnvironment["KST_UI_TEST_OFFLINE"] = "1"
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let settings = app.buttons["home.background"]
        XCTAssertTrue(settings.waitForExistence(timeout: 15))
        XCTAssertEqual(settings.value as? String, "Automatic")
        capture(app, "Home-before-selection")
        for (key, label) in [("day","Day"),("sunset","Sunset"),("night","Night"),("automatic","Automatic")] {
            settings.tap()
            let item = app.buttons["background." + key].exists ? app.buttons["background." + key] : app.buttons[label]
            XCTAssertTrue(item.waitForExistence(timeout: 3)); item.tap()
            XCTAssertEqual(settings.value as? String, label)
            capture(app, "Home-" + key)
            app.terminate(); app.launch()
            XCTAssertTrue(settings.waitForExistence(timeout: 10))
            XCTAssertEqual(settings.value as? String, label)
        }
        settings.tap()
        let night = app.buttons.matching(NSPredicate(format: "label == %@", "Night")).firstMatch
        XCTAssertTrue(night.waitForExistence(timeout: 3)); night.tap()
        reach(app.buttons["tab.learn"], app); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout: 10))
        capture(app, "Night-Learn")
        for key in ["quiz", "trip", "diary", "book"] {
            app.buttons["tab." + key].tap()
            XCTAssertTrue(app.buttons["tab." + key].isSelected)
            capture(app, "Night-" + key)
        }
        print("HOME_WINDOW \(app.frame)")
    }

    @MainActor
    func testHomeFourLanguagesCompactAndLargeType() throws {
        continueAfterFailure = false
        for language in ["en", "ja", "zh-Hans", "zh-Hant"] {
            let app = XCUIApplication()
            app.launchEnvironment["KST_UI_TEST_STORAGE_ID"] = UUID().uuidString
            app.launchEnvironment["KST_UI_TEST_BUNDLED_CONTENT"] = "1"
            app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
            app.launch()
            if language != "en" {
                XCTAssertTrue(app.buttons["tab.learn"].waitForExistence(timeout: 15))
                app.buttons["tab.learn"].tap()
                app.buttons["learning.settings"].tap()
                app.buttons["learning.language." + language].tap()
                app.buttons["learning.leave"].tap()
            }
            XCTAssertTrue(app.buttons["home.background"].waitForExistence(timeout: 15))
            capture(app, "Home-large-type-top-" + language)
            // Verify the actual touch target rather than relying only on accessibility bounds.
            let automatic = ["en":"Automatic", "ja":"自動", "zh-Hans":"自动", "zh-Hant":"自動"][language]!
            for offset in [CGVector(dx: -21, dy: 0), CGVector(dx: 21, dy: 0), CGVector(dx: 0, dy: -21), CGVector(dx: 0, dy: 21)] {
                app.buttons["home.background"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(offset).tap()
                let option = app.buttons.matching(NSPredicate(format: "label == %@", automatic)).firstMatch
                XCTAssertTrue(option.waitForExistence(timeout: 3), "44pt background target must open the menu at every edge")
                option.tap()
            }
            for key in ["learn", "quiz", "trip", "diary", "book"] {
                let button = app.buttons["tab." + key]
                reach(button, app)
                XCTAssertTrue(button.isHittable)
                XCTAssertGreaterThanOrEqual(button.frame.height, 44)
            }
            capture(app, "Home-large-type-" + language)
            app.terminate()
        }
    }

    @MainActor
    func testHomeTitleFollowsAppLanguage() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["KST_UI_TEST_STORAGE_ID"] = UUID().uuidString
        app.launchEnvironment["KST_UI_TEST_BUNDLED_CONTENT"] = "1"
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.buttons["tab.learn"].waitForExistence(timeout: 15))
        for (language, title) in [("ja", "ホーム"), ("zh-Hans", "首页"), ("zh-Hant", "首頁"), ("en", "Home")] {
            app.buttons["tab.learn"].tap()
            app.buttons["learning.settings"].tap()
            app.buttons["learning.language." + language].tap()
            app.buttons["learning.leave"].tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 3))
            capture(app, "Home-title-" + language)
        }
    }

    @MainActor
    func testHomeViewportButtonsRemainReachable() throws {
        continueAfterFailure = false
        for size in ["320x568", "375x667", "390x844"] {
            let app = XCUIApplication()
            app.launchEnvironment["KST_UI_TEST_STORAGE_ID"] = UUID().uuidString
            app.launchEnvironment["KST_UI_TEST_BUNDLED_CONTENT"] = "1"
            app.launchEnvironment["KST_UI_TEST_VIEWPORT"] = size
            app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
            app.launch()
            XCTAssertTrue(app.buttons["home.background"].waitForExistence(timeout: 15))
            capture(app, "Home-content-viewport-" + size)
            for key in ["learn", "quiz", "trip", "diary", "book"] {
                let button = app.buttons["tab." + key]
                reach(button, app)
                XCTAssertTrue(button.isHittable)
                XCTAssertGreaterThanOrEqual(button.frame.height, 44)
            }
            app.terminate()
        }
    }

    @MainActor private func reach(_ element: XCUIElement, _ app: XCUIApplication) {
        for _ in 0..<7 {
            if element.isHittable && element.frame.maxY < app.frame.maxY - 35 { return }
            app.swipeUp()
        }
    }
    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
