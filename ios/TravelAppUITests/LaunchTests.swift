import XCTest
import UIKit
import CryptoKit
import ImageIO
import UniformTypeIdentifiers

final class LaunchTests: XCTestCase {
    @MainActor
    private func openQuizSettings(_ app:XCUIApplication) {
        if app.buttons["quiz.openSettings"].waitForExistence(timeout:3) {app.buttons["quiz.openSettings"].tap()}
    }

    @MainActor
    func testHarmonyNavigationAndQuizExitGuard() throws {
        let app = try quizApp()
        app.launch(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["tab.quiz"].waitForExistence(timeout: 5))
        guard app.buttons["tab.quiz"].exists else { return }
        app.buttons["tab.quiz"].tap();openQuizSettings(app)
        XCTAssertTrue(app.buttons["quiz.start"].waitForExistence(timeout: 5))
        app.buttons["quiz.start"].tap()
        XCTAssertTrue(app.buttons["quiz.option.s0"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["tab.trip"].isEnabled)
        app.buttons["quiz.exit"].tap()
        app.alerts.buttons["End quiz"].tap()
        if app.buttons["quiz.settings.close"].waitForExistence(timeout: 5) { app.buttons["quiz.settings.close"].tap() }
        XCTAssertTrue(app.buttons["tab.trip"].isEnabled)
        app.buttons["tab.trip"].tap()
        XCTAssertTrue(app.buttons["tab.diary"].waitForExistence(timeout: 5))
        app.buttons["tab.diary"].tap(); app.buttons["tab.book"].tap()
        XCTAssertTrue(app.buttons["tab.learn"].isHittable)
    }

    @MainActor
    func testHarmonyOutputSameDataReferenceSamples() throws {
        let app = try bookApp()
        let text = "A saved travel memory. " + String(repeating: "The original words remain in order. ", count: 65)
        app.launchEnvironment["KST_UI_TEST_BOOK_TEXT"] = text
        let catalog = try JSONSerialization.jsonObject(with: Data(base64Encoded: app.launchEnvironment["KST_UI_TEST_TRIPS"]!)!) as! [String: Any]
        let trip = (catalog["trips"] as! [[String: Any]])[0]
        let source: [String: Any] = ["trip": trip, "dayText": text, "photo": app.launchEnvironment["KST_UI_TEST_PHOTO"]!, "firstPhotoRotation": 1]
        let input = XCTAttachment(data: try JSONSerialization.data(withJSONObject: source, options: [.sortedKeys]), uniformTypeIdentifier: "public.json")
        input.name = "Harmony output comparison input"; input.lifetime = .keepAlways; add(input)
        app.launch(); app.buttons["tab.book"].tap(); app.buttons["book.trip.Alpha"].tap()
        for format in ["Original", "Feed"] {
            openBookPreview(app, format: format)
            let (_, manifest) = try exportBook(app)
            let pages = manifest["pages"] as! [[String: Any]]
            XCTAssertEqual(pages.map { $0["text"] as! String }.joined(), text + "Live record" + "Deleted record")
            XCTAssertEqual(pages.flatMap { $0["photos"] as! [String] }.count, 3)
            let metadata = XCTAttachment(data: try JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys]), uniformTypeIdentifier: "public.json")
            metadata.name = "Harmony output \(format) manifest"; metadata.lifetime = .keepAlways; add(metadata)
            for (index, file) in (manifest["files"] as! [String]).enumerated() {
                let png = XCTAttachment(data: try Data(contentsOf: URL(fileURLWithPath: file)), uniformTypeIdentifier: "public.png")
                png.name = "Harmony output \(format) \(index)"; png.lifetime = .keepAlways; add(png)
            }
        }
    }

    @MainActor
    func testHarmonyRecapSettingsCancelZoomAndPreview() throws {
        let app=try bookApp()
        app.launch();app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap()
        XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10))
        let before=app.staticTexts["book.previewDigest"].label
        guard app.buttons["book.shareSettings"].waitForExistence(timeout:3) else {
            XCTFail("Recap must open output settings before a separate share preview");return
        }
        app.buttons["book.page"].tap()
        XCTAssertTrue(app.buttons["book.zoom.close"].waitForExistence(timeout:3))
        app.buttons["book.zoom.close"].tap()
        XCTAssertEqual(app.staticTexts["book.previewDigest"].label,before)
        app.buttons["book.shareSettings"].tap();app.segmentedControls.buttons["Feed"].tap()
        app.buttons["book.settings.close"].tap()
        XCTAssertEqual(app.staticTexts["book.previewDigest"].label,before)
        XCTAssertFalse(app.buttons["book.export"].exists)
        app.buttons["book.shareSettings"].tap()
        XCTAssertTrue(app.segmentedControls.buttons["Original"].isSelected)
        app.segmentedControls.buttons["Feed"].tap();app.buttons["book.preview"].tap()
        XCTAssertTrue(app.buttons["book.export"].waitForExistence(timeout:10))
        let (_,output)=try exportBook(app)
        XCTAssertEqual(output["width"] as? Int,1080);XCTAssertEqual(output["height"] as? Int,1350)
        app.buttons["book.backToRecap"].tap()
        XCTAssertTrue(app.buttons["book.shareSettings"].waitForExistence(timeout:5))
        XCTAssertEqual(app.staticTexts["book.previewDigest"].label,before)
    }

    @MainActor
    func testHarmonyDiarySeparatesDayAndVisitsAndReaderOrder() throws {
        let app=try bookApp();app.launchEnvironment["KST_UI_TEST_BOOK_TEXT"]="A saved day memory."
        app.launch();app.buttons["tab.diary"].tap()
        guard app.staticTexts["diary.visitsHeading"].waitForExistence(timeout:3) else {XCTFail("Day card and visit rows must remain distinct");return}
        let records=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH 'diary.record.'"))
        XCTAssertEqual(records.count,3)
        XCTAssertTrue(records.element(boundBy:2).label.contains("Deleted"))
        records.firstMatch.tap()
        let first=app.buttons["diary.photo.0"],text=app.staticTexts["diary.readingText"],second=app.buttons["diary.photo.1"]
        XCTAssertTrue(first.waitForExistence(timeout:5));XCTAssertTrue(second.waitForExistence(timeout:5))
        XCTAssertLessThan(first.frame.minY,text.frame.minY)
        XCTAssertLessThan(text.frame.minY,second.frame.minY)
        XCTAssertEqual(text.label,"A saved day memory.")
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Harmony Diary photo text photo order";shot.lifetime = .keepAlways;add(shot)
    }

    @MainActor
    func testHarmonyQuizAnswerDetailsAndTwoChoiceStack() throws {
        let app=try quizApp();app.launch();app.buttons["tab.quiz"].tap();openQuizSettings(app)
        app.buttons["quiz.start"].tap()
        let choices=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH 'quiz.option.'"))
        XCTAssertEqual(choices.count,2)
        XCTAssertEqual(choices.element(boundBy:0).frame.minX,choices.element(boundBy:1).frame.minX,accuracy:1)
        XCTAssertGreaterThan(choices.element(boundBy:1).frame.minY,choices.element(boundBy:0).frame.maxY)
        let correct=app.buttons["quiz.option.s0"]
        // A partially visible UIKit photo can report hittable beneath the bottom menu.
        // Scroll the entire photo into the usable area before tapping its centre.
        for _ in 0..<5 {
            let bottom=app.buttons["tab.quiz"].frame.minY-16
            if correct.isHittable && correct.frame.maxY < bottom {break}
            app.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.78)).press(forDuration:0.05,thenDragTo:app.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.35)))
        }
        XCTAssertLessThan(correct.frame.maxY,app.buttons["tab.quiz"].frame.minY-16)
        XCTAssertTrue(correct.isHittable)
        correct.tap()
        XCTAssertTrue(app.buttons["quiz.next"].waitForExistence(timeout:5))
        for _ in 0..<5 {
            let meaning=app.staticTexts["quiz.answerMeaning"]
            if meaning.exists && meaning.frame.maxY < app.buttons["quiz.next"].frame.minY {break}
            app.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.65)).press(forDuration:0.05,thenDragTo:app.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.3)))
        }
        XCTAssertTrue(app.staticTexts["quiz.answerMeaning"].waitForExistence(timeout:5))
        XCTAssertLessThan(app.staticTexts["quiz.answerMeaning"].frame.maxY,app.buttons["quiz.next"].frame.minY)
        let meaning=app.staticTexts["quiz.answerMeaning"].label
        XCTAssertFalse(meaning.isEmpty)
        app.buttons["quiz.next"].tap();app.buttons["quiz.review"].tap()
        XCTAssertTrue(app.staticTexts["quiz.reviewMeaning.0"].exists)
        XCTAssertEqual(app.staticTexts["quiz.reviewMeaning.0"].label,meaning)
        XCTAssertTrue(app.staticTexts["quiz.reviewExplanation.0"].exists)
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Harmony Quiz answer details";shot.lifetime = .keepAlways;add(shot)
        let retry=app.buttons["quiz.tryAgain"]
        for _ in 0..<5 {
            if retry.exists && retry.isHittable && retry.frame.maxY < app.buttons["tab.quiz"].frame.minY-8 {break}
            app.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.78)).press(forDuration:0.05,thenDragTo:app.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.35)))
        }
        XCTAssertTrue(app.buttons["quiz.done"].isHittable)
        XCTAssertTrue(retry.isHittable)
        XCTAssertLessThan(retry.frame.maxY,app.buttons["tab.quiz"].frame.minY-8)
        let bottom=XCTAttachment(screenshot:app.screenshot());bottom.name="Harmony Quiz result bottom actions";bottom.lifetime = .keepAlways;add(bottom)
        retry.tap()
        XCTAssertTrue(app.buttons["quiz.start"].waitForExistence(timeout:5))
    }

    @MainActor
    func testHarmonyQuizHomeAndPersistentZoom() throws {
        let app=try quizApp();app.launch();app.buttons["tab.quiz"].tap()
        XCTAssertTrue(app.buttons["quiz.openSettings"].waitForExistence(timeout:3))
        XCTAssertFalse(app.buttons["quiz.start"].exists)
        guard app.buttons["quiz.openSettings"].exists else {return}
        app.buttons["quiz.openSettings"].tap();app.buttons["quiz.start"].tap()
        let progress=app.staticTexts["quiz.progress"].label
        app.buttons["quiz.zoom.s0"].tap()
        XCTAssertTrue(app.buttons["quiz.zoom.in"].waitForExistence(timeout:3))
        app.buttons["quiz.zoom.in"].tap()
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Harmony Quiz persistent zoom";shot.lifetime = .keepAlways;add(shot)
        XCTAssertEqual(app.buttons["quiz.zoom.reset"].label,"1.5×")
        app.switches["quiz.zoom.focus"].tap()
        app.buttons["quiz.zoom.reset"].tap()
        XCTAssertEqual(app.buttons["quiz.zoom.reset"].label,"1×")
        app.buttons["learning.zoom.close"].tap()
        XCTAssertEqual(app.staticTexts["quiz.progress"].label,progress)
        XCTAssertFalse(app.buttons["quiz.next"].exists)
        XCTAssertEqual(app.switches["quiz.focus"].value as? String,"0")
    }

    @MainActor
    func testHarmonyQuizHeaderAndPhotoGeometry() throws {
        let app=try quizApp();app.launch();app.buttons["tab.quiz"].tap()
        app.buttons["quiz.openSettings"].tap();app.segmentedControls.buttons["4"].tap();app.buttons["quiz.start"].tap()
        let option=app.buttons["quiz.option.s0"]
        XCTAssertTrue(option.waitForExistence(timeout:5))
        XCTAssertEqual(option.frame.height/option.frame.width,0.75,accuracy:0.04)
        XCTAssertLessThan(abs(app.staticTexts["quiz.progress"].frame.midY-app.buttons["quiz.exit"].frame.midY),12)
        XCTAssertTrue(app.buttons["quiz.languages"].exists)
    }

    @MainActor
    func testHarmonyDiaryTripMenuPreservesDateNavigation() throws {
        let app=try bookApp();app.launchEnvironment["KST_UI_TEST_VIEWPORT"]="320x568"
        app.launch();app.buttons["tab.diary"].tap()
        let picker=app.buttons["diary.tripPicker"]
        XCTAssertTrue(picker.waitForExistence(timeout:5));guard picker.exists else {return}
        XCTAssertFalse(app.buttons["diary.previous"].isEnabled)
        XCTAssertEqual(app.staticTexts["diary.date"].label,"Nov 2, 2026")
        app.buttons["diary.next"].tap()
        XCTAssertEqual(app.staticTexts["diary.date"].label,"Nov 3, 2026")
        app.buttons["diary.previous"].tap()
        XCTAssertEqual(app.staticTexts["diary.date"].label,"Nov 2, 2026")
        picker.tap();app.buttons["Beta"].tap()
        XCTAssertTrue(picker.label.contains("Beta"))
        picker.tap();app.buttons["Alpha"].tap()
        XCTAssertEqual(app.staticTexts["diary.date"].label,"Nov 2, 2026")
        XCTAssertTrue(app.buttons["diary.writeDay"].isHittable)
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Harmony Diary menu and date 320x568";shot.lifetime = .keepAlways;add(shot)
        app.buttons["diary.writeDay"].tap()
        XCTAssertTrue(app.textViews["diary.text"].waitForExistence(timeout:5))
    }

    @MainActor
    func testHarmonyNavigationSelectionOnDirectEntryAndReturn() throws {
        let app=try bookApp();app.launchEnvironment["KST_UI_TEST_VIEWPORT"]="320x568"
        app.launch();app.buttons["tab.diary"].tap()
        XCTAssertTrue(app.buttons["diary.tripPicker"].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["tab.diary"].isSelected)
        app.buttons["tab.quiz"].tap()
        XCTAssertTrue(app.buttons["quiz.openSettings"].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["tab.quiz"].isSelected)
        app.buttons["tab.diary"].tap()
        XCTAssertTrue(app.buttons["diary.tripPicker"].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["tab.diary"].isSelected)
    }

    @MainActor
    func testHarmonyNightAndSunsetHomeControls() throws {
        for theme in ["night","sunset"] {
            let app=try quizApp()
            app.launchEnvironment["KST_UI_TEST_SKY"]=theme
            app.launchEnvironment["KST_UI_TEST_VIEWPORT"]="375x667"
            app.launchArguments += ["-AppleInterfaceStyle",theme == "night" ? "Dark":"Light"]
            app.launch();app.buttons["tab.learn"].tap()
            XCTAssertTrue(app.buttons["tab.quiz"].waitForExistence(timeout:5))
            let learn=XCTAttachment(screenshot:app.screenshot());learn.name="Harmony \(theme) Learn";learn.lifetime = .keepAlways;add(learn)
            app.buttons["tab.quiz"].tap()
            XCTAssertTrue(app.buttons["quiz.openSettings"].waitForExistence(timeout:5))
            XCTAssertTrue(app.staticTexts["quiz.history"].exists)
            let quiz=XCTAttachment(screenshot:app.screenshot());quiz.name="Harmony \(theme) Quiz home";quiz.lifetime = .keepAlways;add(quiz)
            app.buttons["quiz.openSettings"].tap()
            XCTAssertTrue(app.buttons["quiz.start"].waitForExistence(timeout:5));XCTAssertTrue(app.buttons["quiz.start"].isHittable)
            app.buttons["quiz.settings.close"].tap();XCTAssertTrue(app.buttons["tab.diary"].isEnabled)
            app.terminate()
        }
    }

    @MainActor
    func testHarmonyNightRecordsAndSharePreview() throws {
        let app=try bookApp()
        app.launchEnvironment["KST_UI_TEST_SKY"]="night"
        app.launchEnvironment["KST_UI_TEST_VIEWPORT"]="375x667"
        func capture(_ name:String) {let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Harmony night " + name;shot.lifetime = .keepAlways;add(shot)}
        app.launch();app.buttons["tab.trip"].tap()
        XCTAssertTrue(app.buttons["trip.new"].waitForExistence(timeout:5));capture("Trip")
        app.buttons["tab.diary"].tap()
        XCTAssertTrue(app.buttons["diary.tripPicker"].waitForExistence(timeout:5));capture("Diary")
        app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap()
        XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10));capture("Recap")
        app.buttons["book.next"].tap();openBookText(app)
        XCTAssertTrue(app.staticTexts["book.readingText"].waitForExistence(timeout:5));capture("Recap text")
        openBookPreview(app,format:"Feed")
        XCTAssertTrue(app.buttons["book.export"].waitForExistence(timeout:10));capture("Instagram preview")
    }

    @MainActor
    func testHarmonyQuizAvailabilityAndFrozenSummary() throws {
        let app=try quizApp();app.launch();app.buttons["tab.quiz"].tap();openQuizSettings(app)
        let available=app.staticTexts["quiz.availability"]
        XCTAssertTrue(available.waitForExistence(timeout:5))
        guard available.exists else {return}
        XCTAssertEqual(available.label,"Questions available: 1")
        app.segmentedControls.buttons["Studied signs"].tap()
        XCTAssertTrue(app.staticTexts["No signs in this scope."].waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["quiz.start"].isEnabled)
        app.segmentedControls.buttons["All signs"].tap();app.segmentedControls.buttons["4"].tap()
        XCTAssertTrue(app.buttons["quiz.start"].isEnabled)
        let settings=XCTAttachment(screenshot:app.screenshot());settings.name="Fixed Quiz settings";settings.lifetime = .keepAlways;add(settings)
        app.buttons["quiz.start"].tap()
        XCTAssertTrue(app.buttons["quiz.option.s0"].waitForExistence(timeout:5))
        app.buttons["quiz.option.s0"].tap();XCTAssertTrue(app.buttons["quiz.next"].waitForExistence(timeout:5));app.buttons["quiz.next"].tap()
        let summary=app.staticTexts["quiz.roundSummary"]
        XCTAssertTrue(summary.waitForExistence(timeout:5));let original=summary.label
        XCTAssertTrue(original.contains("All signs"));XCTAssertTrue(original.contains("4"))
        let result=XCTAttachment(screenshot:app.screenshot());result.name="Fixed Quiz result";result.lifetime = .keepAlways;add(result)
        app.buttons["quiz.tryAgain"].tap();app.segmentedControls.buttons["Studied signs"].tap();app.segmentedControls.buttons["2"].tap()
        app.buttons["quiz.settings.close"].tap()
        XCTAssertEqual(summary.label,original)
        app.buttons["quiz.done"].tap()
        XCTAssertEqual(app.staticTexts["quiz.history"].label,"Completed rounds: 1")
        XCTAssertEqual(app.buttons["tab.book"].label,"Recap")
    }

    @MainActor
    func testHarmonyNightQuizResultActions() throws {
        let app = try quizApp()
        app.launchEnvironment["KST_UI_TEST_SKY"] = "night"
        app.launch(); app.buttons["tab.quiz"].tap(); openQuizSettings(app)
        app.buttons["quiz.start"].tap()
        XCTAssertTrue(app.buttons["quiz.option.s0"].waitForExistence(timeout:5))
        app.buttons["quiz.option.s0"].tap()
        XCTAssertTrue(app.buttons["quiz.next"].waitForExistence(timeout:5)); app.buttons["quiz.next"].tap()
        XCTAssertTrue(app.staticTexts["quiz.roundSummary"].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["quiz.done"].isHittable)
        XCTAssertTrue(app.buttons["quiz.tryAgain"].isHittable)
        let shot = XCTAttachment(screenshot:app.screenshot()); shot.name = "Fixed night Quiz result"; shot.lifetime = .keepAlways; add(shot)
        app.buttons["quiz.tryAgain"].tap()
        XCTAssertTrue(app.buttons["quiz.settings.close"].waitForExistence(timeout:5))
        app.buttons["quiz.settings.close"].tap(); app.buttons["quiz.done"].tap()
        XCTAssertEqual(app.staticTexts["quiz.history"].label,"Completed rounds: 1")
    }

    @MainActor
    func testHarmonySuspectedCompactHeaderAndDiaryOverlay() throws {
        for size in ["320x568","390x844"] {
            func capture(_ app:XCUIApplication,_ name:String) {let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Suspect \(size) \(name)";shot.lifetime = .keepAlways;add(shot)}
            let quiz=try quizApp();quiz.launchEnvironment["KST_UI_TEST_VIEWPORT"]=size
            quiz.launch();quiz.buttons["tab.quiz"].tap();openQuizSettings(quiz)
            quiz.segmentedControls.buttons["4"].tap();quiz.buttons["quiz.start"].tap()
            XCTAssertTrue(quiz.staticTexts["quiz.progress"].waitForExistence(timeout:5))
            capture(quiz,"progress");XCTAssertEqual(quiz.staticTexts["quiz.progress"].label,"1 / 1")
            quiz.terminate()
            let app=try bookApp();app.launchEnvironment["KST_UI_TEST_VIEWPORT"]=size
            app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap()
            app.buttons["tab.diary"].tap();XCTAssertTrue(app.buttons["diary.tripPicker"].waitForExistence(timeout:5))
            capture(app,"diary arrival")
            // Capture after native navigation/material animations have had time to settle.
            Thread.sleep(forTimeInterval:2)
            capture(app,"diary settled")
            XCTAssertTrue(app.buttons["tab.diary"].isSelected);XCTAssertFalse(app.buttons["tab.trip"].isSelected)
            app.terminate()
        }
    }

    @MainActor
    func testHarmonyScreenMatrix() throws {
        for size in ["320x568","375x667","390x844"] {
            let app=try quizApp()
            app.launchEnvironment["KST_UI_TEST_VIEWPORT"]=size
            app.launchEnvironment["KST_UI_TEST_SKY"]="day"
            app.launch();app.buttons["tab.learn"].tap()
            XCTAssertTrue(app.buttons["tab.quiz"].waitForExistence(timeout:5))
            func capture(_ name:String) {
                let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Harmony \(size) \(name)";shot.lifetime = .keepAlways;self.add(shot)
            }
            capture("Learn home")
            app.buttons["tab.quiz"].tap()
            if app.buttons["quiz.settings.close"].waitForExistence(timeout:3) {app.buttons["quiz.settings.close"].tap()}
            capture("Quiz home")
            app.buttons["quiz.openSettings"].tap();app.segmentedControls.buttons["4"].tap();capture("Quiz settings")
            app.buttons["quiz.start"].tap()
            let wrong=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@ AND identifier != %@","quiz.option.","quiz.option.s0")).firstMatch
            XCTAssertTrue(wrong.waitForExistence(timeout:5));capture("Quiz question")
            wrong.tap()
            XCTAssertTrue(app.staticTexts["quiz.hint"].waitForExistence(timeout:5))
            capture("Quiz hint")
            app.buttons["quiz.option.s0"].tap()
            XCTAssertTrue(app.buttons["quiz.next"].waitForExistence(timeout:5))
            XCTAssertTrue(app.buttons["quiz.next"].isHittable);capture("Quiz correct")
            app.buttons["quiz.next"].tap()
            XCTAssertTrue(app.buttons["quiz.done"].waitForExistence(timeout:5));capture("Quiz result")
            app.terminate()
            let book=try bookApp();book.launchEnvironment["KST_UI_TEST_VIEWPORT"]=size
            book.launch();book.buttons["tab.trip"].tap();book.buttons["Alpha"].tap()
            let tripShot=XCTAttachment(screenshot:book.screenshot());tripShot.name="Harmony \(size) Trip";tripShot.lifetime = .keepAlways;add(tripShot)
            book.buttons["tab.diary"].tap()
            let diaryShot=XCTAttachment(screenshot:book.screenshot());diaryShot.name="Harmony \(size) Diary";diaryShot.lifetime = .keepAlways;add(diaryShot)
            book.buttons["tab.book"].tap();book.buttons["book.trip.Alpha"].tap()
            XCTAssertTrue(book.buttons["book.page"].waitForExistence(timeout:10))
            let cover=XCTAttachment(screenshot:book.screenshot());cover.name="Harmony \(size) Recap";cover.lifetime = .keepAlways;add(cover)
            book.terminate()
        }
    }

    @MainActor
    func testStartupFailureUsesAppLanguageAndCanRetry() throws {
        let app=XCUIApplication(),id=UUID().uuidString
        app.launchEnvironment["KST_UI_TEST_STORAGE_ID"]=id
        app.launchEnvironment["KST_UI_TEST_CONTENT_PATH"]="/missing-test-content-"+id
        app.launchArguments += ["-AppleLanguages","(ko)","-AppleLocale","ko_KR"]
        app.launch()
        let message=app.staticTexts["Unable to open saved data. Your data has not been reset."]
        XCTAssertTrue(message.waitForExistence(timeout:10))
        XCTAssertFalse(app.staticTexts["storage.openFailed"].exists)
        XCTAssertTrue(app.buttons["Retry"].exists)
        guard app.buttons["Retry"].exists else {return}
        app.buttons["Retry"].tap()
        XCTAssertTrue(message.waitForExistence(timeout:10))
        XCTAssertFalse(app.buttons["tab.learn"].exists)
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Startup error in app default English on Korean OS";shot.lifetime = .keepAlways;add(shot)
    }

    @MainActor
    func testHighResolutionHEICOrientationFailureRetryAndOutput() throws {
        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let sourceURL=root.appendingPathComponent("content/candidates/night-20261109/evidence/ocr/preflight_cu.jpg")
        let original=try Data(contentsOf:sourceURL)
        let large=try XCTUnwrap(UIImage(data:original)?.cgImage),data=NSMutableData()
        XCTAssertEqual(large.width,5328);XCTAssertEqual(large.height,4000)
        let destination=try XCTUnwrap(CGImageDestinationCreateWithData(data,UTType.heic.identifier as CFString,1,nil))
        CGImageDestinationAddImage(destination,large,[kCGImagePropertyOrientation:6,kCGImageDestinationLossyCompressionQuality:0.7] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let source=try XCTUnwrap(CGImageSourceCreateWithData(data,nil))
        let thumb=try XCTUnwrap(CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:600] as CFDictionary))
        XCTAssertGreaterThan(thumb.height,thumb.width)
        let path=FileManager.default.temporaryDirectory.appendingPathComponent("quality-"+UUID().uuidString+".heic")
        try (data as Data).write(to:path);defer {try? FileManager.default.removeItem(at:path)}
        let app=try journeyApp(count:0);app.launchEnvironment["KST_UI_TEST_IMPORT_PHOTO_PATH"]=path.path
        app.launchEnvironment["KST_UI_TEST_FAIL_PREPARED_PHOTO"]="1";app.launchEnvironment["KST_UI_TEST_OFFLINE"]="1"
        app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["journey.diary"].tap();app.buttons["diary.writeDay"].tap()
        app.buttons["diary.testPhoto"].tap();XCTAssertTrue(app.staticTexts["diary.error"].waitForExistence(timeout:10));tapDiaryRetry(app)
        XCTAssertTrue(app.buttons["diary.photo.0"].waitForExistence(timeout:10));XCTAssertFalse(app.buttons["diary.photo.1"].exists)
        app.buttons["diary.save"].tap();XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5))
        app.terminate();app.launch();app.buttons["tab.diary"].tap();app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH 'diary.record.'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["diary.photo.0"].waitForExistence(timeout:10));app.buttons["diary.photo.0"].tap();XCTAssertTrue(app.buttons["diary.photoClose"].waitForExistence(timeout:5));app.buttons["diary.photoClose"].tap()
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name="5328x4000 candidate photo HEIC orientation 6 reader";shot.lifetime = .keepAlways;add(shot)
        XCTAssertEqual(try Data(contentsOf:path),data as Data);app.terminate()
        let book=try bookApp();book.launchEnvironment["KST_UI_TEST_IMPORT_PHOTO_PATH"]=path.path
        book.launchEnvironment["KST_UI_TEST_OFFLINE"]="1"
        book.launch();book.buttons["tab.book"].tap();book.buttons["book.trip.Alpha"].tap();_ = try exportBook(book)
        XCTAssertEqual(try Data(contentsOf:sourceURL),original)
        print("HEIC_INPUT 5328x4000 orientation6 bytes \(data.length); real night candidate converted for decoder test; not a reviewed travel record")
    }

    @MainActor
    func testCompactDiaryAndBookLargeTextControlsRemainReachable() throws {
        try diaryAndBookLargeText(sizes:["320x568","375x667","390x844"])
    }

    @MainActor
    func testNativeCompactDiaryAndBookLargeTextControlsRemainReachable() throws {
        try diaryAndBookLargeText(sizes:["native"])
    }

    @MainActor
    func testReadinessFourLanguageScreensAndDiaryDraftContext() throws {
        let draftLabels=["en":"Your diary draft is saved on this device.","ja":"日記の下書きをこの端末に保存しました。","zh-Hans":"日记草稿已保存在此设备上。","zh-Hant":"日記草稿已儲存在此裝置上。"]
        for locale in ["en","ja","zh-Hans","zh-Hant"] {
            let app=try bookApp(),quiz=try quizApp()
            var manifest=try JSONSerialization.jsonObject(with:Data(base64Encoded:app.launchEnvironment["KST_UI_TEST_MANIFEST"]!)!) as! [String:Any]
            let quizManifest=try JSONSerialization.jsonObject(with:Data(base64Encoded:quiz.launchEnvironment["KST_UI_TEST_MANIFEST"]!)!) as! [String:Any]
            manifest["questions"]=quizManifest["questions"]
            app.launchEnvironment["KST_UI_TEST_MANIFEST"]=try JSONSerialization.data(withJSONObject:manifest).base64EncodedString()
            app.launchEnvironment["KST_UI_TEST_OFFLINE"]="1"
            app.launchEnvironment["KST_UI_TEST_BOOK_TEXT"]="Saved test diary. 日本語 中文 繁體 한국어."
            func capture(_ screen:String) {
                let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Readiness \(locale) \(screen)";shot.lifetime = .keepAlways;self.add(shot)
            }
            app.launch();app.buttons["tab.learn"].tap()
            if locale != "en" {app.buttons["learning.settings"].tap();app.buttons["learning.language.\(locale)"].tap()}
            XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout:5));capture("Learn home")
            app.buttons["learning.start"].tap();app.otherElements["learning.card"].tap()
            XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout:5));capture("Learn revealed")
            app.buttons["learning.leave"].tap();app.buttons["tab.quiz"].tap();openQuizSettings(app)
            app.segmentedControls.buttons["4"].tap();capture("Quiz settings");app.buttons["quiz.start"].tap()
            let wrong=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@ AND identifier != %@","quiz.option.","quiz.option.s0")).firstMatch
            XCTAssertTrue(wrong.waitForExistence(timeout:5));wrong.tap()
            XCTAssertTrue(app.staticTexts["quiz.hint"].waitForExistence(timeout:5));capture("Quiz hint")
            app.buttons["quiz.option.s0"].tap();XCTAssertTrue(app.buttons["quiz.next"].waitForExistence(timeout:5));app.buttons["quiz.next"].tap()
            XCTAssertTrue(app.buttons["quiz.done"].waitForExistence(timeout:5));capture("Quiz result")
            app.buttons["quiz.done"].tap();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();capture("Trip")
            app.buttons["tab.diary"].tap();capture("Diary")
            app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH 'diary.record.'")).firstMatch.tap()
            XCTAssertTrue(app.buttons["diary.edit"].waitForExistence(timeout:5));capture("Diary reading")
            app.buttons["diary.edit"].tap();app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText(" Updated")
            app.buttons["diary.dismissKeyboard"].tap()
            XCTAssertTrue(app.staticTexts[draftLabels[locale]!].waitForExistence(timeout:5))
            for _ in 0..<4 where !app.staticTexts[draftLabels[locale]!].isHittable {app.scrollViews["diary.editorScroll"].swipeUp()}
            XCTAssertTrue(app.staticTexts[draftLabels[locale]!].isHittable);capture("Diary saved draft")
            app.buttons["diary.close"].tap();app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap()
            XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10));capture("Recap")
            app.buttons["book.shareSettings"].tap();app.segmentedControls["book.format"].buttons.element(boundBy:2).tap();capture("Share settings")
            app.buttons["book.preview"].tap();XCTAssertTrue(app.buttons["book.export"].waitForExistence(timeout:10));capture("Instagram preview")
            app.terminate()
        }
    }

    @MainActor
    private func diaryAndBookLargeText(sizes:[String]) throws {
        for size in sizes {
            let app=try bookApp()
            if size != "native" {app.launchEnvironment["KST_UI_TEST_VIEWPORT"]=size}
            app.launchEnvironment["KST_UI_TEST_OFFLINE"]="1"
            app.launchArguments += ["-UIPreferredContentSizeCategoryName","UICTContentSizeCategoryAccessibilityXXXL","-UIAccessibilityReduceMotionEnabled","YES"]
            app.launchEnvironment["KST_UI_TEST_BOOK_TEXT"]=String(repeating:"Long diary 日本語 中文 with preserved words. ",count:35)
            app.launch();app.buttons["tab.diary"].tap();app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH 'diary.record.'")).firstMatch.tap()
            for _ in 0..<25 {if app.buttons["diary.edit"].isHittable {break};app.scrollViews["diary.editorScroll"].swipeUp()}
            XCTAssertTrue(app.buttons["diary.edit"].isHittable);app.buttons["diary.edit"].tap()
            app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText(" appended")
            XCTAssertTrue(app.buttons["diary.dismissKeyboard"].waitForExistence(timeout:3));app.buttons["diary.dismissKeyboard"].tap()
            XCTAssertFalse(app.keyboards.firstMatch.exists)
            for _ in 0..<25 {if app.buttons["diary.save"].isHittable {break};app.scrollViews["diary.editorScroll"].swipeUp()}
            XCTAssertTrue(app.buttons["diary.save"].isHittable)
            XCTAssertLessThanOrEqual(app.buttons["diary.save"].frame.maxY,app.frame.maxY-20)
            let editorShot=XCTAttachment(screenshot:app.screenshot());editorShot.name="Diary keyboard dismissed large text \(size)";editorShot.lifetime = .keepAlways;add(editorShot)
            app.buttons["diary.save"].tap();XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5))
            app.buttons["diary.close"].tap();app.navigationBars.buttons.firstMatch.tap();app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap()
            XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10))
            for _ in 0..<25 {if app.buttons["book.next"].isHittable {break};app.swipeUp()}
            XCTAssertTrue(app.buttons["book.next"].isHittable);app.buttons["book.next"].tap()
            openBookText(app);XCTAssertTrue(app.staticTexts["book.readingText"].waitForExistence(timeout:5))
            let (_,output)=try exportBook(app);XCTAssertTrue((output["pages"] as! [[String:Any]]).map{$0["text"] as! String}.joined().contains("appended"))
            let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Compact Book large text \(size)";shot.lifetime = .keepAlways;add(shot);app.terminate()
        }
    }

    @MainActor
    func testProductionContentRemainsEmptyWithoutReviewedPack() throws {
        let app=XCUIApplication();app.launchEnvironment["KST_UI_TEST_STORAGE_ID"]=UUID().uuidString
        app.launch();app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.staticTexts["empty.learn"].waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["learning.start"].exists)
        XCTAssertFalse(app.otherElements["learning.card"].exists)
        app.navigationBars.buttons.firstMatch.tap();app.buttons["tab.quiz"].tap();openQuizSettings(app)
        XCTAssertTrue(app.staticTexts["quiz.availabilityError"].waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["quiz.start"].isEnabled);XCTAssertFalse(app.buttons["quiz.option.s0"].exists)
    }

    // Candidate photographs are visual fixtures only; this never changes the production manifest.
    @MainActor
    private func useCandidatePhoto(_ app: XCUIApplication, name: String, compactForDevice: Bool = false) throws {
        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let url=Bundle(for:Self.self).url(forResource:name,withExtension:"jpg") ?? root.appendingPathComponent("Claude outputs/v0.1.22-diary-draft/assets/"+name+".jpg")
        let source=try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL,nil))
        let cg=try XCTUnwrap(CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:320,kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary))
        // The physical-device launch environment cannot carry the large PNG fixture.
        let image=UIImage(cgImage:cg)
        let bytes=try XCTUnwrap(compactForDevice ? image.jpegData(compressionQuality:0.85):image.pngData())
        var manifest=try JSONSerialization.jsonObject(with:Data(base64Encoded:app.launchEnvironment["KST_UI_TEST_MANIFEST"]!)!) as! [String:Any]
        var signs=manifest["signs"] as! [[String:Any]]
        for i in signs.indices {var photo=signs[i]["photo"] as! [String:Any];photo["sha256"]=SHA256.hash(data:bytes).map{String(format:"%02x",$0)}.joined();signs[i]["photo"]=photo}
        manifest["signs"]=signs
        app.launchEnvironment["KST_UI_TEST_MANIFEST"]=try JSONSerialization.data(withJSONObject:manifest).base64EncodedString()
        app.launchEnvironment["KST_UI_TEST_PHOTO"]=bytes.base64EncodedString()
        print("CANDIDATE_FIXTURE \(name) \(cg.width)x\(cg.height) \(bytes.count) bytes; synthetic meanings, not reviewed learning content")
    }

    @MainActor
    func testContentFlowLearnQuizVisitDiaryAndMagazine() throws {
        try contentJourney(candidatePreview:false)
    }

    @MainActor
    func testRealCandidateJourneyLearnQuizVisitDiaryAndMagazine() throws {
        try contentJourney(candidatePreview:true)
    }

    @MainActor
    func testBundledMainContentJourneyLearnQuizVisitDiaryAndMagazine() throws {
        try contentJourney(candidatePreview:true,bundled:true)
    }

    @MainActor
    func testDeviceBundledJourneyAndNativeShare() throws {
        continueAfterFailure = false
        try contentJourney(candidatePreview:true,bundled:true,deviceExport:true)
    }

    @MainActor
    func testPresentationMainJourney() throws {
        try contentJourney(candidatePreview:true,bundled:true,presentation:true)
    }

    @MainActor
    private func contentJourney(candidatePreview:Bool,bundled:Bool=false,presentation:Bool=false,deviceExport:Bool=false) throws {
        func mark(_ name:String) {
            guard presentation else {return}
            print("PRESENTATION_MARKER \(name) \(Date().timeIntervalSince1970)")
            Thread.sleep(forTimeInterval:1)
        }
        let app=try tripApp(),quiz=try quizApp()
        app.launchEnvironment["KST_UI_TEST_OFFLINE"]="1"
        var manifest=try JSONSerialization.jsonObject(with:Data(base64Encoded:app.launchEnvironment["KST_UI_TEST_MANIFEST"]!)!) as! [String:Any]
        let quizManifest=try JSONSerialization.jsonObject(with:Data(base64Encoded:quiz.launchEnvironment["KST_UI_TEST_MANIFEST"]!)!) as! [String:Any]
        manifest["questions"]=quizManifest["questions"]
        app.launchEnvironment["KST_UI_TEST_MANIFEST"]=try JSONSerialization.data(withJSONObject:manifest).base64EncodedString()
        try useCandidatePhoto(app,name:"ks-photo-003",compactForDevice:deviceExport)
        var korean=(0..<5).map {"시험 \($0)"}
        var answerByPrompt:[String:String]=[:]
        if candidatePreview {
            let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let folder=root.appendingPathComponent(bundled ? "content/candidates/app-development":"content/candidates/legacy-nine")
            let sourceURL = bundled ? try XCTUnwrap(Bundle(for:Self.self).url(forResource:"candidate-manifest",withExtension:"json")) : folder.appendingPathComponent("manifest.json")
            let source=try JSONSerialization.jsonObject(with:Data(contentsOf:sourceURL)) as! [String:Any]
            korean=(source["signs"] as! [[String:Any]]).sorted{($0["id"] as! String)<($1["id"] as! String)}.map{$0["korean"] as! String}
            for q in source["questions"] as! [[String:Any]] {
                let t=(q["translations"] as! [[String:Any]]).first{$0["locale"] as? String == "en"}!
                answerByPrompt[t["prompt"] as! String]=q["signID"] as? String
            }
            if bundled {
                app.launchEnvironment.removeValue(forKey:"KST_UI_TEST_MANIFEST")
                app.launchEnvironment["KST_UI_TEST_BUNDLED_CONTENT"]="1"
            } else {
                app.launchEnvironment["KST_UI_TEST_CONTENT_PATH"]=folder.path
                app.launchEnvironment["KST_UI_TEST_CANDIDATE_PREVIEW"]="1"
            }
        }
        app.launch()
        XCTAssertTrue(app.buttons["home.background"].waitForExistence(timeout:15))
        mark("home")
        app.buttons["tab.learn"].tap();mark("learn_home");app.buttons["learning.start"].tap()
        XCTAssertTrue(app.otherElements["learning.card"].waitForExistence(timeout:5));mark("learn_card")
        if presentation {
            let audio=app.buttons["learning.pronunciation"]
            XCTAssertTrue(audio.waitForExistence(timeout:5));audio.tap()
            Thread.sleep(forTimeInterval:3)
            XCTAssertFalse(app.staticTexts["learning.pronunciationFailed"].exists)
            mark("learn_audio")
            let credit=app.staticTexts["learning.audioCredit"]
            for _ in 0..<6 {if credit.isHittable && credit.frame.maxY < app.buttons["tab.learn"].frame.minY {break};app.swipeUp()}
            XCTAssertTrue(credit.isHittable);XCTAssertLessThan(credit.frame.maxY,app.buttons["tab.learn"].frame.minY)
            mark("voice_credit");Thread.sleep(forTimeInterval:5)
        }
        mark("learn_to_trip");app.buttons["learning.addPlan"].tap();app.buttons["Alpha"].tap()
        app.textFields["plan.store"].tap();app.textFields["plan.store"].typeText("Photo fixture visit")
        app.buttons["plan.save"].tap();XCTAssertTrue(app.staticTexts["plan.saved"].waitForExistence(timeout:5));app.buttons["plan.done"].tap()
        mark("learn_rating");let studiedCount=bundled ? 8:4
        for i in 0..<studiedCount {
            XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@",korean[i]),object:app.staticTexts["learning.korean"])],timeout:5),.completed)
            app.otherElements["learning.card"].tap();app.buttons["learning.rate.know"].tap()
        }
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@",korean[studiedCount]),object:app.staticTexts["learning.korean"])],timeout:5),.completed)
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:app.buttons["learning.leave"])],timeout:5),.completed)
        app.buttons["learning.leave"].tap();XCTAssertTrue(app.buttons["tab.quiz"].waitForExistence(timeout:5));app.buttons["tab.quiz"].tap();openQuizSettings(app)
        mark("quiz_settings");app.segmentedControls.buttons["Studied signs"].tap();app.segmentedControls.buttons["4"].tap();app.buttons["quiz.start"].tap()
        if bundled {
            for questionIndex in 0..<5 {
                XCTAssertTrue(app.staticTexts["quiz.prompt"].waitForExistence(timeout:5))
                let prompt=app.staticTexts["quiz.prompt"].label
                let answer=try XCTUnwrap(answerByPrompt[prompt])
                XCTAssertFalse(app.buttons["quiz.option.sign-05"].exists)
                if presentation && questionIndex == 0 {
                    mark("quiz_question")
                    let wrong=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH 'quiz.option.' AND identifier != %@","quiz.option."+answer)).firstMatch
                    XCTAssertTrue(wrong.exists);wrong.tap();mark("quiz_hint")
                }
                app.buttons["quiz.option."+answer].tap()
                if presentation && questionIndex == 0 {mark("quiz_correct")}
                XCTAssertTrue(app.buttons["quiz.next"].waitForExistence(timeout:5));app.buttons["quiz.next"].tap()
            }
        } else if candidatePreview {
            // Only sign-01's four authored choices all belong to the four studied signs.
            XCTAssertTrue(app.buttons["quiz.option.sign-01"].waitForExistence(timeout:5))
            XCTAssertFalse(app.buttons["quiz.option.sign-05"].exists)
            app.buttons["quiz.option.sign-01"].tap()
            XCTAssertTrue(app.buttons["quiz.next"].waitForExistence(timeout:5));app.buttons["quiz.next"].tap()
        } else {
            XCTAssertTrue(app.buttons["quiz.option.s0"].waitForExistence(timeout:5));XCTAssertFalse(app.buttons["quiz.option.s4"].exists)
            app.buttons["quiz.option.s0"].tap();app.buttons["quiz.next"].tap()
        }
        XCTAssertTrue(app.buttons["quiz.done"].waitForExistence(timeout:5));mark("quiz_result");app.buttons["quiz.done"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["home.learning.known"].waitForExistence(timeout:5))
        XCTAssertTrue(app.staticTexts["home.learning.known"].label.contains(String(studiedCount)))
        XCTAssertFalse(app.staticTexts["home.quiz.empty"].exists)
        let dates=app.staticTexts.matching(NSPredicate(format:"identifier BEGINSWITH 'home.trip.dates.'")).firstMatch
        XCTAssertTrue(dates.waitForExistence(timeout:5));XCTAssertTrue(dates.label.contains(" – "))
        let home=XCTAttachment(screenshot:app.screenshot());home.name="Home-saved-learning-quiz-trip";home.lifetime = .keepAlways;add(home)
        app.buttons["tab.trip"].tap()
        XCTAssertTrue(app.buttons["journey.calendar"].waitForExistence(timeout:5))
        app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH 'plan.row.'")).firstMatch.tap()
        mark("trip_photo");app.buttons["plan.testPhoto"].tap();XCTAssertTrue(app.images["plan.photo"].waitForExistence(timeout:10));let first=app.images["plan.photo"].value as? String
        app.buttons["plan.testPhoto"].tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"value != %@",first ?? ""),object:app.images["plan.photo"])],timeout:10),.completed)
        mark("diary_write");app.buttons["journey.visitDiary"].tap();app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText("Fixture visit memory")
        // Close the keyboard before tapping the photo control below the editor.
        XCTAssertTrue(app.buttons["diary.dismissKeyboard"].waitForExistence(timeout:3))
        app.buttons["diary.dismissKeyboard"].tap();XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertTrue(app.buttons["diary.testPhoto"].isHittable)
        app.buttons["diary.testPhoto"].tap();XCTAssertTrue(app.buttons["diary.photo.0"].waitForExistence(timeout:5));app.buttons["diary.save"].tap()
        XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5));app.buttons["diary.close"].tap();app.buttons["journey.day"].tap();app.buttons["journey.diary"].tap();app.buttons["diary.writeDay"].tap()
        app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText("Fixture day memory");app.buttons["diary.close"].tap()
        app.terminate();app.launch();app.buttons["tab.diary"].tap();app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH 'diary.draft.'")).firstMatch.tap()
        XCTAssertEqual(app.textViews["diary.text"].value as? String,"Fixture day memory");app.buttons["diary.save"].tap();XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5));app.buttons["diary.close"].tap()
        mark("diary_read");let visit=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH 'diary.record.' AND label CONTAINS 'Fixture visit memory'")).firstMatch
        XCTAssertTrue(visit.waitForExistence(timeout:5));visit.tap()
        XCTAssertEqual(app.staticTexts["diary.readingText"].label,"Fixture visit memory")
        let reader=XCTAttachment(screenshot:app.screenshot());reader.name="Candidate photo diary reader";reader.lifetime = .keepAlways;add(reader)
        app.buttons["diary.photo.0"].tap();XCTAssertTrue(app.buttons["diary.photoClose"].waitForExistence(timeout:5));app.buttons["diary.photoClose"].tap()
        XCTAssertEqual(app.staticTexts["diary.readingText"].label,"Fixture visit memory");app.buttons["diary.close"].tap()
        app.navigationBars.buttons.firstMatch.tap();app.buttons["tab.trip"].tap()
        if app.buttons["journey.calendar"].exists {app.buttons["journey.calendar"].tap()}
        mark("recap_complete");app.buttons["trip.complete.Alpha"].tap();app.alerts.buttons["Complete trip"].tap()
        XCTAssertTrue(app.staticTexts["trip.completed.Alpha"].waitForExistence(timeout:5));app.navigationBars.buttons.firstMatch.tap();app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap()
        if deviceExport {
            // Physical test runners cannot read the app container; exported files are pulled separately.
            for format in ["Original", "Feed"] {
                openBookPreview(app,format:format)
                XCTAssertTrue(app.staticTexts["book.previewDigest"].waitForExistence(timeout:10))
                let digest=app.staticTexts["book.previewDigest"].label
                app.buttons["book.export"].tap()
                XCTAssertTrue(app.alerts["Share these pages?"].waitForExistence(timeout:30))
                app.alerts.buttons["Cancel"].tap()
                let path=app.staticTexts["book.exportPath"].label
                XCTAssertFalse(path.isEmpty)
                print("DEVICE_BOOK_EXPORT \(format) \(digest) \(path)")
                let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Device generated \(format)";shot.lifetime = .keepAlways;add(shot)
            }
            app.buttons["book.export"].tap()
            XCTAssertTrue(app.alerts["Share these pages?"].waitForExistence(timeout:30))
            app.alerts.buttons.matching(identifier:"book.confirmShare").firstMatch.tap()
            let close=app.buttons["header.closeButton"].firstMatch
            XCTAssertTrue(close.waitForExistence(timeout:10))
            let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Device native share sheet";shot.lifetime = .keepAlways;add(shot)
            close.tap()
            XCTAssertTrue(app.buttons["book.export"].waitForExistence(timeout:10))
            return
        }
        mark("recap_output");let (original,before)=try exportBook(app)
        if presentation {
            for _ in 0..<2 {
                for _ in 0..<5 {if app.buttons["book.next"].isHittable {break};app.swipeUp()}
                XCTAssertTrue(app.buttons["book.next"].isHittable);app.buttons["book.next"].tap()
                XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:5));mark("recap_page")
                Thread.sleep(forTimeInterval:2)
            }
        }
        let oldBytes=try Data(contentsOf:original.appendingPathComponent("page-0001.png"))
        openBookPreview(app,format:"Feed")
        mark("instagram_output");let (_,after)=try exportBook(app)
        if presentation {
            for _ in 0..<3 {
                for _ in 0..<5 {if app.buttons["book.next"].isHittable {break};app.swipeUp()}
                XCTAssertTrue(app.buttons["book.next"].isHittable);app.buttons["book.next"].tap()
                XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:5));mark("instagram_page")
                Thread.sleep(forTimeInterval:2)
            }
        }
        let a=before["pages"] as! [[String:Any]],b=after["pages"] as! [[String:Any]]
        XCTAssertEqual(b.map{$0["text"] as! String}.joined(),"Fixture day memoryFixture visit memory")
        XCTAssertEqual(a.flatMap{$0["photos"] as! [String]},b.flatMap{$0["photos"] as! [String]});XCTAssertEqual(b.flatMap{$0["photos"] as! [String]}.count,1)
        XCTAssertEqual(try Data(contentsOf:original.appendingPathComponent("page-0001.png")),oldBytes)
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Real photo end to end magazine";shot.lifetime = .keepAlways;add(shot)
        mark("share_confirm");app.buttons["book.export"].tap()
        XCTAssertTrue(app.alerts["Share these pages?"].waitForExistence(timeout:20))
        app.alerts.buttons.matching(identifier:"book.confirmShare").firstMatch.tap()
        let close=app.buttons["header.closeButton"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout:10))
        var previous=CGRect.null,stable=0
        let settled=XCTNSPredicateExpectation(predicate:NSPredicate {_,_ in
            let frame=close.frame
            stable = close.isHittable && frame == previous ? stable+1:0;previous=frame
            return stable>=2
        },object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[settled],timeout:10),.completed);mark("share_sheet");close.tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"hittable == true"),object:app.buttons["book.export"])],timeout:10),.completed)
        XCTAssertEqual(try Data(contentsOf:original.appendingPathComponent("page-0001.png")),oldBytes)

    }

    @MainActor
    func testCandidatePhotosOriginalAndMagazineOutputs() throws {
        for name in ["ks-photo-001","ks-photo-005"] {
            let app=try bookApp();try useCandidatePhoto(app,name:name)
            app.launchEnvironment["KST_UI_TEST_BOOK_PHOTO_COUNT"]="5"
            app.launchEnvironment["KST_UI_TEST_BOOK_TEXT"]="실제 사진 배치 시험 — 日本語 中文 🙂\n"+String(repeating:"Long original diary text remains intact. ",count:90)
            app.launch();app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap()
            let (_,original)=try exportBook(app)
            openBookPreview(app,format:"Feed")
            let (_,feed)=try exportBook(app),a=original["pages"] as! [[String:Any]],b=feed["pages"] as! [[String:Any]]
            XCTAssertEqual(a.map{$0["text"] as! String}.joined(),b.map{$0["text"] as! String}.joined())
            XCTAssertEqual(a.flatMap{$0["photos"] as! [String]},b.flatMap{$0["photos"] as! [String]})
            XCTAssertEqual(b.filter{!($0["photos"] as! [String]).isEmpty}.map{($0["photos"] as! [String]).count},[1,4])
            app.terminate();app.launch();app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap();_ = try exportBook(app);app.terminate()
        }
    }


    @MainActor
    func testDiaryReaderKeepsSavedTextSeparateFromCancelledDraft() throws {
        let app=try journeyApp(count:0);app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["journey.diary"].tap();app.buttons["diary.writeDay"].tap()
        app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText("Saved memory")
        // Close the keyboard before tapping the photo control below the editor.
        XCTAssertTrue(app.buttons["diary.dismissKeyboard"].waitForExistence(timeout:3))
        app.buttons["diary.dismissKeyboard"].tap();XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertTrue(app.buttons["diary.testPhoto"].isHittable)
        app.buttons["diary.testPhoto"].tap();XCTAssertTrue(app.buttons["diary.photo.0"].waitForExistence(timeout:5))
        app.buttons["diary.save"].tap();XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5));app.buttons["diary.close"].tap()
        let record=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH 'diary.record.'")).firstMatch
        record.tap();XCTAssertTrue(app.staticTexts["diary.readingText"].waitForExistence(timeout:5))
        XCTAssertEqual(app.staticTexts["diary.readingText"].label,"Saved memory");XCTAssertFalse(app.textViews["diary.text"].exists)
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Diary saved record reader";shot.lifetime = .keepAlways;add(shot)
        app.buttons["diary.photo.0"].tap();XCTAssertTrue(app.buttons["diary.photoClose"].waitForExistence(timeout:5));app.buttons["diary.photoClose"].tap()
        XCTAssertEqual(app.staticTexts["diary.readingText"].label,"Saved memory")
        app.buttons["diary.edit"].tap();app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText(" unfinished")
        let edited=app.textViews["diary.text"].value as? String
        XCTAssertTrue(edited?.contains("Saved memory") == true && edited?.contains("unfinished") == true)
        app.buttons["diary.close"].tap();record.tap()
        XCTAssertEqual(app.staticTexts["diary.readingText"].label,"Saved memory")
        app.buttons["diary.close"].tap()
        app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH 'diary.draft.'")).firstMatch.tap()
        XCTAssertEqual(app.textViews["diary.text"].value as? String,edited)
        app.terminate();app.launch();app.buttons["tab.diary"].tap()
        app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH 'diary.draft.'")).firstMatch.tap()
        XCTAssertEqual(app.textViews["diary.text"].value as? String,edited)
        XCTAssertTrue(app.buttons["diary.photo.0"].waitForExistence(timeout:5))
    }

    @MainActor
    func testMagazineExportSeparatesPhotosAndPreservesOriginalText() throws {
        let app=try bookApp();app.launchEnvironment["KST_UI_TEST_BOOK_PHOTO_COUNT"]="9"
        app.launch();app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap()
        XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10))
        let (_,original)=try exportBook(app)
        openBookPreview(app,format:"Feed")
        let (_,feed)=try exportBook(app),pages=feed["pages"] as! [[String:Any]]
        XCTAssertEqual(pages.filter{!($0["photos"] as! [String]).isEmpty}.map{($0["photos"] as! [String]).count},[1,4,4])
        XCTAssertTrue(pages.allSatisfy{($0["photos"] as! [String]).isEmpty || ($0["text"] as! String).isEmpty})
        let before=original["pages"] as! [[String:Any]]
        XCTAssertEqual(pages.map{$0["text"] as! String}.joined(),before.map{$0["text"] as! String}.joined())
        XCTAssertEqual(pages.flatMap{$0["photos"] as! [String]},before.flatMap{$0["photos"] as! [String]})
        app.buttons["book.next"].tap();XCTAssertTrue(app.staticTexts["book.recordHeading"].waitForExistence(timeout:5))
        _ = try exportBook(app)
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Magazine photo preview";shot.lifetime = .keepAlways;add(shot)
    }

    @MainActor
    func testDiaryToExplicitCompletionAndMagazineShare() throws {
        let app=try journeyApp(count:1);app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap()
        app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH 'plan.row.'")).firstMatch.tap()
        app.buttons["journey.visitDiary"].tap();app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText("Visit memory")
        app.buttons["diary.testPhoto"].tap();XCTAssertTrue(app.buttons["diary.photo.0"].waitForExistence(timeout:5))
        app.buttons["diary.save"].tap();XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5));app.buttons["diary.close"].tap()
        app.buttons["journey.day"].tap();app.buttons["journey.diary"].tap();app.buttons["diary.writeDay"].tap()
        app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText("Whole day memory")
        app.buttons["diary.close"].tap();app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH 'diary.draft.'")).firstMatch.tap()
        XCTAssertEqual(app.textViews["diary.text"].value as? String,"Whole day memory")
        app.buttons["diary.save"].tap();XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5));app.buttons["diary.close"].tap()
        app.terminate();app.launch();app.buttons["tab.book"].tap();XCTAssertTrue(app.staticTexts["empty.book"].waitForExistence(timeout:5))
        app.navigationBars.buttons.firstMatch.tap();app.buttons["tab.trip"].tap();app.buttons["trip.complete.Alpha"].tap();app.alerts.buttons["Cancel"].tap()
        XCTAssertFalse(app.staticTexts["trip.completed.Alpha"].exists)
        app.buttons["trip.complete.Alpha"].tap();app.alerts.buttons["Complete trip"].tap();XCTAssertTrue(app.staticTexts["trip.completed.Alpha"].waitForExistence(timeout:5))
        app.navigationBars.buttons.firstMatch.tap();app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap()
        let (_,original)=try exportBook(app)
        XCTAssertEqual((original["pages"] as! [[String:Any]]).map{$0["text"] as! String}.joined(),"Whole day memoryVisit memory")
        openBookPreview(app,format:"Feed");let (_,feed)=try exportBook(app)
        XCTAssertEqual((feed["pages"] as! [[String:Any]]).flatMap{$0["photos"] as! [String]}.count,1)
        XCTAssertEqual((feed["pages"] as! [[String:Any]]).map{$0["text"] as! String}.joined(),"Whole day memoryVisit memory")
    }

    @MainActor
    func testMissingPhotoIsRenderFailureAndRetryKeepsSavedRecords() throws {
        let app=try bookApp();app.launch();app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap()
        let (folder,manifest)=try exportBook(app)
        let relative=try XCTUnwrap((manifest["pages"] as! [[String:Any]]).flatMap{$0["photos"] as! [String]}.first)
        let root=folder.deletingLastPathComponent().deletingLastPathComponent()
        guard root.lastPathComponent == app.launchEnvironment["KST_UI_TEST_STORAGE_ID"],root.path.contains("/KSTUITests/") else {XCTFail("Expected isolated fixture root");return}
        let photo=root.appendingPathComponent(relative),bytes=try Data(contentsOf:photo),before=app.staticTexts["book.digest"].label
        try FileManager.default.removeItem(at:photo)
        defer {try? bytes.write(to:photo)}
        app.buttons["book.next"].tap();XCTAssertTrue(app.staticTexts["book.error"].waitForExistence(timeout:10))
        XCTAssertFalse(app.staticTexts["book.empty"].exists);XCTAssertFalse(app.buttons["book.page"].exists)
        app.buttons["book.export"].tap();XCTAssertTrue(app.staticTexts["book.error"].waitForExistence(timeout:10));XCTAssertFalse(app.alerts["Share these pages?"].exists)
        XCTAssertFalse(app.staticTexts["book.exportVerified"].exists)
        try bytes.write(to:photo)
        app.buttons["book.retry"].tap();XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10))
        _ = try exportBook(app);XCTAssertEqual(app.staticTexts["book.digest"].label,before)
    }

    @MainActor
    func testRepresentativePhotoTrashRestoreAndPermanentDelete() throws {
        try representativePhotoTrashJourney(presentation:false)
    }

    @MainActor
    func testPresentationRepresentativePhotoTrash() throws {
        try representativePhotoTrashJourney(presentation:true)
    }

    @MainActor
    private func representativePhotoTrashJourney(presentation:Bool) throws {
        func mark(_ name:String) {
            guard presentation else {return}
            print("PRESENTATION_MARKER \(name) \(Date().timeIntervalSince1970)")
            Thread.sleep(forTimeInterval:2)
        }
        let app=try tripApp()
        if presentation {try useCandidatePhoto(app,name:"ks-photo-003")}
        app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["trip.add"].tap()
        XCTAssertTrue(app.buttons["plan.kind"].waitForExistence(timeout:5));app.buttons["plan.kind"].tap();app.buttons["Test category"].tap()
        app.textFields["plan.store"].tap();app.textFields["plan.store"].typeText("Offline photo visit")
        app.buttons["plan.save"].tap();XCTAssertTrue(app.staticTexts["plan.saved"].waitForExistence(timeout:5));app.buttons["plan.done"].tap()
        let row=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH 'plan.row.'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout:5));row.tap()
        XCTAssertFalse(app.staticTexts["trip.unscheduled"].exists)
        XCTAssertTrue(app.staticTexts["Time undecided"].firstMatch.exists)
        XCTAssertTrue(app.buttons["plan.testPhoto"].waitForExistence(timeout:5));app.buttons["plan.testPhoto"].tap()
        XCTAssertTrue(app.images["plan.photo"].waitForExistence(timeout:10))
        mark("representative_before")
        let first=app.images["plan.photo"].value as? String
        app.buttons["plan.testPhoto"].tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"value != %@",first ?? ""),object:app.images["plan.photo"])],timeout:10),.completed)
        let second=app.images["plan.photo"].value as? String
        mark("representative_replaced")
        app.scrollViews["journey.detail"].swipeUp()
        XCTAssertTrue(app.buttons["journey.delete"].isHittable);app.buttons["journey.delete"].tap();app.alerts.buttons["Move to Trash"].tap()
        app.buttons["trip.trash"].tap()
        XCTAssertTrue(app.images["plan.photo"].waitForExistence(timeout:5));XCTAssertEqual(app.images["plan.photo"].value as? String,second)
        mark("trash_photo")
        app.buttons["trash.restore"].tap();XCTAssertTrue(app.staticTexts["trash.empty"].waitForExistence(timeout:5))
        app.buttons["trash.close"].tap()
        XCTAssertTrue(app.scrollViews["journey.overview"].waitForExistence(timeout:5))
        for _ in 0..<4 {
            if row.isHittable {break}
            app.scrollViews["journey.overview"].swipeDown()
        }
        XCTAssertTrue(row.isHittable)
        row.tap()
        XCTAssertTrue(app.scrollViews["journey.detail"].waitForExistence(timeout:5))
        XCTAssertTrue(app.images["plan.photo"].waitForExistence(timeout:5));XCTAssertEqual(app.images["plan.photo"].value as? String,second)
        mark("restored_photo")
        app.scrollViews["journey.detail"].swipeUp();app.buttons["journey.delete"].tap();app.alerts.buttons["Move to Trash"].tap()
        app.buttons["trip.trash"].tap();app.buttons["trash.delete"].tap();app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["trash.restore"].exists)
        app.buttons["trash.delete"].tap();app.alerts.buttons["Delete Permanently"].tap()
        XCTAssertTrue(app.staticTexts["trash.empty"].waitForExistence(timeout:5))
        app.terminate();app.launch();app.buttons["tab.trip"].tap();app.buttons["trip.trash"].tap()
        XCTAssertTrue(app.staticTexts["trash.empty"].waitForExistence(timeout:5))
    }

    @MainActor
    func testRepresentativePhotoCancelInterruptionAndSaveRetry() throws {
        let app=try journeyApp(count:1)
        app.launchEnvironment["KST_UI_TEST_FAIL_DELETION"]="1"
        app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap()
        let row=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH 'plan.row.'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout:5));row.tap();app.buttons["plan.testPhoto"].tap()
        XCTAssertTrue(app.staticTexts["trip.error"].waitForExistence(timeout:5))
        XCTAssertFalse(app.images["plan.photo"].exists)
        app.buttons["trip.retry"].tap()
        XCTAssertTrue(app.images["plan.photo"].waitForExistence(timeout:10));let original=app.images["plan.photo"].value as? String
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Representative photo after retry";shot.lifetime = .keepAlways;add(shot)
        app.terminate();app.launchEnvironment.removeValue(forKey:"KST_UI_TEST_FAIL_DELETION")
        app.launchEnvironment["KST_UI_TEST_PLAN_PHOTO_DELAY"]="6000000000"
        app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();row.tap()
        XCTAssertTrue(app.images["plan.photo"].waitForExistence(timeout:5));XCTAssertEqual(app.images["plan.photo"].value as? String,original)
        app.buttons["plan.testPhoto"].tap();XCTAssertTrue(app.buttons["plan.cancelPhoto"].waitForExistence(timeout:5))
        let day=app.staticTexts["trip.selectedDate"].label
        app.buttons["journey.calendar"].tap()
        XCTAssertTrue(app.buttons["plan.cancelPhoto"].exists)
        XCTAssertEqual(app.staticTexts["trip.selectedDate"].label,day)
        XCTAssertEqual(app.images["plan.photo"].value as? String,original)
        app.buttons["plan.cancelPhoto"].tap()
        XCTAssertTrue(app.buttons["plan.cancelPhoto"].waitForNonExistence(timeout:10))
        XCTAssertEqual(app.images["plan.photo"].value as? String,original)
        app.buttons["journey.calendar"].tap()
        XCTAssertTrue(app.buttons["Alpha"].waitForExistence(timeout:5));app.buttons["Alpha"].tap();row.tap()
        XCTAssertTrue(app.images["plan.photo"].waitForExistence(timeout:5));XCTAssertEqual(app.images["plan.photo"].value as? String,original)
        app.buttons["plan.testPhoto"].tap();XCTAssertTrue(app.buttons["plan.cancelPhoto"].waitForExistence(timeout:5));app.terminate()
        app.launchEnvironment.removeValue(forKey:"KST_UI_TEST_PLAN_PHOTO_DELAY")
        app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();row.tap()
        XCTAssertTrue(app.images["plan.photo"].waitForExistence(timeout:5));XCTAssertEqual(app.images["plan.photo"].value as? String,original)
        app.buttons["plan.testPhoto"].tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"value != %@",original ?? ""),object:app.images["plan.photo"])],timeout:10),.completed)
    }

    @MainActor
    func testPrivateRestoreReopensBookAndPreservesPhotosAfterRelaunch() throws {
        let app=try bookApp();app.launchEnvironment["KST_UI_TEST_PRIVATE_RESTORE"]="1"
        app.launch()
        XCTAssertTrue(app.buttons["tab.book"].waitForExistence(timeout:30))
        app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap()
        XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10))
        let before=app.staticTexts["book.digest"].label
        let (folder,manifest)=try exportBook(app)
        XCTAssertFalse((manifest["pages"] as! [[String:Any]]).flatMap{$0["photos"] as! [String]}.isEmpty)
        let root=folder.deletingLastPathComponent().deletingLastPathComponent()
        XCTAssertTrue(FileManager.default.fileExists(atPath:root.appendingPathComponent("restore-active.json").path))
        app.terminate();app.launchEnvironment.removeValue(forKey:"KST_UI_TEST_PRIVATE_RESTORE");app.launch()
        XCTAssertTrue(app.buttons["tab.book"].waitForExistence(timeout:10))
        app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap()
        XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10))
        XCTAssertEqual(app.staticTexts["book.digest"].label,before)
    }

    @MainActor
    private func tapBookToggle(_ app:XCUIApplication,_ id:String,expected:String) {
        let toggle=app.switches[id]
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:toggle)],timeout:10),.completed)
        for _ in 0..<4 {
            let viewport=app.scrollViews.firstMatch.frame.intersection(app.frame).insetBy(dx:0,dy:30)
            if toggle.isHittable && viewport.contains(toggle.frame) {break}
            app.swipeUp()
        }
        XCTAssertTrue(toggle.isHittable)
        toggle.coordinate(withNormalizedOffset:CGVector(dx:0.9,dy:0.5)).tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@",expected),object:toggle)],timeout:5),.completed)
    }
    @MainActor
    func testBookSystemShareCancelAndInterruptedExportKeepSavedRecords() throws {
        let app=try bookApp();app.launchEnvironment["KST_UI_TEST_BOOK_DELAY"]="1"
        app.launch();app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap()
        XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10));let before=app.staticTexts["book.digest"].label
        let (folder,_)=try exportBook(app),file=folder.appendingPathComponent("page-0001.png"),original=try Data(contentsOf:file)
        app.buttons["book.export"].tap();XCTAssertTrue(app.alerts["Share these pages?"].waitForExistence(timeout:20));app.alerts.buttons.matching(identifier:"book.confirmShare").firstMatch.tap()
        let close=app.buttons["header.closeButton"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout:10))
        var previous=CGRect.null,stable=0
        let settled=XCTNSPredicateExpectation(predicate:NSPredicate {_,_ in
            let frame=close.frame
            stable = close.isHittable && frame == previous ? stable+1:0;previous=frame
            return stable>=2
        },object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[settled],timeout:10),.completed);close.tap()
        let returned=XCTNSPredicateExpectation(predicate:NSPredicate(format:"hittable == true"),object:app.buttons["book.export"])
        XCTAssertEqual(XCTWaiter.wait(for:[returned],timeout:10),.completed)
        app.buttons["book.export"].tap();XCTAssertTrue(app.buttons["book.cancel"].waitForExistence(timeout:3));app.terminate()
        app.launch();app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap();XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10))
        XCTAssertEqual(app.staticTexts["book.digest"].label,before);XCTAssertFalse(app.staticTexts["book.exportPath"].exists)
        XCTAssertEqual(try Data(contentsOf:file),original)
        _ = try exportBook(app);XCTAssertEqual(app.staticTexts["book.digest"].label,before)
    }
    @MainActor
    func testBookLatestSavedEditRefreshesAndOldPNGRemainsFixed() throws {
        let app=try bookApp();app.launch();app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap()
        XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10))
        let (old,_) = try exportBook(app),oldFile=old.appendingPathComponent("page-0002.png"),oldBytes=try Data(contentsOf:oldFile)
        app.navigationBars.buttons.firstMatch.tap();app.buttons["tab.diary"].tap()
        XCTAssertTrue(app.buttons["diary.writeDay"].waitForExistence(timeout:5));app.buttons["diary.writeDay"].tap()
        XCTAssertTrue(app.textViews["diary.text"].waitForExistence(timeout:5));app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText(" Latest saved marker ")
        app.buttons["diary.save"].tap();XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5));app.buttons["diary.close"].tap()
        app.navigationBars.buttons.firstMatch.tap();app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap()
        XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10))
        let (_,latest)=try exportBook(app),pages=latest["pages"] as! [[String:Any]]
        XCTAssertTrue(pages.map{$0["text"] as! String}.joined().contains("Latest saved marker"))
        XCTAssertEqual(try Data(contentsOf:oldFile),oldBytes)
    }
    @MainActor
    func testBookLongMultilingualContentPhotosPagingAndEmptyTrip() throws {
        let app=try bookApp(),text=String(repeating:"English 日本語 简体中文 繁體中文 한국어 👨‍👩‍👧‍👦\n",count:200)
        app.launchEnvironment["KST_UI_TEST_BOOK_TEXT"]=text;app.launchEnvironment["KST_UI_TEST_BOOK_PHOTO_COUNT"]="12"
        app.launch();app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap();XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10))
        app.buttons["book.page"].swipeLeft();openBookText(app);XCTAssertTrue(app.staticTexts["book.readingText"].waitForExistence(timeout:5))
        XCTAssertTrue(app.staticTexts["book.pageCount"].label.hasPrefix("Page 2 "))
        app.buttons["book.page"].swipeRight();XCTAssertFalse(app.buttons["book.previous"].isEnabled)
        for (format,height) in [("Original",1440),("Story",1920),("Feed",1350)] {
            openBookPreview(app,format:format)
            let (_,manifest)=try exportBook(app),pages=manifest["pages"] as! [[String:Any]]
            XCTAssertEqual(manifest["height"] as? Int,height)
            XCTAssertEqual(pages.map{$0["text"] as! String}.joined(),text+"Live record"+"Deleted record")
            XCTAssertEqual(pages.flatMap{$0["photos"] as! [String]}.count,12)
        }
        let empty=try bookApp();empty.launchEnvironment.removeValue(forKey:"KST_UI_TEST_BOOK");app.terminate();empty.launch()
        empty.buttons["tab.book"].tap();empty.buttons["book.trip.Alpha"].tap()
        XCTAssertTrue(empty.staticTexts["book.empty"].waitForExistence(timeout:5));XCTAssertFalse(empty.buttons["book.export"].exists)
    }
    @MainActor
    private func openBookText(_ app:XCUIApplication) {
        let heading=app.buttons["book.readText"]
        XCTAssertTrue(heading.waitForExistence(timeout: 10))
        let scroll=app.scrollViews["book.scroll"]
        for _ in 0..<12 {
            if heading.isHittable && heading.frame.midY > scroll.frame.minY && heading.frame.midY < app.buttons["book.previous"].frame.minY {break}
            let upward=heading.frame.midY >= app.buttons["book.previous"].frame.minY
            scroll.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:upward ? 0.7:0.3)).press(forDuration:0.05,thenDragTo:scroll.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:upward ? 0.3:0.7)))
        }
        XCTAssertTrue(heading.isHittable);heading.tap()
    }

    @MainActor
    private func openBookPreview(_ app:XCUIApplication,format:String?=nil) {
        let settings=app.buttons["book.outputSettings"]
        XCTAssertTrue(settings.waitForExistence(timeout:5));settings.tap()
        if let format {
            let button=app.segmentedControls.buttons[format]
            XCTAssertTrue(button.waitForExistence(timeout:5));button.tap()
            XCTAssertTrue(button.isSelected)
        }
        app.buttons["book.preview"].tap()
        XCTAssertTrue(app.buttons["book.export"].waitForExistence(timeout:10))
        XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10))
    }

    @MainActor
    private func exportBook(_ app:XCUIApplication) throws -> (URL,[String:Any]) {
        if !app.buttons["book.export"].exists {openBookPreview(app)}
        let ready=XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:app.buttons["book.export"])
        XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:10),.completed)
        XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10))
        XCTAssertTrue(app.staticTexts["book.previewDigest"].waitForExistence(timeout:5))
        let preview=app.staticTexts["book.previewDigest"].label
        let index=try XCTUnwrap(Int(app.staticTexts["book.pageCount"].label.split(separator:" ")[1]))-1
        let export=app.buttons["book.export"]
        for _ in 0..<5 {
            if export.isHittable && export.frame.maxY < app.buttons["tab.book"].frame.minY {break}
            app.scrollViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(export.isHittable)
        export.tap();XCTAssertTrue(app.alerts["Share these pages?"].waitForExistence(timeout:30),app.debugDescription)
        XCTAssertTrue(app.alerts.staticTexts.allElementsBoundByIndex.map(\.label).joined().contains("Plan memos: 0"),app.alerts.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator:" | "))
        app.alerts.buttons["Cancel"].tap()
        let folder=URL(fileURLWithPath:app.staticTexts["book.exportPath"].label)
        let evidence=try XCTUnwrap(app.staticTexts["book.exportEvidence"].label.data(using:.utf8))
        let payload=try XCTUnwrap(JSONSerialization.jsonObject(with:evidence) as? [String:Any])
        let manifest=try XCTUnwrap(payload["manifest"] as? [String:Any])
        let files=try XCTUnwrap(manifest["files"] as? [String])
        let checks=try XCTUnwrap(payload["checks"] as? [[String:Any]])
        XCTAssertFalse(files.isEmpty);XCTAssertEqual(files.count,checks.count)
        let currentCheck=try XCTUnwrap(checks.indices.contains(index) ? checks[index]:nil)
        XCTAssertEqual(currentCheck["sha256"] as? String,preview)
        for check in checks {
            XCTAssertEqual(check["width"] as? Int,manifest["width"] as? Int)
            XCTAssertEqual(check["height"] as? Int,manifest["height"] as? Int)
        }
        let attachment=XCTAttachment(data:evidence,uniformTypeIdentifier:"public.json")
        attachment.name="Written PNG evidence";attachment.lifetime = .keepAlways;add(attachment)
        #if targetEnvironment(simulator)
        let diskManifest=try JSONSerialization.jsonObject(with:Data(contentsOf:folder.appendingPathComponent("test-manifest.json"))) as! [String:Any]
        XCTAssertEqual(diskManifest["files"] as? [String],files)
        XCTAssertEqual(SHA256.hash(data:try Data(contentsOf:URL(fileURLWithPath:files[index]))).map{String(format:"%02x",$0)}.joined(),preview)
        for file in files {
            let data=try Data(contentsOf:URL(fileURLWithPath:file))
            let source=try XCTUnwrap(CGImageSourceCreateWithData(data as CFData,nil))
            XCTAssertNotNil(CGImageSourceCreateImageAtIndex(source,0,nil))
            let props=try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any])
            XCTAssertEqual(props[kCGImagePropertyPixelWidth] as? Int,manifest["width"] as? Int)
            XCTAssertEqual(props[kCGImagePropertyPixelHeight] as? Int,manifest["height"] as? Int)
        }
        #endif
        print("BOOK_TEST_EXPORT "+folder.path)
        return (folder,manifest)
    }
    @MainActor
    func testBookAllFormatsPrivacyAndPreviousFilesRemainUnchanged() throws {
        let app=try bookApp();app.launch();app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap()
        XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10))
        let before=app.staticTexts["book.digest"].label
        let (original,manifest)=try exportBook(app)
        let oldFile=original.appendingPathComponent("page-0001.png"),oldData=try Data(contentsOf:oldFile)
        let pages=manifest["pages"] as! [[String:Any]]
        XCTAssertEqual(pages.flatMap{$0["photos"] as! [String]}.count,3)
        XCTAssertTrue(pages.allSatisfy{($0["address"] as! String).isEmpty})
        XCTAssertTrue(pages.contains{$0["deleted"] as? Bool == true})
        XCTAssertTrue(pages.map{$0["text"] as! String}.joined().contains("Deleted record"))
        app.buttons["book.outputSettings"].tap()
        for id in ["book.includePhotos","book.includeText","book.includeStore"] {
            tapBookToggle(app,id,expected:"0")
        }
        tapBookToggle(app,"book.includeAddress",expected:"1")
        for (label,height) in [("Story",1920),("Feed",1350)] {
            if !app.buttons["book.preview"].exists {app.buttons["book.outputSettings"].tap()}
            app.segmentedControls.buttons[label].tap();app.buttons["book.preview"].tap()
            let (_,filtered)=try exportBook(app)
            XCTAssertEqual(filtered["height"] as? Int,height)
            let records=filtered["pages"] as! [[String:Any]]
            XCTAssertTrue(records.allSatisfy{($0["photos"] as! [String]).isEmpty && ($0["text"] as! String).isEmpty && ($0["store"] as! String).isEmpty})
            XCTAssertTrue(records.contains{$0["address"] as? String == "Offline address"})
            XCTAssertFalse(String(data:try JSONSerialization.data(withJSONObject:filtered),encoding:.utf8)!.contains("Memo 0"))
        }
        XCTAssertEqual(try Data(contentsOf:oldFile),oldData)
        XCTAssertEqual(app.staticTexts["book.digest"].label,before)
    }
    @MainActor
    func testBookExportPartialFailureAndCancellationRetryPreserveRecords() throws {
        let app=try bookApp();app.launchEnvironment["KST_UI_TEST_BOOK_FAIL"]="1";app.launchEnvironment["KST_UI_TEST_BOOK_DELAY"]="1"
        app.launch();app.buttons["tab.book"].tap();app.buttons["book.trip.Alpha"].tap()
        XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10));let before=app.staticTexts["book.digest"].label
        openBookPreview(app)
        app.buttons["book.export"].tap();XCTAssertTrue(app.staticTexts["book.error"].waitForExistence(timeout:10))
        XCTAssertFalse(app.alerts.firstMatch.exists);XCTAssertFalse(app.staticTexts["book.exportPath"].exists)
        app.buttons["book.export"].tap();XCTAssertTrue(app.buttons["book.cancel"].waitForExistence(timeout:3));app.buttons["book.cancel"].tap()
        XCTAssertTrue(app.staticTexts["book.error"].waitForExistence(timeout:5));XCTAssertFalse(app.staticTexts["book.exportPath"].exists)
        _ = try exportBook(app);XCTAssertEqual(app.staticTexts["book.digest"].label,before)
    }
    @MainActor
    func bookApp() throws -> XCUIApplication {
        let app=try journeyApp(count:2)
        var catalog=try JSONSerialization.jsonObject(with:Data(base64Encoded:app.launchEnvironment["KST_UI_TEST_TRIPS"]!)!) as! [String:Any]
        var trips=catalog["trips"] as! [[String:Any]];trips[0]["completedAt"]=1793628000;catalog["trips"]=trips
        app.launchEnvironment["KST_UI_TEST_TRIPS"]=try JSONSerialization.data(withJSONObject:catalog).base64EncodedString()
        app.launchEnvironment["KST_UI_TEST_BOOK"]="1"
        return app
    }
    @MainActor
    func testBookCompletedRecordsPreviewPrivacyAndCancel() throws {
        let app=try bookApp();app.launch();app.buttons["tab.book"].tap()
        XCTAssertTrue(app.buttons["book.trip.Alpha"].waitForExistence(timeout:5));XCTAssertFalse(app.buttons["book.trip.Beta"].exists)
        app.buttons["book.trip.Alpha"].tap();XCTAssertTrue(app.buttons["book.page"].waitForExistence(timeout:10))
        XCTAssertFalse(app.buttons["book.previous"].isEnabled)
        app.buttons["book.next"].tap();openBookText(app);XCTAssertTrue(app.staticTexts["book.readingText"].waitForExistence(timeout:5))
        XCTAssertTrue(app.staticTexts["book.readingText"].label.contains("Day record"))
        openBookPreview(app)
        app.buttons["book.export"].tap();XCTAssertTrue(app.alerts["Share these pages?"].waitForExistence(timeout:20))
        XCTAssertTrue(app.alerts.staticTexts.firstMatch.label.contains("Share"))
        app.alerts.buttons["Cancel"].tap();XCTAssertTrue(app.buttons["book.page"].exists)
        XCTAssertTrue(app.staticTexts["book.exportVerified"].exists)
    }
    @MainActor
    func learningApp() throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["KST_UI_TEST_STORAGE_ID"] = UUID().uuidString
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 180)).image { context in
            UIColor.white.setFill(); context.fill(CGRect(x: 0, y: 0, width: 300, height: 180))
            ("시험 간판" as NSString).draw(at: CGPoint(x: 40, y: 70), withAttributes: [.font: UIFont.systemFont(ofSize: 30), .foregroundColor: UIColor.black])
        }.pngData()!
        if name.contains("HarmonyScreenMatrix") {let asset=XCTAttachment(data:photo,uniformTypeIdentifier:"public.png");asset.name="Harmony comparison fixture";asset.lifetime = .keepAlways;add(asset)}
        let hash = SHA256.hash(data: photo).map { String(format: "%02x", $0) }.joined()
        let signs: [[String: Any]] = (0..<5).map { i in [
            "id": "s\(i)", "kindID": "test-kind", "sourceVersion": 1, "korean": "시험 \(i)", "reviewed": true,
            "rightsReference": "synthetic-test", "reviewReference": "synthetic-test",
            "photo": ["path": "fixture.png", "sha256": hash, "focus": ["x": 0.1, "y": 0.1, "width": 0.8, "height": 0.8]],
            "translations": ["en", "ja", "zh-Hans", "zh-Hant"].map { locale in ["locale": locale, "sourceVersion": 1, "reviewed": true, "meaning": "Meaning \(i) \(locale)", "context": "Synthetic context"] }
        ] }
        let manifest: [String: Any] = ["schemaVersion": 1, "id": "ui-test", "version": 1, "testOnly": true,
            "kinds": [["id": "test-kind", "reviewed": true]], "signs": signs, "questions": []]
        app.launchEnvironment["KST_UI_TEST_MANIFEST"] = try JSONSerialization.data(withJSONObject: manifest).base64EncodedString()
        app.launchEnvironment["KST_UI_TEST_PHOTO"] = photo.base64EncodedString()
        return app
    }

    @MainActor
    func quizApp() throws -> XCUIApplication {
        let app=try learningApp()
        let data=Data(base64Encoded:app.launchEnvironment["KST_UI_TEST_MANIFEST"]!)!
        var manifest=try JSONSerialization.jsonObject(with:data) as! [String:Any]
        manifest["questions"] = [["id":"q0","signID":"s0","sourceVersion":1,"reviewed":true,"translations": ["en","ja","zh-Hans","zh-Hant"].map { locale in
            ["locale":locale,"sourceVersion":1,"reviewed":true,"prompt":"Synthetic question", "hint":"Synthetic hint", "explanation":"Synthetic explanation", "choices":(0..<5).map { ["id":"s\($0)","text":"Synthetic option \($0)","correct":$0 == 0] }] as [String:Any]
        }]]
        app.launchEnvironment["KST_UI_TEST_MANIFEST"]=try JSONSerialization.data(withJSONObject:manifest).base64EncodedString()
        return app
    }
    @MainActor
    func testLearnInkCompactFailureAndBrowse() throws {
        for size in ["320x480", "375x560", "390x720"] {
            let app = try learningApp()
            app.launchEnvironment["KST_UI_TEST_LEARN_SIZE"] = size
            app.launchEnvironment["KST_UI_TEST_FAIL_LEARNING_COMMIT"] = "3"
            var manifest = try JSONSerialization.jsonObject(with: Data(base64Encoded: app.launchEnvironment["KST_UI_TEST_MANIFEST"]!)!) as! [String: Any]
            var signs = manifest["signs"] as! [[String: Any]]
            var translations = signs[0]["translations"] as! [[String: Any]]
            translations[0]["meaning"] = String(repeating: "A longer translated meaning. ", count: 8)
            signs[0]["translations"] = translations; manifest["signs"] = signs
            app.launchEnvironment["KST_UI_TEST_MANIFEST"] = try JSONSerialization.data(withJSONObject: manifest).base64EncodedString()
            app.launch(); app.buttons["tab.learn"].tap()
            XCTAssertTrue(app.buttons["learning.status.new"].waitForExistence(timeout: 5))
            let home = XCTAttachment(screenshot: app.screenshot()); home.name = "Learn home " + size; home.lifetime = .keepAlways; add(home)
            app.buttons["learning.status.new"].tap()
            XCTAssertTrue(app.buttons["learning.browse.s0"].waitForExistence(timeout: 5))
            app.buttons["learning.browse.s0"].tap()
            XCTAssertTrue(app.staticTexts["시험 0"].waitForExistence(timeout: 5))
            app.buttons["learning.inspect.close"].tap(); app.buttons["learning.collection.close"].tap()
            XCTAssertEqual(app.buttons["learning.status.new"].value as? String, "5")
            for _ in 0..<5 { if app.buttons["learning.start"].isHittable { break }; app.swipeUp() }
            XCTAssertTrue(app.buttons["learning.start"].isHittable); app.buttons["learning.start"].tap()
            XCTAssertTrue(app.otherElements["learning.card"].waitForExistence(timeout: 5)); app.otherElements["learning.card"].tap()
            XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5))
            for _ in 0..<8 { if app.buttons["learning.rate.know"].isHittable { break }; app.swipeUp() }
            XCTAssertTrue(app.buttons["learning.rate.know"].isHittable); app.buttons["learning.rate.know"].tap()
            XCTAssertTrue(app.staticTexts["learning.error"].waitForExistence(timeout: 5))
            for _ in 0..<5 { if app.buttons["learning.retry"].isHittable { break }; app.swipeUp() }
            XCTAssertTrue(app.buttons["learning.retry"].isHittable)
            let failure = XCTAttachment(screenshot: app.screenshot()); failure.name = "Learn failure " + size; failure.lifetime = .keepAlways; add(failure)
            app.buttons["learning.retry"].tap()
            XCTAssertTrue(app.buttons["learning.undo"].waitForExistence(timeout: 5))
            app.buttons["learning.leave"].tap(); app.buttons["tab.learn"].tap()
            XCTAssertEqual(app.staticTexts["learning.korean"].label, "시험 1")
            app.terminate()
        }
    }

    @MainActor
    func testLearnInkHomeRevealButtonsAndUndo() throws {
        let app = try learningApp(); app.launch(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.status.new"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["learning.status.new"].value as? String, "5")
        let preview = app.descendants(matching: .any)["learning.nextCard"]
        XCTAssertTrue(preview.exists)
        XCTAssertEqual(preview.label, "시험 0")
        app.buttons["learning.start"].tap()
        XCTAssertTrue(app.otherElements["learning.card"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["learning.rate.know"].exists)
        XCTAssertTrue(app.staticTexts["0 / 5"].exists)
        app.otherElements["learning.card"].tap()
        XCTAssertTrue(app.buttons["learning.rate.know"].waitForExistence(timeout: 5))
        app.buttons["learning.rate.know"].tap()
        XCTAssertTrue(app.buttons["learning.undo"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.tally.know"].label, "1")
        XCTAssertEqual(app.buttons["learning.undo"].value as? String, "s0")
        XCTAssertTrue(app.staticTexts["1 / 5"].exists)
        // The common navigation occupies the bottom edge; scroll the actual control above it before tapping.
        for _ in 0..<6 {
            if app.buttons["learning.undo"].isHittable && app.buttons["learning.undo"].frame.maxY < app.buttons["tab.learn"].frame.minY {break}
            app.scrollViews.firstMatch.swipeUp()
        }
        XCTAssertLessThan(app.buttons["learning.undo"].frame.maxY,app.buttons["tab.learn"].frame.minY)
        app.buttons["learning.undo"].tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.tally.know"].label, "0")
        XCTAssertTrue(app.staticTexts["0 / 5"].exists)
        app.buttons["learning.leave"].tap(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.rate.know"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.meaning"].label, "Meaning 0 en")
    }

    @MainActor
    func testQuizInsufficientContentKeepsFourChoices() throws {
        for missingPhotos in [true, false] {
            let app = try quizApp()
            var manifest = try JSONSerialization.jsonObject(with: Data(base64Encoded: app.launchEnvironment["KST_UI_TEST_MANIFEST"]!)!) as! [String: Any]
            if missingPhotos {
                manifest["signs"] = Array((manifest["signs"] as! [[String: Any]]).prefix(3))
            } else { manifest["questions"] = [] }
            app.launchEnvironment["KST_UI_TEST_MANIFEST"] = try JSONSerialization.data(withJSONObject: manifest).base64EncodedString()
            app.launch(); app.buttons["tab.quiz"].tap();openQuizSettings(app)
            XCTAssertTrue(app.buttons["quiz.start"].waitForExistence(timeout: 5))
            app.segmentedControls.buttons["4"].tap()
            XCTAssertTrue(app.staticTexts["quiz.availabilityError"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["quiz.start"].isEnabled)
            XCTAssertEqual(app.staticTexts["quiz.availabilityError"].label, missingPhotos ? "Not enough usable photos for this choice count." : "No reviewed questions with enough choices in this scope.")
            XCTAssertFalse(app.buttons["quiz.next"].exists)
            XCTAssertFalse(app.buttons["quiz.option.s0"].exists)
            XCTAssertTrue(app.segmentedControls.buttons["4"].isSelected)
            app.buttons["quiz.settings.close"].tap()
            XCTAssertEqual(app.staticTexts["quiz.history"].label, "Completed rounds: 0")
            app.terminate()
        }
    }

    @MainActor
    func testQuizInkSettingsFeedbackZoomAndReplay() throws {
        let app = try quizApp(); app.launch(); app.buttons["tab.quiz"].tap();openQuizSettings(app)
        XCTAssertTrue(app.buttons["quiz.settings.close"].waitForExistence(timeout: 5))
        app.segmentedControls.buttons["4"].tap(); app.buttons["quiz.start"].tap()
        XCTAssertTrue(app.buttons["quiz.option.s0"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["quiz.option.s0"].label.hasPrefix("Option "), app.buttons["quiz.option.s0"].label)
        app.buttons["quiz.zoom.s0"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["quiz.zoom.photo"].waitForExistence(timeout: 5))
        let enlarged = XCTAttachment(screenshot: app.screenshot()); enlarged.name = "Quiz focused photo zoom"; enlarged.lifetime = .keepAlways; add(enlarged)
        app.buttons["learning.zoom.close"].tap()
        XCTAssertFalse(app.staticTexts["quiz.hint"].exists)
        XCTAssertFalse(app.buttons["quiz.next"].exists)
        app.buttons["quiz.option.s0"].press(forDuration: 0.7)
        XCTAssertFalse(app.descendants(matching: .any)["quiz.zoom.photo"].exists)
        XCTAssertFalse(app.buttons["quiz.next"].exists)
        let wrong = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND identifier != %@", "quiz.option.", "quiz.option.s0")).firstMatch
        wrong.tap()
        XCTAssertTrue(app.staticTexts["quiz.hint"].waitForExistence(timeout: 5))
        XCTAssertFalse(wrong.isEnabled)
        XCTAssertGreaterThan(app.staticTexts["quiz.hint"].frame.minY, app.buttons["quiz.option.s0"].frame.maxY)
        app.buttons["quiz.option.s0"].tap()
        XCTAssertTrue(app.staticTexts["quiz.explanation"].waitForExistence(timeout: 5))
        app.buttons["quiz.next"].tap()
        XCTAssertTrue(app.buttons["quiz.tryAgain"].waitForExistence(timeout: 5))
        app.buttons["quiz.review"].tap(); XCTAssertTrue(app.staticTexts["Synthetic question"].exists)
        XCTAssertTrue(app.staticTexts["Correct after hint"].exists)
        app.buttons["quiz.tryAgain"].tap()
        XCTAssertTrue(app.buttons["quiz.settings.close"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.segmentedControls.buttons["4"].isSelected)
        app.buttons["quiz.settings.close"].tap()
        XCTAssertTrue(app.buttons["quiz.done"].exists)
        XCTAssertFalse(app.staticTexts["quiz.prompt"].exists)
        app.buttons["quiz.done"].tap()
        XCTAssertTrue(app.buttons["quiz.openSettings"].waitForExistence(timeout: 5))
        let home = XCTAttachment(screenshot: app.screenshot()); home.name = "Quiz home"; home.lifetime = .keepAlways; add(home)
    }

    @MainActor
    func testQuizManualContinueAndFocusAcrossQuestions() throws {
        let app = try quizApp()
        var manifest = try JSONSerialization.jsonObject(with: Data(base64Encoded: app.launchEnvironment["KST_UI_TEST_MANIFEST"]!)!) as! [String: Any]
        let first = (manifest["questions"] as! [[String: Any]])[0]
        var second = first; second["id"] = "q1"
        manifest["questions"] = [first, second]
        app.launchEnvironment["KST_UI_TEST_MANIFEST"] = try JSONSerialization.data(withJSONObject: manifest).base64EncodedString()
        app.launch(); app.buttons["tab.quiz"].tap();openQuizSettings(app)
        XCTAssertTrue(app.buttons["quiz.start"].waitForExistence(timeout: 5)); app.buttons["quiz.start"].tap()
        let focus = app.descendants(matching: .any)["quiz.focus"]
        XCTAssertTrue(focus.waitForExistence(timeout: 5)); focus.tap()
        let focusValue = focus.value as? String
        XCTAssertEqual(app.staticTexts["quiz.progress"].label, "1 / 2")
        app.buttons["quiz.option.s0"].tap()
        XCTAssertTrue(app.buttons["quiz.next"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["quiz.progress"].label, "1 / 2")
        app.buttons["quiz.next"].tap()
        XCTAssertEqual(app.staticTexts["quiz.progress"].label, "2 / 2")
        XCTAssertEqual(focus.value as? String, focusValue)
        XCTAssertFalse(app.buttons["quiz.next"].exists)
        app.buttons["quiz.option.s0"].tap()
        XCTAssertTrue(app.buttons["quiz.next"].waitForExistence(timeout: 5)); app.buttons["quiz.next"].tap()
        XCTAssertTrue(app.staticTexts["quiz.firstCount"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["quiz.firstCount"].label, "First choice correct: 2")
    }

    @MainActor
    func testQuizCompactLongFeedbackAndResults() throws {
        try quizLongFeedback(sizes:["320x480", "375x560", "390x720"])
    }

    @MainActor
    func testQuizNativeCompactLongFeedbackAndResults() throws {
        try quizLongFeedback(sizes:["native"])
    }

    @MainActor
    private func quizLongFeedback(sizes:[String]) throws {
        for size in sizes {
            let app = try quizApp()
            if size != "native" {app.launchEnvironment["KST_UI_TEST_QUIZ_SIZE"] = size}
            var manifest = try JSONSerialization.jsonObject(with: Data(base64Encoded: app.launchEnvironment["KST_UI_TEST_MANIFEST"]!)!) as! [String: Any]
            var questions = manifest["questions"] as! [[String: Any]]
            var translations = questions[0]["translations"] as! [[String: Any]]
            for i in translations.indices {
                translations[i]["prompt"] = String(repeating: "Find the sign for this situation. ", count: 4)
                translations[i]["hint"] = String(repeating: "Look at the whole sign. ", count: 6)
                translations[i]["explanation"] = String(repeating: "This sign matches the situation. ", count: 10) + "End of explanation."
            }
            questions[0]["translations"] = translations; manifest["questions"] = questions
            app.launchEnvironment["KST_UI_TEST_MANIFEST"] = try JSONSerialization.data(withJSONObject: manifest).base64EncodedString()
            app.launch(); app.buttons["tab.quiz"].tap();openQuizSettings(app)
            XCTAssertTrue(app.buttons["quiz.start"].waitForExistence(timeout: 5))
            app.segmentedControls.buttons["4"].tap(); app.buttons["quiz.start"].tap()
            let correct = app.buttons["quiz.option.s0"]
            let wrong = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND identifier != %@", "quiz.option.", "quiz.option.s0")).firstMatch
            for _ in 0..<8 { if wrong.isHittable { break }; app.swipeUp() }
            XCTAssertTrue(wrong.isHittable); wrong.tap()
            XCTAssertTrue(app.staticTexts["quiz.hint"].waitForExistence(timeout: 5))
            for _ in 0..<8 { if correct.isHittable { break }; app.swipeUp() }
            if !correct.isHittable { for _ in 0..<8 { if correct.isHittable { break }; app.swipeDown() } }
            XCTAssertTrue(correct.isHittable); correct.tap()
            XCTAssertTrue(app.staticTexts["quiz.explanation"].waitForExistence(timeout: 5))
            for _ in 0..<8 { app.swipeUp(); if app.staticTexts["quiz.explanation"].frame.maxY < app.buttons["quiz.next"].frame.minY { break } }
            XCTAssertLessThanOrEqual(app.staticTexts["quiz.explanation"].frame.maxY, app.buttons["quiz.next"].frame.minY)
            let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "Quiz feedback " + size; shot.lifetime = .keepAlways; add(shot)
            XCTAssertTrue(app.buttons["quiz.next"].isHittable); app.buttons["quiz.next"].tap()
            XCTAssertTrue(app.buttons["quiz.review"].waitForExistence(timeout: 5)); app.buttons["quiz.review"].tap()
            app.swipeUp()
            for _ in 0..<8 { if app.buttons["quiz.tryAgain"].isHittable { break }; app.swipeUp() }
            XCTAssertTrue(app.buttons["quiz.done"].isHittable); XCTAssertTrue(app.buttons["quiz.tryAgain"].isHittable)
            let result = XCTAttachment(screenshot: app.screenshot()); result.name = "Quiz results " + size; result.lifetime = .keepAlways; add(result)
            app.terminate()
        }
    }

    @MainActor
    func testQuizCorrectCompletionAndRelaunchHistory() throws {
        let app=try quizApp(); app.launch(); app.buttons["tab.quiz"].tap();openQuizSettings(app)
        XCTAssertTrue(app.buttons["quiz.start"].waitForExistence(timeout:5)); app.buttons["quiz.start"].tap()
        XCTAssertTrue(app.buttons["quiz.option.s0"].waitForExistence(timeout:5))
        XCTAssertFalse(app.staticTexts["quiz.explanation"].exists)
        app.buttons["quiz.zoom.s0"].tap()
        app.buttons["learning.zoom.close"].tap()
        app.buttons["quiz.option.s0"].tap()
        XCTAssertTrue(app.staticTexts["quiz.explanation"].waitForExistence(timeout:3))
        app.buttons["quiz.next"].tap()
        XCTAssertTrue(app.staticTexts["quiz.firstCount"].waitForExistence(timeout:5))
        XCTAssertEqual(app.staticTexts["quiz.firstCount"].label,"First choice correct: 1")
        app.terminate(); app.launch(); app.buttons["tab.quiz"].tap();openQuizSettings(app)
        app.buttons["quiz.settings.close"].tap()
        XCTAssertEqual(app.staticTexts["quiz.history"].label,"Completed rounds: 1")
        XCTAssertFalse(app.staticTexts["quiz.prompt"].exists)
    }
    @MainActor
    func testQuizLanguageCancelFailureRetryPreservesRound() throws {
        let app=try quizApp()
        app.launchEnvironment["KST_UI_TEST_FAIL_LEARNING_COMMIT"]="1"
        app.launch(); app.buttons["tab.quiz"].tap();openQuizSettings(app)
        XCTAssertTrue(app.buttons["quiz.start"].waitForExistence(timeout:5))
        app.segmentedControls.buttons["4"].tap(); app.buttons["quiz.start"].tap()
        XCTAssertTrue(app.buttons["quiz.option.s0"].waitForExistence(timeout:5))
        let wrong=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@ AND identifier != %@", "quiz.option.", "quiz.option.s0")).firstMatch
        let wrongID=wrong.identifier; wrong.tap()
        XCTAssertTrue(app.staticTexts["quiz.hint"].waitForExistence(timeout:3))
        XCUIDevice.shared.press(.home); app.activate()
        XCTAssertTrue(app.staticTexts["quiz.hint"].waitForExistence(timeout:3))
        XCTAssertFalse(app.buttons[wrongID].isEnabled)
        app.buttons["quiz.languages"].tap(); app.buttons["quiz.language.ja"].tap()
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["quiz.option.s0"].isEnabled)
        XCTAssertFalse(app.buttons[wrongID].isEnabled)
        XCTAssertTrue(app.staticTexts["quiz.hint"].exists)
        app.buttons["quiz.languages"].tap(); app.buttons["quiz.language.ja"].tap()
        app.alerts.buttons.matching(identifier:"quiz.apply").firstMatch.tap()
        XCTAssertTrue(app.buttons["quiz.retry"].waitForExistence(timeout:5))
        XCTAssertTrue(app.staticTexts["quiz.prompt"].exists)
        XCTAssertTrue(app.staticTexts["quiz.hint"].exists)
        XCTAssertFalse(app.buttons[wrongID].isEnabled)
        app.buttons["quiz.retry"].tap()
        XCTAssertTrue(app.buttons["quiz.start"].waitForExistence(timeout:5))
        XCTAssertFalse(app.staticTexts["quiz.prompt"].exists)
        app.buttons["quiz.settings.close"].tap()
        XCTAssertEqual(app.staticTexts["quiz.history"].label,"完了した回数: 0")
    }

    @MainActor
    func testQuizDiscardCancelAndUnfinishedRelaunch() throws {
        let app=try quizApp(); app.launch(); app.buttons["tab.quiz"].tap();openQuizSettings(app)
        XCTAssertTrue(app.buttons["quiz.start"].waitForExistence(timeout:5)); app.buttons["quiz.start"].tap()
        XCTAssertTrue(app.buttons["quiz.option.s0"].waitForExistence(timeout:5))
        if !app.buttons["End quiz"].exists, app.buttons["TopOverflowBarButtonItem"].exists { app.buttons["TopOverflowBarButtonItem"].tap() }
        app.buttons.matching(NSPredicate(format:"label == %@","End quiz")).firstMatch.tap()
        let cancelDialog = app.sheets.firstMatch.exists ? app.sheets.firstMatch : app.alerts.firstMatch
        cancelDialog.buttons.matching(NSPredicate(format:"label == %@","Cancel")).firstMatch.tap()
        XCTAssertTrue(app.buttons["quiz.option.s0"].isEnabled)
        app.terminate(); app.launch(); app.buttons["tab.quiz"].tap();openQuizSettings(app)
        XCTAssertTrue(app.buttons["quiz.start"].waitForExistence(timeout:5))
        app.buttons["quiz.settings.close"].tap()
        XCTAssertEqual(app.staticTexts["quiz.history"].label,"Completed rounds: 0")
        openQuizSettings(app)
        app.buttons["quiz.start"].tap()
        if !app.buttons["End quiz"].exists, app.buttons["TopOverflowBarButtonItem"].exists { app.buttons["TopOverflowBarButtonItem"].tap() }
        app.buttons.matching(NSPredicate(format:"label == %@","End quiz")).firstMatch.tap()
        let endDialog = app.sheets.firstMatch.exists ? app.sheets.firstMatch : app.alerts.firstMatch
        endDialog.buttons.matching(NSPredicate(format:"label == %@","End quiz")).firstMatch.tap()
        XCTAssertTrue(app.buttons["quiz.start"].waitForExistence(timeout:5))
        app.buttons["quiz.settings.close"].tap()
        XCTAssertEqual(app.staticTexts["quiz.history"].label,"Completed rounds: 0")
    }

    @MainActor
    func testQuizStudiedScopeReadsRatingsWithoutChangingLearning() throws {
        let app=try quizApp(); app.launch(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout:5)); app.buttons["learning.start"].tap()
        let card=app.otherElements["learning.card"]
        XCTAssertTrue(card.waitForExistence(timeout:5))
        for index in 0..<4 {
            let korean=app.staticTexts["learning.korean"]
            let before=XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@","시험 \(index)"),object:korean)
            guard XCTWaiter.wait(for:[before],timeout:5) == .completed else { XCTFail("Expected original learning card"); return }
            card.tap()
            XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout:5))
            XCTAssertEqual(app.staticTexts["learning.meaning"].label,"Meaning \(index) en")
            card.coordinate(withNormalizedOffset:CGVector(dx:0.2,dy:0.5)).press(forDuration:0.1,thenDragTo:card.coordinate(withNormalizedOffset:CGVector(dx:0.85,dy:0.5)))
            let after=XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@","시험 \(index+1)"),object:korean)
            guard XCTWaiter.wait(for:[after],timeout:5) == .completed else { XCTFail("Rating did not advance exactly one card"); return }
        }
        // X preserves the unfinished fifth card; Quiz only reads saved ratings.
        app.buttons["learning.leave"].tap(); app.buttons["tab.quiz"].tap();openQuizSettings(app)
        XCTAssertTrue(app.buttons["quiz.start"].waitForExistence(timeout:5))
        app.segmentedControls.buttons["Studied signs"].tap()
        for count in [2,4] {
            app.segmentedControls.buttons[String(count)].tap(); app.buttons["quiz.start"].tap()
            XCTAssertTrue(app.buttons["quiz.option.s0"].waitForExistence(timeout:5))
            XCTAssertFalse(app.buttons["quiz.option.s4"].exists)
            if count == 4 { for index in 0..<4 { XCTAssertTrue(app.buttons["quiz.option.s\(index)"].exists) } }
            app.buttons["quiz.option.s0"].tap(); app.buttons["quiz.next"].tap()
            XCTAssertTrue(app.staticTexts["quiz.firstCount"].waitForExistence(timeout:5))
            app.buttons["quiz.tryAgain"].tap()
        }
        app.buttons["quiz.settings.close"].tap()
        app.buttons["quiz.done"].tap()
        XCTAssertEqual(app.staticTexts["quiz.history"].label,"Completed rounds: 2")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertEqual(app.staticTexts["learning.homeCount"].label,"Session evaluations: 4")
        app.terminate(); app.launch()
        XCTAssertTrue(app.staticTexts["learning.homeCount"].waitForExistence(timeout:5))
        XCTAssertEqual(app.staticTexts["learning.homeCount"].label,"Session evaluations: 4")
    }

    @MainActor
    func tripApp() throws -> XCUIApplication {
        let app=try learningApp()
        let data=Data(base64Encoded:app.launchEnvironment["KST_UI_TEST_MANIFEST"]!)!
        var manifest=try JSONSerialization.jsonObject(with:data) as! [String:Any]
        manifest["kinds"]=[["id":"test-kind","reviewed":true,"sourceVersion":1,"labels":["en","ja","zh-Hans","zh-Hant"].map {["locale":$0,"sourceVersion":1,"reviewed":true,"text":"Test category"] as [String:Any]}]]
        app.launchEnvironment["KST_UI_TEST_MANIFEST"]=try JSONSerialization.data(withJSONObject:manifest).base64EncodedString()
        let trips:[[String:Any]] = [("Alpha",2,4,true),("Beta",3,6,true),("Legacy",2,4,false)].map { name,start,end,confirmed in
            let id=UUID().uuidString
            var trip:[String:Any] = ["id":id,"name":name,"startDate":String(format:"2026-11-%02d",start),"endDate":String(format:"2026-11-%02d",end),"days":(start...end).map {["id":UUID().uuidString,"tripID":id,"localDate":String(format:"2026-11-%02d",$0)]}]
            if confirmed {trip["timeZoneID"]="Asia/Seoul"};return trip
        }
        app.launchEnvironment["KST_UI_TEST_TRIPS"]=try JSONSerialization.data(withJSONObject:["schemaVersion":1,"trips":trips]).base64EncodedString()
        app.launchEnvironment["KST_UI_TEST_NOW"]="1793628000"
        return app
    }
    @MainActor
    func calendarDay(_ app:XCUIApplication,_ date:String)->XCUIElement {
        let button=app.buttons["trip.day."+date]
        let scroll=app.scrollViews.firstMatch
        for _ in 0..<5 {
            let bottom = app.buttons["tab.trip"].exists ? app.buttons["tab.trip"].frame.minY : app.frame.maxY
            if button.exists && button.isHittable && button.frame.minY >= scroll.frame.minY && button.frame.maxY < bottom {break}
            scroll.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.85)).press(forDuration:0.05,thenDragTo:scroll.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.45)))
        }
        XCTAssertTrue(button.waitForExistence(timeout:3));XCTAssertTrue(button.isHittable);return button
    }
    @MainActor
    func tapDiaryRetry(_ app:XCUIApplication) {
        let button=app.buttons["diary.retry"],scroll=app.scrollViews["diary.editorScroll"]
        func viewport()->CGRect {
            var frame=scroll.frame.intersection(app.frame)
            // The safe-area Save bar can overlap the scroll view accessibility frame.
            if app.buttons["diary.save"].exists {frame.size.height=max(0,min(frame.maxY,app.buttons["diary.save"].frame.minY)-frame.minY)}
            if app.keyboards.firstMatch.exists {frame.size.height=max(0,min(frame.maxY,app.keyboards.firstMatch.frame.minY)-frame.minY)}
            return frame.insetBy(dx:0,dy:16)
        }
        for _ in 0..<5 {
            let frame=viewport()
            if button.exists && button.isHittable && frame.contains(button.frame) {break}
            let origin=app.coordinate(withNormalizedOffset:.zero)
            origin.withOffset(CGVector(dx:frame.midX,dy:frame.minY+frame.height*0.85)).press(forDuration:0.05,thenDragTo:origin.withOffset(CGVector(dx:frame.midX,dy:frame.minY+frame.height*0.35)))
        }
        XCTAssertTrue(button.isHittable);XCTAssertTrue(viewport().contains(button.frame));button.tap()
    }
    @MainActor
    func refreshJourneyDigest(_ app:XCUIApplication) {
        app.buttons["journey.probe"].tap()
        let ready=XCTNSPredicateExpectation(predicate:NSPredicate(format:"value MATCHES %@","[0-9a-f]{64}"),object:app.buttons["journey.probe"])
        XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:5),.completed)
    }
    @MainActor
    func journeyApp(count:Int=3) throws -> XCUIApplication {
        let app=try tripApp()
        let catalog=try JSONSerialization.jsonObject(with:Data(base64Encoded:app.launchEnvironment["KST_UI_TEST_TRIPS"]!)!) as! [String:Any]
        let trips=catalog["trips"] as! [[String:Any]],id=trips[0]["id"] as! String
        let plans:[[String:Any]]=(0..<count).map {index in
            ["id":UUID().uuidString,"tripID":id,"sequence":index+1,"input":["kindID":"test-kind","date":"2026-11-02","storeName":String(format:"Stop %03d",index),"address":"Offline address","activity":"Walk","memo":"Memo \(index)"]]
        }
        app.launchEnvironment["KST_UI_TEST_PLANS"]=try JSONSerialization.data(withJSONObject:["schemaVersion":1,"plans":plans,"draftIDs":[]]).base64EncodedString()
        return app
    }
    @MainActor
    func testDayDiaryWithoutPlansSavesAndRestoresAfterRelaunch() throws {
        let app=try journeyApp(count:0);app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["journey.diary"].tap()
        XCTAssertTrue(app.buttons["diary.writeDay"].waitForExistence(timeout:5));app.buttons["diary.writeDay"].tap()
        app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText("Independent day")
        app.buttons["diary.save"].tap();XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5))
        app.buttons["diary.close"].tap();XCTAssertTrue(app.buttons["diary.writeDay"].waitForExistence(timeout:5))
        app.terminate();app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["journey.diary"].tap();app.buttons["diary.writeDay"].tap()
        XCTAssertEqual(app.textViews["diary.text"].value as? String,"Independent day")
        XCTAssertEqual(app.staticTexts["diary.recordDate"].label,"Nov 2, 2026")
    }

    @MainActor
    func testVisitDiaryAndDayDiarySaveIndependently() throws {
        let app=try journeyApp(count:1);app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap()
        app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","plan.row.")).firstMatch.tap()
        XCTAssertTrue(app.buttons["journey.visitDiary"].waitForExistence(timeout:5));app.buttons["journey.visitDiary"].tap()
        app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText("Visit only");app.buttons["diary.save"].tap()
        XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5));app.buttons["diary.close"].tap()
        app.buttons["journey.day"].tap();app.buttons["journey.diary"].tap();app.buttons["diary.writeDay"].tap()
        XCTAssertTrue(app.textViews["diary.text"].waitForExistence(timeout:5))
        let emptyValue=app.textViews["diary.text"].value as? String
        XCTAssertTrue(emptyValue == nil || emptyValue == "")
        app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText("Day only");app.buttons["diary.save"].tap()
        XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5));app.buttons["diary.close"].tap()
        let rows=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","diary.record."))
        XCTAssertEqual(rows.count,2)
        rows.matching(NSPredicate(format:"label CONTAINS %@","Visit only")).firstMatch.tap()
        XCTAssertEqual(app.staticTexts["diary.readingText"].label,"Visit only")
    }

    @MainActor
    func testDeletedPlanFailureRetryPreservesUnsavedVisitDraft() throws {
        let app=try journeyApp(count:1);app.launchEnvironment["KST_UI_TEST_FAIL_DELETION"]="1"
        app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","plan.row.")).firstMatch.tap()
        app.buttons["journey.visitDiary"].tap();app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText("Unfinished visit");app.buttons["diary.close"].tap()
        app.buttons["journey.delete"].tap();app.alerts.buttons["Move to Trash"].tap()
        XCTAssertTrue(app.staticTexts["trip.error"].waitForExistence(timeout:5));XCTAssertEqual(app.staticTexts["journey.detailName"].label,"Stop 000")
        app.buttons["trip.retry"].tap();XCTAssertTrue(app.buttons["journey.diary"].waitForExistence(timeout:5))
        app.terminate();app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["journey.diary"].tap()
        let drafts=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","diary.draft."))
        XCTAssertEqual(drafts.count,1);XCTAssertTrue(drafts.firstMatch.label.contains("Deleted plan"));drafts.firstMatch.tap()
        XCTAssertEqual(app.textViews["diary.text"].value as? String,"Unfinished visit");XCTAssertEqual(app.staticTexts["diary.recordDate"].label,"Nov 2, 2026")
        app.buttons["diary.save"].tap();XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5))
    }

    @MainActor
    func testTripCompletionFailureStaysIncompleteUntilRetry() throws {
        let app=try journeyApp(count:1);app.launchEnvironment["KST_UI_TEST_FAIL_TRIP_COMMIT"]="1"
        app.launch();app.buttons["tab.trip"].tap();app.buttons["trip.complete.Alpha"].tap();app.alerts.buttons["Complete trip"].tap()
        XCTAssertTrue(app.staticTexts["trip.error"].waitForExistence(timeout:5));XCTAssertFalse(app.staticTexts["trip.completed.Alpha"].exists)
        app.buttons["trip.retry"].tap();XCTAssertTrue(app.staticTexts["trip.completed.Alpha"].waitForExistence(timeout:5))
        app.terminate();app.launch();app.buttons["tab.trip"].tap();XCTAssertTrue(app.staticTexts["trip.completed.Alpha"].waitForExistence(timeout:5))
        app.buttons["Alpha"].tap();XCTAssertEqual(app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","plan.row.")).count,1)
    }

    @MainActor
    func testDiaryLegacyZoneOnlyOnTodayAndFailedConfirmationRetries() throws {
        let app=try tripApp();app.launchEnvironment["KST_UI_TEST_FAIL_TRIP_COMMIT"]="1"
        app.launch();app.buttons["tab.diary"].tap();app.buttons["diary.tripPicker"].tap();app.buttons["Legacy"].tap();app.buttons["diary.writeDay"].tap()
        XCTAssertTrue(app.textViews["diary.text"].waitForExistence(timeout:5));app.buttons["diary.close"].tap()
        app.buttons["diary.today"].tap();XCTAssertTrue(app.textFields["diary.zone"].waitForExistence(timeout:5));app.buttons["diary.zoneCancel"].tap()
        XCTAssertTrue(app.textFields["diary.zone"].waitForNonExistence(timeout:5));XCTAssertTrue(app.buttons["diary.writeDay"].isHittable)
        app.buttons["diary.today"].tap();XCTAssertTrue(app.buttons["diary.zoneConfirm"].waitForExistence(timeout:5));app.buttons["diary.zoneConfirm"].tap()
        XCTAssertTrue(app.staticTexts["diary.zoneError"].waitForExistence(timeout:5))
        XCTAssertTrue(app.textFields["diary.zone"].exists);XCTAssertFalse(app.textFields["diary.zone"].isEnabled);XCTAssertFalse(app.textViews["diary.text"].exists)
        app.buttons["diary.zoneConfirm"].tap();XCTAssertTrue(app.textViews["diary.text"].waitForExistence(timeout:5))
        XCTAssertEqual(app.staticTexts["diary.recordDate"].label,"Nov 2, 2026")
    }

    @MainActor
    func testTripExtensionCompletionAndLateDiaryKeepOriginalPlans() throws {
        let app=try journeyApp(count:1);app.launch();app.buttons["tab.trip"].tap()
        XCTAssertTrue(app.buttons["trip.extend.Alpha"].waitForExistence(timeout:5));app.buttons["trip.extend.Alpha"].tap()
        app.buttons["trip.extendConfirm"].tap();XCTAssertTrue(app.buttons["trip.complete.Alpha"].waitForExistence(timeout:5))
        app.buttons["trip.complete.Alpha"].tap();app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["trip.complete.Alpha"].exists)
        app.buttons["trip.complete.Alpha"].tap();app.alerts.buttons["Complete trip"].tap()
        XCTAssertTrue(app.staticTexts["trip.completed.Alpha"].waitForExistence(timeout:5));XCTAssertFalse(app.buttons["trip.extend.Alpha"].exists)
        app.buttons["Alpha"].tap();XCTAssertEqual(app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","plan.row.")).count,1)
        app.buttons["journey.diary"].tap();app.buttons["diary.writeDay"].tap();app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText("After completion")
        app.buttons["diary.save"].tap();XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5))
        app.terminate();app.launch();app.buttons["tab.trip"].tap()
        XCTAssertTrue(app.staticTexts["trip.completed.Alpha"].waitForExistence(timeout:5));app.buttons["Alpha"].tap()
        for _ in 0..<3 {app.buttons["journey.next"].tap()}
        XCTAssertEqual(app.staticTexts["trip.selectedDate"].label,"Nov 5, 2026")
    }

    @MainActor
    func testHomeDiaryLoadFailureDoesNotReportZeroRecords() throws {
        let app=try journeyApp(count:0);app.launchEnvironment["KST_UI_TEST_FAIL_DIARY_LOAD"]="1";app.launch()
        XCTAssertTrue(app.staticTexts["home.diaryError"].waitForExistence(timeout:5));XCTAssertFalse(app.staticTexts["diary.homeCount"].exists)
        app.buttons["home.diaryRetry"].tap();XCTAssertTrue(app.staticTexts["diary.homeCount"].waitForExistence(timeout:5))
        XCTAssertEqual(app.staticTexts["diary.homeCount"].label,"Saved diaries: 0")
    }

    @MainActor
    func testHomeTodayDiaryUsesTripZoneAndCountsSavedRecordsOnly() throws {
        let app=try journeyApp(count:0)
        app.launchEnvironment["KST_UI_TEST_NOW"]="1793719800"
        app.launch();XCTAssertTrue(app.staticTexts["diary.homeCount"].waitForExistence(timeout:5))
        XCTAssertEqual(app.staticTexts["diary.homeCount"].label,"Saved diaries: 0")
        app.buttons["diary.today.Alpha"].tap()
        XCTAssertTrue(app.textViews["diary.text"].waitForExistence(timeout:5));XCTAssertEqual(app.staticTexts["diary.recordDate"].label,"Nov 4, 2026")
        app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText("Today draft")
        app.buttons["diary.close"].tap();app.navigationBars.buttons.element(boundBy:0).tap()
        XCTAssertEqual(app.staticTexts["diary.homeCount"].label,"Saved diaries: 0")
        app.buttons["diary.today.Alpha"].tap();XCTAssertEqual(app.textViews["diary.text"].value as? String,"Today draft")
        app.buttons["diary.save"].tap();XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5));app.buttons["diary.close"].tap();app.navigationBars.buttons.element(boundBy:0).tap()
        XCTAssertEqual(app.staticTexts["diary.homeCount"].label,"Saved diaries: 1")
    }

    @MainActor
    func testDeletedPlanKeepsVisitDiaryAndPhotoAfterRelaunch() throws {
        let app=try journeyApp(count:1);app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap()
        app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","plan.row.")).firstMatch.tap()
        app.buttons["journey.visitDiary"].tap();app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText("Kept visit")
        XCTAssertTrue(app.buttons["diary.dismissKeyboard"].waitForExistence(timeout:3))
        app.buttons["diary.dismissKeyboard"].tap()
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertTrue(app.buttons["diary.testPhoto"].isHittable)
        app.buttons["diary.testPhoto"].tap();XCTAssertTrue(app.buttons["diary.photo.0"].waitForExistence(timeout:5))
        app.buttons["diary.save"].tap();XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5));app.buttons["diary.close"].tap()
        XCTAssertTrue(app.buttons["journey.delete"].waitForExistence(timeout:5));app.buttons["journey.delete"].tap();app.alerts.buttons["Cancel"].tap()
        XCTAssertEqual(app.staticTexts["journey.detailName"].label,"Stop 000")
        XCTAssertEqual(app.scrollViews["journey.detail"].value as? String, app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","plan.row.")).firstMatch.identifier.replacingOccurrences(of:"plan.row.",with:""))
        app.buttons["journey.delete"].tap();app.alerts.buttons["Move to Trash"].tap()
        XCTAssertTrue(app.buttons["journey.diary"].waitForExistence(timeout:5));XCTAssertEqual(app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","plan.row.")).count,0)
        app.terminate();app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["journey.diary"].tap()
        let rows=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","diary.record."));XCTAssertEqual(rows.count,1)
        XCTAssertTrue(rows.firstMatch.label.contains("Deleted plan"));rows.firstMatch.tap()
        XCTAssertEqual(app.staticTexts["diary.readingText"].label,"Kept visit");XCTAssertEqual(app.staticTexts["diary.recordDate"].label,"Nov 2, 2026")
        XCTAssertTrue(app.buttons["diary.photo.0"].waitForExistence(timeout:5));XCTAssertTrue(app.staticTexts["diary.deletedSource"].exists)
        let capture=XCTAttachment(screenshot:app.screenshot());capture.name="Deleted plan diary preserved";capture.lifetime = .keepAlways;add(capture)
    }

    @MainActor
    func testDiaryPhotoOnlyLocalCopyOrderRotationAndRemoval() throws {
        let app=try journeyApp(count:0);app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["journey.diary"].tap();app.buttons["diary.writeDay"].tap()
        XCTAssertTrue(app.buttons["diary.testPhoto"].waitForExistence(timeout:5));app.buttons["diary.testPhoto"].tap()
        XCTAssertTrue(app.buttons["diary.photo.0"].waitForExistence(timeout:5));app.buttons["diary.testPhoto"].tap()
        XCTAssertTrue(app.buttons["diary.photo.1"].waitForExistence(timeout:5));app.buttons["diary.rotate.0"].tap();app.scrollViews["diary.photoStrip"].swipeLeft();app.buttons["diary.up.1"].tap()
        app.buttons["diary.save"].tap();XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5))
        app.terminate();app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["journey.diary"].tap();app.buttons["diary.writeDay"].tap()
        XCTAssertTrue(app.buttons["diary.photo.1"].waitForExistence(timeout:5));app.buttons["diary.remove.0"].tap();app.buttons["diary.save"].tap()
        XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5));XCTAssertFalse(app.buttons["diary.photo.1"].exists)
    }

    @MainActor
    func testDiaryPhotoCommitFailureRetryKeepsPreparedPhoto() throws {
        for initialText in ["","Prepared photo retry"] {
        let app=try journeyApp(count:0);app.launchEnvironment["KST_UI_TEST_FAIL_PREPARED_PHOTO"]="1"
        app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["journey.diary"].tap();app.buttons["diary.writeDay"].tap()
        if !initialText.isEmpty {app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText(initialText)}
        app.buttons["diary.testPhoto"].tap();XCTAssertTrue(app.staticTexts["diary.error"].waitForExistence(timeout:5))
        XCTAssertFalse(app.staticTexts["diary.saved"].exists);tapDiaryRetry(app)
        XCTAssertTrue(app.buttons["diary.photo.0"].waitForExistence(timeout:5))
        app.buttons["diary.save"].tap();XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5))
        app.terminate();app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["journey.diary"].tap();app.buttons["diary.writeDay"].tap()
        XCTAssertTrue(app.buttons["diary.photo.0"].waitForExistence(timeout:5))
        XCTAssertEqual((app.textViews["diary.text"].value as? String) ?? "",initialText)
        app.terminate()
        }
    }

    @MainActor
    func testInterruptedPhotoKeepsDraftAndBlocksPrematureSaveAndNavigation() throws {
        let app=try journeyApp(count:0);app.launchEnvironment["KST_UI_TEST_PHOTO_DELAY"]="15000000000"
        app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["journey.diary"].tap();app.buttons["diary.writeDay"].tap()
        app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText("Keep draft")
        // Close the keyboard before tapping the photo control below the editor.
        XCTAssertTrue(app.buttons["diary.dismissKeyboard"].waitForExistence(timeout:3))
        app.buttons["diary.dismissKeyboard"].tap();XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertTrue(app.buttons["diary.testPhoto"].isHittable)
        app.buttons["diary.testPhoto"].tap();XCTAssertTrue(app.staticTexts["diary.photoPending"].waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["diary.close"].isEnabled);XCTAssertFalse(app.buttons["diary.save"].isEnabled)
        app.terminate();app.launchEnvironment.removeValue(forKey:"KST_UI_TEST_PHOTO_DELAY");app.launch()
        app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["journey.diary"].tap();app.buttons["diary.writeDay"].tap()
        XCTAssertTrue(app.staticTexts["diary.photoPending"].waitForExistence(timeout:5))
        XCTAssertEqual(app.textViews["diary.text"].value as? String,"Keep draft");XCTAssertEqual(app.staticTexts["diary.recordDate"].label,"Nov 2, 2026")
        XCTAssertFalse(app.staticTexts["diary.saved"].exists);app.buttons["diary.cancelPhoto"].tap()
        XCTAssertTrue(app.buttons["diary.save"].isEnabled);app.buttons["diary.save"].tap()
        XCTAssertTrue(app.staticTexts["diary.saved"].waitForExistence(timeout:5));XCTAssertFalse(app.buttons["diary.photo.0"].exists)
    }

    @MainActor
    func testJourneyExplicitSelectionAndNextDayClearsDetail() throws {
        let app=try journeyApp();app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap()
        XCTAssertTrue(app.scrollViews["journey.overview"].waitForExistence(timeout:5))
        let overviewImage=XCTAttachment(screenshot:app.screenshot());overviewImage.name="Journey overview";overviewImage.lifetime = .keepAlways;add(overviewImage)
        let titleImage=try XCTUnwrap(app.navigationBars.staticTexts["Trip"].screenshot().image.cgImage)
        var pixels=[UInt8](repeating:255,count:titleImage.width*titleImage.height)
        let context=try XCTUnwrap(CGContext(data:&pixels,width:titleImage.width,height:titleImage.height,bitsPerComponent:8,bytesPerRow:titleImage.width,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGImageAlphaInfo.none.rawValue))
        context.draw(titleImage,in:CGRect(x:0,y:0,width:titleImage.width,height:titleImage.height))
        XCTAssertGreaterThan(Double(pixels.filter{$0<130}.count)/Double(pixels.count),0.05,"The title needs dark foreground against the fixed light paper in both appearances")
        XCTAssertFalse(app.staticTexts["journey.detailName"].exists)
        app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","plan.row.")).firstMatch.tap()
        XCTAssertEqual(app.staticTexts["journey.detailName"].label,"Stop 000")
        let splitImage=XCTAttachment(screenshot:app.screenshot());splitImage.name="Journey split";splitImage.lifetime = .keepAlways;add(splitImage)
        app.buttons["journey.next"].tap()
        XCTAssertEqual(app.staticTexts["trip.selectedDate"].label,"Nov 3, 2026")
        XCTAssertFalse(app.staticTexts["journey.detailName"].exists)
        XCTAssertTrue(app.staticTexts["journey.empty"].exists)
        app.buttons["journey.calendar"].tap()
        _ = calendarDay(app,"2026-11-02")
    }

    @MainActor
    func testJourneySwipesBottomPullAndRecordDigest() throws {
        let app=try journeyApp(count:15);app.launchEnvironment["KST_UI_TEST_JOURNEY_PROBE"]="1"
        app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap()
        let overview=app.scrollViews["journey.overview"]
        XCTAssertTrue(overview.waitForExistence(timeout:5));XCTAssertTrue(overview.isHittable)
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@","gesture-ready"),object:overview)],timeout:5),.completed)
        refreshJourneyDigest(app)
        let digest=app.buttons["journey.probe"].value as? String
        XCTAssertEqual(digest?.count,64)
        print("Journey initial frame: \(overview.frame), fixed clock 1793628000, seeded plans 15")
        overview.swipeUp()
        XCTAssertEqual(app.staticTexts["trip.selectedDate"].label,"Nov 2, 2026")
        app.buttons["journey.prepareBottom"].tap()
        let bottom=app.staticTexts["journey.bottom"]
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"hittable == true"),object:bottom)],timeout:5),.completed)
        let start=overview.coordinate(withNormalizedOffset:CGVector(dx:0.55,dy:0.8))
        start.press(forDuration:0.2,thenDragTo:overview.coordinate(withNormalizedOffset:CGVector(dx:0.55,dy:0.25)))
        XCTAssertEqual(app.staticTexts["trip.selectedDate"].label,"Nov 3, 2026")
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@","gesture-ready"),object:overview)],timeout:5),.completed)
        overview.coordinate(withNormalizedOffset:CGVector(dx:0.2,dy:0.5)).press(forDuration:0.15,thenDragTo:overview.coordinate(withNormalizedOffset:CGVector(dx:0.85,dy:0.5)))
        XCTAssertEqual(app.staticTexts["trip.selectedDate"].label,"Nov 2, 2026")
        overview.coordinate(withNormalizedOffset:CGVector(dx:0.8,dy:0.5)).press(forDuration:0.15,thenDragTo:overview.coordinate(withNormalizedOffset:CGVector(dx:0.15,dy:0.5)))
        XCTAssertEqual(app.staticTexts["trip.selectedDate"].label,"Nov 3, 2026")
        app.buttons["journey.next"].tap();XCTAssertFalse(app.buttons["journey.next"].isEnabled)
        refreshJourneyDigest(app);XCTAssertEqual(app.buttons["journey.probe"].value as? String,digest)
    }
    @MainActor
    func testSplitListEdgeScrollKeepsSelectedMemoAndRelaunchDraft() throws {
        let app=try journeyApp(count:30);app.launchEnvironment["KST_UI_TEST_JOURNEY_PROBE"]="1"
        app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap()
        refreshJourneyDigest(app);let digest=app.buttons["journey.probe"].value as? String
        let first=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","plan.row.")).firstMatch
        let id=first.identifier;first.tap()
        let list=app.scrollViews["journey.list"]
        XCTAssertTrue(list.waitForExistence(timeout:5));list.swipeUp()
        XCTAssertEqual(app.staticTexts["journey.detailName"].label,"Stop 000")
        list.coordinate(withNormalizedOffset:CGVector(dx:0.02,dy:0.5)).press(forDuration:0.2,thenDragTo:list.coordinate(withNormalizedOffset:CGVector(dx:0.9,dy:0.5)))
        XCTAssertEqual(app.staticTexts["journey.detailName"].label,"Stop 000")
        XCTAssertEqual(app.staticTexts["trip.selectedDate"].label,"Nov 2, 2026")
        app.textFields["journey.memo"].tap();app.textFields["journey.memo"].typeText(" kept")
        let typedMemo=app.textFields["journey.memo"].value as? String
        XCTAssertEqual(typedMemo?.replacingOccurrences(of:" kept",with:""),"Memo 0")
        app.buttons["journey.next"].tap();XCTAssertFalse(app.staticTexts["journey.detailName"].exists)
        app.buttons["journey.previous"].tap();app.buttons[id].tap()
        XCTAssertEqual(app.textFields["journey.memo"].value as? String,typedMemo)
        refreshJourneyDigest(app);XCTAssertEqual(app.buttons["journey.probe"].value as? String,digest)
        app.terminate();app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons[id].tap()
        XCTAssertEqual(app.textFields["journey.memo"].value as? String,typedMemo)
    }
    @MainActor
    func testLongJourneyPreparationAndBackgroundResume() throws {
        let app=try journeyApp(count:150);app.launchEnvironment["KST_UI_TEST_JOURNEY_PROBE"]="1";app.launchEnvironment["KST_UI_TEST_PLAN_DELAY"]="1"
        let started=ProcessInfo.processInfo.systemUptime
        app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap()
        XCTAssertTrue(app.scrollViews["journey.overview"].waitForExistence(timeout:10))
        print("150 plan cold launch to overview seconds: \(ProcessInfo.processInfo.systemUptime-started)")
        app.buttons["journey.prepareBottom"].tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"hittable == true"),object:app.staticTexts["journey.bottom"])],timeout:5),.completed)
        XCUIDevice.shared.press(.home);app.activate()
        XCTAssertTrue(app.wait(for:.runningForeground,timeout:5))
        XCTAssertEqual(app.staticTexts["trip.selectedDate"].label,"Nov 2, 2026")
        XCTAssertTrue(app.buttons["journey.next"].isEnabled)
        app.buttons["journey.next"].tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@","Nov 3, 2026"),object:app.staticTexts["trip.selectedDate"])],timeout:5),.completed)
    }

    @MainActor
    func testSplitExplicitTapCentersOnlyChosenPlan() throws {
        let app=try journeyApp(count:12);app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap()
        let rows=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","plan.row."))
        let firstID=rows.firstMatch.identifier;rows.firstMatch.tap()
        let list=app.scrollViews["journey.list"];XCTAssertTrue(list.waitForExistence(timeout:5));list.swipeUp()
        XCTAssertEqual(app.staticTexts["journey.detailName"].label,"Stop 000")
        guard let chosen=rows.allElementsBoundByIndex.first(where:{$0.identifier != firstID && $0.isHittable}) else {XCTFail("No visible next sign");return}
        let chosenID=chosen.identifier;chosen.tap()
        let centered=app.buttons[chosenID]
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate {_,_ in abs(centered.frame.midY-list.frame.midY)<30},object:nil)],timeout:5),.completed)
        let data=Data(base64Encoded:app.launchEnvironment["KST_UI_TEST_PLANS"]!)!
        let book=try JSONSerialization.jsonObject(with:data) as! [String:Any]
        let plan=(book["plans"] as! [[String:Any]]).first {"plan.row."+($0["id"] as! String) == chosenID}!
        XCTAssertEqual(app.staticTexts["journey.detailName"].label,(plan["input"] as! [String:Any])["storeName"] as! String)
    }

    @MainActor
    func testExistingPlanOpenedFromLearnDoesNotInheritDifferentSignKind() throws {
        let app=try journeyApp(count:1);app.launchEnvironment["KST_UI_TEST_JOURNEY_PROBE"]="1"
        var manifest=try JSONSerialization.jsonObject(with:Data(base64Encoded:app.launchEnvironment["KST_UI_TEST_MANIFEST"]!)!) as! [String:Any]
        var kinds=manifest["kinds"] as! [[String:Any]]
        kinds.append(["id":"other-kind","reviewed":true,"sourceVersion":1,"labels":[["locale":"en","sourceVersion":1,"reviewed":true,"text":"Other category"]]])
        manifest["kinds"]=kinds;app.launchEnvironment["KST_UI_TEST_MANIFEST"]=try JSONSerialization.data(withJSONObject:manifest).base64EncodedString()
        var book=try JSONSerialization.jsonObject(with:Data(base64Encoded:app.launchEnvironment["KST_UI_TEST_PLANS"]!)!) as! [String:Any]
        var plans=book["plans"] as! [[String:Any]],input=plans[0]["input"] as! [String:Any]
        input["kindID"]="other-kind";plans[0]["input"]=input;book["plans"]=plans
        app.launchEnvironment["KST_UI_TEST_PLANS"]=try JSONSerialization.data(withJSONObject:book).base64EncodedString()
        app.launch();app.buttons["tab.learn"].tap();app.buttons["learning.start"].tap();app.buttons["learning.addPlan"].tap();app.buttons["Alpha"].tap()
        app.buttons["plan.close"].tap();refreshJourneyDigest(app);let before=app.buttons["journey.probe"].value as? String
        app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","plan.row.")).firstMatch.tap()
        app.textFields["journey.memo"].tap();app.textFields["journey.memo"].typeText(" saved")
        app.buttons["journey.save"].tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:app.buttons["journey.save"])],timeout:5),.completed)
        XCTAssertEqual(app.staticTexts["journey.detailName"].label,"Stop 000")
        XCTAssertFalse(app.staticTexts["trip.error"].exists)
        refreshJourneyDigest(app);XCTAssertNotEqual(app.buttons["journey.probe"].value as? String,before)
        app.buttons["journey.exit"].tap()
        XCTAssertTrue(app.otherElements["learning.card"].waitForExistence(timeout:5));XCTAssertFalse(app.buttons["learning.undo"].exists)
    }

    @MainActor
    func testSplitMemoSaveFailureKeepsRecordUntilRetry() throws {
        let app=try journeyApp(count:1);app.launchEnvironment["KST_UI_TEST_JOURNEY_PROBE"]="1";app.launchEnvironment["KST_UI_TEST_FAIL_PLAN_SAVE"]="1"
        app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap()
        refreshJourneyDigest(app);let before=app.buttons["journey.probe"].value as? String
        app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","plan.row.")).firstMatch.tap()
        app.textFields["journey.memo"].tap();app.textFields["journey.memo"].typeText(" retry")
        let typed=app.textFields["journey.memo"].value as? String
        app.buttons["journey.save"].tap()
        XCTAssertTrue(app.staticTexts["trip.error"].waitForExistence(timeout:5))
        XCTAssertEqual(app.textFields["journey.memo"].value as? String,typed)
        refreshJourneyDigest(app);XCTAssertEqual(app.buttons["journey.probe"].value as? String,before)
        app.buttons["trip.retry"].tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:app.buttons["journey.save"])],timeout:5),.completed)
        XCTAssertFalse(app.staticTexts["trip.error"].exists)
        refreshJourneyDigest(app);XCTAssertNotEqual(app.buttons["journey.probe"].value as? String,before)
        app.terminate();app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap()
        app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","plan.row.")).firstMatch.tap()
        XCTAssertEqual(app.textFields["journey.memo"].value as? String,typed)
    }

    @MainActor
    func testUnknownZoneTripListBrowseDoesNotAskForToday() throws {
        let app=try journeyApp(count:1)
        let catalog=try JSONSerialization.jsonObject(with:Data(base64Encoded:app.launchEnvironment["KST_UI_TEST_TRIPS"]!)!) as! [String:Any]
        let legacy=(catalog["trips"] as! [[String:Any]]).first{$0["name"] as? String == "Legacy"}!
        var book=try JSONSerialization.jsonObject(with:Data(base64Encoded:app.launchEnvironment["KST_UI_TEST_PLANS"]!)!) as! [String:Any]
        var plans=book["plans"] as! [[String:Any]],input=plans[0]["input"] as! [String:Any]
        plans[0]["tripID"]=legacy["id"];input["date"]="2026-11-03";plans[0]["input"]=input;book["plans"]=plans
        app.launchEnvironment["KST_UI_TEST_PLANS"]=try JSONSerialization.data(withJSONObject:book).base64EncodedString()
        app.launch();app.buttons["tab.trip"].tap();app.buttons["Legacy"].tap()
        XCTAssertTrue(app.staticTexts["trip.selectedDate"].waitForExistence(timeout:5))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        XCTAssertEqual(app.staticTexts["trip.selectedDate"].label,"Nov 3, 2026")
        app.buttons["trip.today"].tap();XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout:5))
        app.alerts.buttons["Cancel"].tap()
        XCTAssertEqual(app.staticTexts["trip.selectedDate"].label,"Nov 3, 2026")
    }

    @MainActor
    func testTripUnknownZoneOnlyAsksForTodayAndRetriesOriginalTarget() throws {
        let app=try tripApp();app.launchEnvironment["KST_UI_TEST_FAIL_TRIP_COMMIT"]="1"
        app.launch();app.buttons["tab.trip"].tap()
        XCTAssertTrue(app.buttons["Browse dates for Legacy"].waitForExistence(timeout:5));app.buttons["Browse dates for Legacy"].tap()
        calendarDay(app,"2026-11-03").tap();XCTAssertFalse(app.alerts.firstMatch.exists)
        app.buttons["trip.today"].tap();XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout:3))
        app.alerts.buttons.matching(NSPredicate(format:"label == %@","Cancel")).firstMatch.tap()
        XCTAssertEqual(app.staticTexts["trip.selectedDate"].label,"Nov 3, 2026")
        app.buttons["trip.today"].tap();app.alerts.buttons.matching(NSPredicate(format:"label == %@","Confirm")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["trip.error"].waitForExistence(timeout:5))
        XCTAssertEqual(app.staticTexts["trip.selectedDate"].label,"Nov 3, 2026")
        app.buttons["trip.retry"].tap()
        let expected=XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@","Nov 2, 2026"),object:app.staticTexts["trip.selectedDate"])
        XCTAssertEqual(XCTWaiter.wait(for:[expected],timeout:5),.completed)
        XCTAssertEqual(app.staticTexts["trip.selectedName"].label,"Legacy")
        app.terminate();app.launch();app.buttons["tab.trip"].tap();app.buttons["Legacy"].tap()
        XCTAssertTrue(app.staticTexts["trip.selectedDate"].waitForExistence(timeout:5));XCTAssertFalse(app.alerts.firstMatch.exists)
    }
    @MainActor
    func testLearnPlanDraftTargetChangeAndReturnPreserveLearning() throws {
        let app=try tripApp();app.launch();app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout:5));app.buttons["learning.start"].tap()
        XCTAssertTrue(app.buttons["learning.addPlan"].waitForExistence(timeout:5));XCTAssertFalse(app.staticTexts["learning.meaning"].exists)
        app.buttons["learning.addPlan"].tap();app.buttons["Alpha"].tap()
        XCTAssertTrue(app.textFields["plan.store"].waitForExistence(timeout:5));app.textFields["plan.store"].tap();app.textFields["plan.store"].typeText("Manual cafe")
        app.textFields["plan.memo"].tap();app.textFields["plan.memo"].typeText("Keep memo")
        app.collectionViews.firstMatch.swipeDown()
        app.buttons["plan.trip"].tap()
        let options=app.buttons.matching(NSPredicate(format:"label == %@","Beta")).allElementsBoundByIndex
        guard let option=options.first(where:{$0.isHittable}) else {XCTFail("Target trip menu option unavailable");return}
        option.tap()
        XCTAssertEqual(app.textFields["plan.store"].value as? String,"Manual cafe")
        XCTAssertEqual(app.textFields["plan.memo"].value as? String,"Keep memo")
        app.buttons["plan.close"].tap();app.navigationBars.buttons.firstMatch.tap()
        XCTAssertFalse(app.staticTexts["learning.meaning"].exists)
        app.terminate();app.launch();app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.addPlan"].waitForExistence(timeout:5));app.buttons["learning.addPlan"].tap();app.buttons["Beta"].tap()
        XCTAssertTrue(app.textFields["plan.memo"].waitForExistence(timeout:5))
        XCTAssertEqual(app.textFields["plan.memo"].value as? String,"Keep memo")
        app.buttons["plan.save"].tap();XCTAssertTrue(app.staticTexts["plan.saved"].waitForExistence(timeout:5));XCTAssertEqual(app.staticTexts["plan.savedDate"].label,"Nov 3, 2026");app.buttons["plan.done"].tap()
        XCTAssertTrue(app.otherElements["learning.card"].waitForExistence(timeout:5));XCTAssertFalse(app.staticTexts["learning.meaning"].exists)
        XCTAssertEqual(app.staticTexts["learning.korean"].label,"시험 0")
        XCTAssertFalse(app.buttons["learning.undo"].exists)
    }

    @MainActor
    func testPlanContinueDraftKeepsBothInputsAndRetriesSave() throws {
        let app=try tripApp();app.launchEnvironment["KST_UI_TEST_FAIL_PLAN_SAVE"]="1"
        app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["trip.add"].tap()
        XCTAssertTrue(app.buttons["plan.kind"].waitForExistence(timeout:5));app.buttons["plan.kind"].tap();app.buttons["Test category"].tap()
        app.textFields["plan.memo"].tap();app.textFields["plan.memo"].typeText("Original")
        app.textFields["plan.time"].tap();app.textFields["plan.time"].typeText("12:")
        XCTAssertFalse(app.buttons["plan.save"].isEnabled)
        app.buttons["plan.close"].tap();app.buttons["journey.calendar"].tap();calendarDay(app,"2026-11-03").tap();app.buttons["trip.add"].tap()
        app.textFields["plan.memo"].tap();app.textFields["plan.memo"].typeText("Current")
        app.buttons["Continue draft: Nov 2, 2026"].tap()
        XCTAssertEqual(app.textFields["plan.memo"].value as? String,"Original")
        XCTAssertEqual(app.textFields["plan.time"].value as? String,"12:")
        app.buttons["plan.close"].tap();app.terminate()
        app.launchEnvironment["KST_UI_TEST_NOW"]="1793635200"
        app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["trip.add"].tap()
        XCTAssertTrue(app.textFields["plan.memo"].waitForExistence(timeout:5));XCTAssertEqual(app.textFields["plan.memo"].value as? String,"Current")
        app.buttons["Continue draft: Nov 2, 2026"].tap()
        app.textFields["plan.time"].tap();app.textFields["plan.time"].typeText("30")
        app.buttons["plan.save"].tap();XCTAssertTrue(app.staticTexts["plan.error"].waitForExistence(timeout:5))
        XCTAssertFalse(app.staticTexts["plan.saved"].exists)
        XCTAssertEqual(app.textFields["plan.memo"].value as? String,"Original")
        app.collectionViews.firstMatch.swipeUp()
        XCTAssertTrue(app.buttons["plan.retry"].waitForExistence(timeout:5))
        app.buttons["plan.retry"].tap();XCTAssertTrue(app.staticTexts["plan.saved"].waitForExistence(timeout:5))
        XCTAssertFalse(app.staticTexts["plan.error"].exists)
        app.buttons["plan.done"].tap()
        XCTAssertEqual(app.staticTexts["trip.selectedDate"].label,"Nov 2, 2026")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","plan.row.")).count,1)
    }

    @MainActor
    func testFailedContinueDraftDoesNotCopyOtherDraftTime() throws {
        let app=try tripApp();app.launchEnvironment["KST_UI_TEST_BLOCK_DRAFT_MEMO"]="Blocked"
        app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["trip.add"].tap()
        app.textFields["plan.time"].tap();app.textFields["plan.time"].typeText("09:00")
        app.buttons["plan.close"].tap();app.buttons["journey.calendar"].tap();calendarDay(app,"2026-11-03").tap();app.buttons["trip.add"].tap()
        app.textFields["plan.time"].tap();app.textFields["plan.time"].typeText("12:00")
        app.textFields["plan.memo"].tap();app.textFields["plan.memo"].typeText("Blocked")
        app.buttons["Continue draft: Nov 2, 2026"].tap()
        XCTAssertTrue(app.staticTexts["plan.error"].waitForExistence(timeout:5))
        XCTAssertEqual(app.textFields["plan.memo"].value as? String,"Blocked")
        XCTAssertEqual(app.textFields["plan.time"].value as? String,"12:00")
    }

    @MainActor
    func testSavedPlanDateEditKeepsPlanIdentityAndManualStore() throws {
        let app=try tripApp();app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["trip.add"].tap()
        XCTAssertTrue(app.buttons["plan.kind"].waitForExistence(timeout:5));app.buttons["plan.kind"].tap();app.buttons["Test category"].tap()
        app.textFields["plan.store"].tap();app.textFields["plan.store"].typeText("Offline store")
        app.buttons["plan.save"].tap();XCTAssertTrue(app.staticTexts["plan.saved"].waitForExistence(timeout:5));app.buttons["plan.done"].tap()
        let row=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","plan.row.")).firstMatch
        let id=row.identifier;row.tap();app.buttons["journey.edit"].tap()
        XCTAssertTrue(app.textFields["plan.store"].waitForExistence(timeout:5));XCTAssertEqual(app.textFields["plan.store"].value as? String,"Offline store")
        app.datePickers["plan.date"].tap()
        let days=app.buttons.matching(NSPredicate(format:"label == %@ OR label CONTAINS %@ OR label CONTAINS %@","4","November 4","11월 4일")).allElementsBoundByIndex
        guard let day=days.first(where:{$0.isHittable}) else {XCTFail("Native calendar day unavailable: \(app.debugDescription)");return}
        day.tap();app.navigationBars["Visit plan"].tap()
        app.buttons["plan.save"].tap();XCTAssertTrue(app.staticTexts["plan.saved"].waitForExistence(timeout:5))
        XCTAssertEqual(app.staticTexts["plan.savedDate"].label,"Nov 4, 2026");app.buttons["plan.done"].tap()
        XCTAssertTrue(app.buttons[id].waitForExistence(timeout:5))
        app.terminate();app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["journey.calendar"].tap()
        let targetDay = calendarDay(app,"2026-11-04")
        let beforeDay = XCTAttachment(screenshot:app.screenshot());beforeDay.name="Trip before date selection";beforeDay.lifetime = .keepAlways;add(beforeDay)
        targetDay.tap()
        let afterDay = XCTAttachment(screenshot:app.screenshot());afterDay.name="Trip after date selection";afterDay.lifetime = .keepAlways;add(afterDay)
        XCTAssertTrue(app.buttons[id].waitForExistence(timeout:5));app.buttons[id].tap();app.buttons["journey.edit"].tap()
        XCTAssertEqual(app.textFields["plan.store"].value as? String,"Offline store")
    }

    @MainActor
    func testTripCreationCalendarAndRelaunch() {
        let app=XCUIApplication()
        app.launchEnvironment["KST_UI_TEST_STORAGE_ID"]=UUID().uuidString
        app.launchEnvironment["KST_UI_TEST_NOW"]="1793628000"
        app.launch(); app.buttons["tab.trip"].tap()
        XCTAssertTrue(app.buttons["trip.new"].waitForExistence(timeout:5))
        app.buttons["trip.new"].tap()
        app.textFields["trip.name"].tap(); app.textFields["trip.name"].typeText("My trip")
        app.buttons["trip.create"].tap()
        XCTAssertTrue(app.staticTexts["trip.selectedName"].waitForExistence(timeout:5))
        XCTAssertEqual(app.staticTexts["trip.selectedName"].label,"My trip")
        app.terminate();app.launch();app.buttons["tab.trip"].tap()
        XCTAssertTrue(app.buttons["My trip"].waitForExistence(timeout:5))
    }

    @MainActor
    func testTripCreationFailureRetriesSameTripOnce() {
        let app=XCUIApplication()
        app.launchEnvironment["KST_UI_TEST_STORAGE_ID"]=UUID().uuidString
        app.launchEnvironment["KST_UI_TEST_NOW"]="1793628000"
        app.launchEnvironment["KST_UI_TEST_FAIL_TRIP_COMMIT"]="1"
        app.launch();app.buttons["tab.trip"].tap();app.buttons["trip.new"].tap()
        app.textFields["trip.name"].tap();app.textFields["trip.name"].typeText("Retry trip")
        app.buttons["trip.create"].tap()
        let retry=app.buttons.matching(NSPredicate(format:"label == %@","Retry")).allElementsBoundByIndex.first{$0.isHittable}
        XCTAssertNotNil(retry);retry?.tap()
        XCTAssertTrue(app.staticTexts["trip.selectedName"].waitForExistence(timeout:5))
        XCTAssertEqual(app.staticTexts["trip.selectedName"].label,"Retry trip")
        app.terminate();app.launch();app.buttons["tab.trip"].tap()
        XCTAssertTrue(app.buttons["Retry trip"].waitForExistence(timeout:5))
        XCTAssertEqual(app.buttons.matching(identifier:"Retry trip").count,1)
    }

    @MainActor
    func testQuizEmptyScopeDoesNotStartOrWriteHistory() {
        let app = XCUIApplication()
        app.launchEnvironment["KST_UI_TEST_STORAGE_ID"] = UUID().uuidString
        app.launch(); app.buttons["tab.quiz"].tap();openQuizSettings(app)
        XCTAssertTrue(app.buttons["quiz.start"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["quiz.availabilityError"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["quiz.start"].isEnabled)
        XCTAssertFalse(app.buttons["quiz.next"].exists)
        app.buttons["quiz.settings.close"].tap()
        XCTAssertEqual(app.staticTexts["quiz.history"].label, "Completed rounds: 0")
    }

    @MainActor
    func testRatingBusyLeaveResume() throws {
        let app = try learningApp()
        app.launchEnvironment["KST_UI_TEST_FAIL_LEARNING_COMMIT"] = "999"
        app.launchEnvironment["KST_UI_TEST_DELAY_LEARNING_COMMIT"] = "3"
        app.launch(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout: 5)); app.buttons["learning.start"].tap()
        let card = app.otherElements["learning.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 5)); card.tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5)); card.swipeRight()
        let leave = app.buttons["learning.leave"]
        XCTAssertFalse(leave.isEnabled)
        XCTAssertEqual(app.staticTexts["learning.korean"].label, "시험 0")
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: leave)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 15), .completed)
        leave.tap(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.undo"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.korean"].label, "시험 1")
        app.buttons["learning.undo"].tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.korean"].label, "시험 0")
    }

    @MainActor
    func testLearningBusyLeaveAndSettingsCycle() throws {
        let app = try learningApp()
        let data = Data(base64Encoded: app.launchEnvironment["KST_UI_TEST_MANIFEST"]!)!
        var manifest = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        manifest["signs"] = Array((manifest["signs"] as! [[String: Any]]).prefix(1))
        app.launchEnvironment["KST_UI_TEST_MANIFEST"] = try JSONSerialization.data(withJSONObject: manifest).base64EncodedString()
        app.launchEnvironment["KST_UI_TEST_FAIL_LEARNING_COMMIT"] = "999"
        app.launchEnvironment["KST_UI_TEST_DELAY_LEARNING_COMMIT"] = "4"
        app.launch(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout: 5)); app.buttons["learning.start"].tap()
        let card = app.otherElements["learning.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 5)); card.tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5)); card.swipeRight()
        XCTAssertTrue(app.staticTexts["learning.result.evaluations"].waitForExistence(timeout: 5))
        app.buttons["learning.settings"].tap()
        XCTAssertTrue(app.buttons["learning.reset"].waitForExistence(timeout: 5)); app.buttons["learning.reset"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        app.alerts.firstMatch.buttons.matching(identifier: "learning.reset.confirm").firstMatch.tap()
        let leave = app.buttons["learning.leave"]
        XCTAssertFalse(leave.isEnabled, "X must not dismiss while the cycle is saving")
        XCTAssertTrue(app.staticTexts["learning.result.evaluations"].exists)
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: leave)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 15), .completed)
        XCTAssertFalse(app.staticTexts["learning.result.evaluations"].exists)
        leave.tap(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout: 5))
        app.buttons["learning.start"].tap()
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.korean"].label, "시험 0")
    }

    @MainActor
    func testCycleCancelFailureLeaveRetryAndRelaunch() throws {
        let app = try learningApp()
        let data = Data(base64Encoded: app.launchEnvironment["KST_UI_TEST_MANIFEST"]!)!
        var manifest = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        manifest["signs"] = Array((manifest["signs"] as! [[String: Any]]).prefix(1))
        app.launchEnvironment["KST_UI_TEST_MANIFEST"] = try JSONSerialization.data(withJSONObject: manifest).base64EncodedString()
        app.launchEnvironment["KST_UI_TEST_FAIL_LEARNING_COMMIT"] = "4"
        app.launch(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout: 5))
        app.buttons["learning.start"].tap()
        let card = app.otherElements["learning.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 5)); card.tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5)); card.swipeRight()
        // HTML Done changes only presentation; cycle cancellation/failure must retain the saved result.
        XCTAssertTrue(app.buttons["learning.result.done"].waitForExistence(timeout: 5)); app.buttons["learning.result.done"].tap()
        XCTAssertTrue(app.buttons["learning.startAgain"].waitForExistence(timeout: 5))
        app.buttons["learning.startAgain"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        app.alerts.firstMatch.buttons.matching(identifier: "learning.reset.cancel").firstMatch.tap()
        XCTAssertEqual(app.buttons["learning.status.know"].value as? String, "1")
        app.buttons["learning.leave"].tap(); app.buttons["tab.learn"].tap()
        XCTAssertEqual(app.staticTexts["learning.result.evaluations"].label, "Evaluations: 1")
        app.buttons["learning.result.done"].tap()
        XCTAssertTrue(app.buttons["learning.startAgain"].waitForExistence(timeout: 5))
        app.buttons["learning.startAgain"].tap(); app.alerts.firstMatch.buttons.matching(identifier: "learning.reset.confirm").firstMatch.tap()
        XCTAssertTrue(app.staticTexts["learning.error"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["learning.status.know"].value as? String, "1")
        app.buttons["learning.leave"].tap(); app.buttons["tab.learn"].tap()
        XCTAssertEqual(app.staticTexts["learning.result.evaluations"].label, "Evaluations: 1")
        XCTAssertTrue(app.buttons["learning.retry"].waitForExistence(timeout: 5)); app.buttons["learning.retry"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["learning.result.evaluations"].exists)
        app.terminate(); app.launch(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout: 5)); app.buttons["learning.start"].tap()
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.korean"].label, "시험 0")
        XCTAssertFalse(app.staticTexts["learning.meaning"].exists)
    }

    @MainActor
    func testRatingFailureLeaveResumeRetryUndo() throws {
        let app = try learningApp()
        app.launchEnvironment["KST_UI_TEST_FAIL_LEARNING_COMMIT"] = "3"
        app.launch(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout: 5)); app.buttons["learning.start"].tap()
        let card = app.otherElements["learning.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 5)); card.tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5)); card.swipeRight()
        XCTAssertTrue(app.staticTexts["learning.error"].waitForExistence(timeout: 5))
        app.buttons["learning.leave"].tap(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.retry"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.korean"].label, "시험 0")
        app.buttons["learning.retry"].tap()
        XCTAssertTrue(app.buttons["learning.undo"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.korean"].label, "시험 1")
        app.buttons["learning.undo"].tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.korean"].label, "시험 0")
        app.buttons["learning.leave"].tap(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.meaning"].label, "Meaning 0 en")
    }

    @MainActor
    func testLearningRevealSwipeAndRelaunch() throws {
        let app = try learningApp(); app.launch()
        app.buttons["tab.learn"].tap()
        guard app.buttons["learning.start"].waitForExistence(timeout: 5) else { XCTFail("Learning start is missing"); return }
        app.buttons["learning.start"].tap()
        let card = app.otherElements["learning.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["learning.meaning"].exists)
        card.swipeRight()
        XCTAssertFalse(app.staticTexts["learning.meaning"].exists)
        card.tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.meaning"].label, "Meaning 0 en")
        card.swipeRight()
        XCTAssertTrue(app.staticTexts["learning.korean"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.korean"].label, "시험 1")
        XCTAssertFalse(app.staticTexts["learning.meaning"].exists)
        app.terminate(); app.launch(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.staticTexts["learning.korean"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.korean"].label, "시험 1")
        app.buttons["learning.undo"].tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.meaning"].label, "Meaning 0 en")
    }
    @MainActor
    func testZoomAccessibleControlsBoundariesAndOpaqueFallback() throws {
        for opaque in [false,true] {
            let app=try learningApp()
            if opaque {
                app.launchEnvironment["KST_UI_TEST_OPAQUE_PHOTO_CONTROLS"]="1"
                app.launchArguments += ["-UIPreferredContentSizeCategoryName","UICTContentSizeCategoryAccessibilityXXXL"]
            }
            app.launch();app.buttons["tab.learn"].tap()
            XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout:5));app.buttons["learning.start"].tap()
            XCTAssertTrue(app.buttons["learning.zoom"].waitForExistence(timeout:5));app.buttons["learning.zoom"].tap()
            let smaller=app.buttons["learning.zoom.out"],larger=app.buttons["learning.zoom.in"],close=app.buttons["learning.zoom.close"]
            guard smaller.waitForExistence(timeout:5) else {XCTFail("Accessible zoom-out control missing");return}
            XCTAssertFalse(smaller.isEnabled)
            for button in [smaller,larger] {
                XCTAssertGreaterThanOrEqual(button.frame.width,44,button.identifier)
                XCTAssertGreaterThanOrEqual(button.frame.height,44,button.identifier)
                XCTAssertFalse(button.label.isEmpty)
            }
            let photo=app.images["learning.zoom.photo"]
            XCTAssertEqual(photo.value as? String,"100%")
            for _ in 0..<3 {larger.tap()}
            XCTAssertFalse(larger.isEnabled);XCTAssertEqual(photo.value as? String,"400%")
            for _ in 0..<3 {smaller.tap()}
            XCTAssertFalse(smaller.isEnabled);XCTAssertEqual(photo.value as? String,"100%")
            let capture=XCTAttachment(screenshot:app.screenshot());capture.name=opaque ? "photo-opaque-large-text":"photo-glass";capture.lifetime = .keepAlways;add(capture)
            // System toolbar AX bounds describe the glyph; verify the real 44pt touch target.
            XCTAssertFalse(close.label.isEmpty)
            for offset in [-21.0,21.0] {
                close.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5)).withOffset(CGVector(dx:0,dy:offset)).tap()
                XCTAssertTrue(app.buttons["learning.zoom"].waitForExistence(timeout:5))
                XCTAssertFalse(close.exists)
                if offset<0 {app.buttons["learning.zoom"].tap();XCTAssertTrue(close.waitForExistence(timeout:5))}
            }
            XCTAssertFalse(app.staticTexts["learning.meaning"].exists)
            XCTAssertEqual(app.staticTexts["learning.korean"].label,"시험 0")
            app.terminate();app.launch();app.buttons["tab.learn"].tap()
            XCTAssertTrue(app.staticTexts["learning.korean"].waitForExistence(timeout:5))
            XCTAssertEqual(app.staticTexts["learning.korean"].label,"시험 0")
            XCTAssertFalse(app.staticTexts["learning.meaning"].exists)
            app.terminate()
        }
    }

    @MainActor
    func testZoomPreservesHiddenAndRevealedLearningCard() throws {
        let app = try learningApp(); app.launch(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout: 5)); app.buttons["learning.start"].tap()
        guard app.buttons["learning.zoom"].waitForExistence(timeout: 5) else { XCTFail("Zoom is missing"); return }
        app.buttons["learning.zoom"].tap()
        XCTAssertTrue(app.buttons["learning.zoom.close"].waitForExistence(timeout: 5))
        app.buttons["learning.zoom.in"].tap()
        app.images["learning.zoom.photo"].swipeRight()
        app.buttons["learning.zoom.close"].tap()
        XCTAssertFalse(app.staticTexts["learning.meaning"].exists)
        XCTAssertEqual(app.staticTexts["learning.korean"].label, "시험 0")
        app.otherElements["learning.card"].tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5))
        app.buttons["learning.zoom"].tap(); app.buttons["learning.zoom.close"].tap()
        XCTAssertEqual(app.staticTexts["learning.meaning"].label, "Meaning 0 en")
        XCTAssertFalse(app.buttons["learning.undo"].exists)
    }

    @MainActor
    func testLearningResultAndHomeCountUseSavedRatings() throws {
        let app = try learningApp()
        var manifest = try JSONSerialization.jsonObject(with: Data(base64Encoded: app.launchEnvironment["KST_UI_TEST_MANIFEST"]!)!) as! [String: Any]
        manifest["signs"] = Array((manifest["signs"] as! [[String: Any]]).prefix(1))
        app.launchEnvironment["KST_UI_TEST_MANIFEST"] = try JSONSerialization.data(withJSONObject: manifest).base64EncodedString()
        app.launch(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout: 5)); app.buttons["learning.start"].tap()
        XCTAssertTrue(app.otherElements["learning.card"].waitForExistence(timeout: 5))
        app.otherElements["learning.card"].tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5))
        app.otherElements["learning.card"].swipeLeft()
        XCTAssertTrue(app.staticTexts["learning.result.evaluations"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.result.evaluations"].label, "Evaluations: 1")
        XCTAssertEqual(app.staticTexts["learning.result.unique"].label, "Different signs: 1")
        XCTAssertEqual(app.staticTexts["learning.result.again"].label, "Study again: 1")
        // The result lists saved ratings by stable sign ID, independently of the next queue.
        XCTAssertTrue(app.staticTexts["learning.result.sign.s0"].exists)
        XCTAssertFalse(app.buttons["learning.start"].exists, "The result and the next-round home are separate presentation states")
        let capture = XCTAttachment(screenshot: app.screenshot()); capture.name = "Harmony Learn saved result"; capture.lifetime = .keepAlways; add(capture)
        app.buttons["learning.result.done"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["learning.result.evaluations"].exists)
        app.buttons["learning.leave"].tap()
        XCTAssertTrue(app.staticTexts["learning.homeCount"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.homeCount"].label, "Session evaluations: 1")
    }

    @MainActor
    func testLanguageApplyRelaunchAndCycleUnavailableDuringRun() throws {
        let app = try learningApp(); app.launch(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout: 5)); app.buttons["learning.start"].tap()
        XCTAssertTrue(app.otherElements["learning.card"].waitForExistence(timeout: 5))
        app.otherElements["learning.card"].tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5)); app.otherElements["learning.card"].swipeRight()
        app.otherElements["learning.card"].tap()
        guard app.buttons["learning.settings"].waitForExistence(timeout: 5) else { XCTFail("Learning settings missing"); return }
        app.buttons["learning.settings"].tap(); app.buttons["learning.language.ja"].tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.meaning"].label, "Meaning 1 ja")
        XCTAssertFalse(app.buttons["learning.undo"].exists)
        app.terminate(); app.launch(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.meaning"].label, "Meaning 1 ja")
        // A partial run cannot start a new cycle or erase its history.
        app.buttons["learning.settings"].tap()
        XCTAssertFalse(app.buttons["learning.reset"].isEnabled)
        app.buttons["learning.settings.close"].tap()
        app.buttons["learning.leave"].tap(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.meaning"].label, "Meaning 1 ja")
    }

    @MainActor
    func testTripReturnAndFailedSaveRetryKeepOriginalLearningTarget() throws {
        let app = try learningApp()
        app.launchEnvironment["KST_UI_TEST_FAIL_LEARNING_COMMIT"] = "3"
        app.launch(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout: 5)); app.buttons["learning.start"].tap()
        XCTAssertTrue(app.otherElements["learning.card"].waitForExistence(timeout: 5)); app.otherElements["learning.card"].tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5)); app.otherElements["learning.card"].swipeRight()
        guard app.staticTexts["learning.error"].waitForExistence(timeout: 5) else { XCTFail("Injected save failure missing"); return }
        XCTAssertEqual(app.staticTexts["learning.meaning"].label, "Meaning 0 en")
        app.buttons["tab.trip"].tap()
        XCTAssertTrue(app.navigationBars["Trip"].waitForExistence(timeout: 5))
        app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.retry"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.meaning"].label, "Meaning 0 en")
        app.buttons["learning.retry"].tap()
        XCTAssertTrue(app.buttons["learning.undo"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.korean"].label, "시험 1")
        app.buttons["tab.trip"].tap(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.undo"].waitForExistence(timeout: 5)); app.buttons["learning.undo"].tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.meaning"].label, "Meaning 0 en")
        app.buttons["learning.leave"].tap()
        XCTAssertTrue(app.staticTexts["learning.homeCount"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.homeCount"].label, "Session evaluations: 0")
        app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.meaning"].label, "Meaning 0 en")
    }

    @MainActor
    func testUndecodablePhotoCannotBecomeLearningCardEvenWithMatchingChecksum() throws {
        let app = try learningApp()
        let bytes = Data("synthetic non-image bytes".utf8)
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        let raw = try XCTUnwrap(app.launchEnvironment["KST_UI_TEST_MANIFEST"])
        let data = try XCTUnwrap(Data(base64Encoded: raw))
        var manifest = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var signs = try XCTUnwrap(manifest["signs"] as? [[String: Any]])
        for index in signs.indices {
            var photo = try XCTUnwrap(signs[index]["photo"] as? [String: Any]); photo["sha256"] = digest; signs[index]["photo"] = photo
        }
        manifest["signs"] = signs
        app.launchEnvironment["KST_UI_TEST_MANIFEST"] = try JSONSerialization.data(withJSONObject: manifest).base64EncodedString()
        app.launchEnvironment["KST_UI_TEST_PHOTO"] = bytes.base64EncodedString()
        app.launch(); app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.staticTexts["empty.learn"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["learning.unavailableCount"].label, "Unavailable: 5")
        XCTAssertFalse(app.buttons["learning.start"].exists)
    }

    @MainActor
    func notificationApp(kind:String="visit",missing:Bool=false) throws -> (XCUIApplication,String) {
        let app=try journeyApp(count:1)
        var book=try JSONSerialization.jsonObject(with:Data(base64Encoded:app.launchEnvironment["KST_UI_TEST_PLANS"]!)!) as! [String:Any]
        var plans=book["plans"] as! [[String:Any]],plan=plans[0],input=plan["input"] as! [String:Any]
        input["time"]="18:00";plan["input"]=input;plans[0]=plan;book["plans"]=plans
        app.launchEnvironment["KST_UI_TEST_PLANS"]=try JSONSerialization.data(withJSONObject:book).base64EncodedString()
        var payload:[String:Any] = ["schemaVersion":1,"kind":kind,"tripID":plan["tripID"]!,"localDate":"2026-11-02","localTime":"18:00","timeZoneID":"Asia/Seoul","targetRevision":1]
        if kind == "visit" {payload["planID"]=missing ? UUID().uuidString:plan["id"]!}
        app.launchEnvironment["KST_UI_TEST_NOTIFICATION_PAYLOAD"]=try JSONSerialization.data(withJSONObject:payload).base64EncodedString()
        return (app,plan["id"] as! String)
    }
    @MainActor
    func testNotificationVisitOpensOriginalTripAndMissingTargetDoesNotSubstitute() throws {
        let (app,id)=try notificationApp();app.launch();app.buttons["tab.trip"].tap();app.buttons["Beta"].tap()
        app.buttons["notifications.testTap"].tap()
        XCTAssertTrue(app.staticTexts["journey.detailName"].waitForExistence(timeout:5))
        XCTAssertEqual(app.staticTexts["journey.detailName"].label,"Stop 000")
        XCTAssertEqual(app.scrollViews["journey.detail"].value as? String,id)
        app.terminate()
        let (missing,_)=try notificationApp(missing:true);missing.launch();missing.buttons["tab.trip"].tap();missing.buttons["Beta"].tap()
        missing.buttons["notifications.testTap"].tap()
        XCTAssertTrue(missing.staticTexts["notifications.targetMissing"].waitForExistence(timeout:5))
        XCTAssertEqual(missing.staticTexts["trip.selectedName"].label,"Beta")
        XCTAssertFalse(missing.staticTexts["journey.detailName"].exists)
    }
    @MainActor
    func testNotificationEveningColdStartKeepsPayloadDay() throws {
        let (app,_)=try notificationApp(kind:"evening");app.launchEnvironment["KST_UI_TEST_NOTIFICATION_COLD"]="1"
        app.launch();XCTAssertTrue(app.staticTexts["diary.date"].waitForExistence(timeout:5))
        XCTAssertEqual(app.staticTexts["diary.date"].label,"Nov 2, 2026")
        app.buttons["diary.writeDay"].tap();XCTAssertEqual(app.staticTexts["diary.recordDate"].label,"Nov 2, 2026")
    }

    @MainActor
    func testNotificationPhotoProcessingHoldsNavigationAndRestoresOriginalDraft() throws {
        let (app,id)=try notificationApp();app.launchEnvironment["KST_UI_TEST_PHOTO_DELAY"]="15000000000"
        app.launch();app.buttons["tab.trip"].tap();app.buttons["Alpha"].tap();app.buttons["journey.diary"].tap();app.buttons["diary.writeDay"].tap()
        app.textViews["diary.text"].tap();app.textViews["diary.text"].typeText("Original day photo")
        app.buttons["diary.testPhoto"].tap();XCTAssertTrue(app.staticTexts["diary.photoPending"].waitForExistence(timeout:5))
        app.buttons["notifications.testTap"].tap()
        XCTAssertTrue(app.staticTexts["notifications.navigationHeld"].waitForExistence(timeout:5))
        XCTAssertEqual(app.staticTexts["diary.recordDate"].label,"Nov 2, 2026")
        XCTAssertFalse(app.staticTexts["journey.detailName"].exists)
        XCTAssertTrue(app.buttons["diary.photo.0"].waitForExistence(timeout:25))
        app.buttons["notifications.openRetry"].tap()
        XCTAssertTrue(app.staticTexts["journey.detailName"].waitForExistence(timeout:5));XCTAssertEqual(app.scrollViews["journey.detail"].value as? String,id)
        app.buttons["journey.calendar"].tap();calendarDay(app,"2026-11-02").tap();app.buttons["journey.diary"].tap();app.buttons["diary.writeDay"].tap()
        XCTAssertEqual(app.textViews["diary.text"].value as? String,"Original day photo")
        XCTAssertTrue(app.buttons["diary.photo.0"].exists);XCTAssertFalse(app.staticTexts["diary.saved"].exists)
    }
    @MainActor
    func testNotificationPreservesOtherTripPlanDraft() throws {
        let (app,_)=try notificationApp();app.launch();app.buttons["tab.trip"].tap();app.buttons["Beta"].tap();XCTAssertEqual(app.staticTexts["trip.selectedDate"].label,"Nov 3, 2026");app.buttons["trip.add"].tap()
        app.textFields["plan.store"].tap();app.textFields["plan.store"].typeText("Keep Beta draft")
        app.buttons["notifications.testTap"].tap();XCTAssertTrue(app.staticTexts["journey.detailName"].waitForExistence(timeout:5))
        app.buttons["journey.calendar"].tap();app.buttons["Beta"].tap();XCTAssertEqual(app.staticTexts["trip.selectedDate"].label,"Nov 3, 2026");app.buttons["trip.add"].tap()
        XCTAssertEqual(app.textFields["plan.store"].value as? String,"Keep Beta draft")
        XCTAssertFalse(app.staticTexts["plan.saved"].exists)
    }
    @MainActor
    func testNotificationReservationFailureKeepsSettingsAndRetriesWithoutDuplicates() throws {
        let app=try tripApp();app.launchEnvironment["KST_UI_TEST_NOTIFICATIONS"]="fail"
        app.launch();app.buttons["notifications.settings"].tap();app.textFields["notifications.time"].tap();app.textFields["notifications.time"].typeText("21:17")
        app.switches["notifications.evening"].coordinate(withNormalizedOffset:CGVector(dx:0.9,dy:0.5)).tap();app.buttons["notifications.save"].tap()
        XCTAssertTrue(app.staticTexts["notifications.saved"].waitForExistence(timeout:5));XCTAssertTrue(app.staticTexts["notifications.scheduleError"].exists)
        app.buttons["notifications.retry"].tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@","Scheduled reminders: 6"),object:app.staticTexts["notifications.count"])],timeout:5),.completed)
        app.buttons["notifications.retry"].tap();XCTAssertEqual(app.staticTexts["notifications.count"].label,"Scheduled reminders: 6")
        app.terminate();app.launch();app.buttons["notifications.settings"].tap();XCTAssertEqual(app.textFields["notifications.time"].value as? String,"21:17")
    }

    @MainActor
    func testIsolatedOSNotificationDeliveryAndTap() throws {
        let (app,planID)=try notificationApp();app.launchEnvironment.removeValue(forKey:"KST_UI_TEST_NOW");app.launchEnvironment.removeValue(forKey:"KST_UI_TEST_NOTIFICATION_PAYLOAD")
        app.launchEnvironment["KST_UI_TEST_REAL_NOTIFICATIONS"]="1"
        let future=Date().addingTimeInterval(120),formatter=DateFormatter();formatter.locale=Locale(identifier:"en_US_POSIX");formatter.timeZone=TimeZone(identifier:"Asia/Seoul");formatter.dateFormat="yyyy-MM-dd"
        let day=formatter.string(from:future);formatter.dateFormat="HH:mm";let time=formatter.string(from:future)
        var catalog=try JSONSerialization.jsonObject(with:Data(base64Encoded:app.launchEnvironment["KST_UI_TEST_TRIPS"]!)!) as! [String:Any]
        var trip=(catalog["trips"] as! [[String:Any]])[0];trip["startDate"]=day;trip["endDate"]=day;trip["days"]=[["id":UUID().uuidString,"tripID":trip["id"]!,"localDate":day]];catalog["trips"]=[trip]
        app.launchEnvironment["KST_UI_TEST_TRIPS"]=try JSONSerialization.data(withJSONObject:catalog).base64EncodedString()
        var book=try JSONSerialization.jsonObject(with:Data(base64Encoded:app.launchEnvironment["KST_UI_TEST_PLANS"]!)!) as! [String:Any]
        var plan=(book["plans"] as! [[String:Any]])[0],input=plan["input"] as! [String:Any];input["date"]=day;input["time"]=time;plan["input"]=input;book["plans"]=[plan]
        app.launchEnvironment["KST_UI_TEST_PLANS"]=try JSONSerialization.data(withJSONObject:book).base64EncodedString()
        app.launch();app.buttons["notifications.settings"].tap()
        guard app.staticTexts["notifications.realService"].waitForExistence(timeout:3) else {throw XCTSkip("Real OS test requires a separate .notificationtests bundle; regular regressions use an isolated fake.")}
        let springboard=XCUIApplication(bundleIdentifier:"com.apple.springboard")
        if app.buttons["notifications.allow"].exists {
            app.buttons["notifications.allow"].tap()
            let allow=springboard.buttons.matching(NSPredicate(format:"label IN %@",["Allow","허용"])).firstMatch
            XCTAssertTrue(allow.waitForExistence(timeout:5));allow.tap()
        }
        XCTAssertTrue(app.staticTexts["notifications.authorized"].waitForExistence(timeout:5))
        app.switches["notifications.visits"].coordinate(withNormalizedOffset:CGVector(dx:0.9,dy:0.5)).tap();app.buttons["notifications.save"].tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@","Scheduled reminders: 1"),object:app.staticTexts["notifications.count"])],timeout:5),.completed)
        app.buttons["notifications.close"].tap();XCUIDevice.shared.press(.home)
        let notification=springboard.staticTexts["Review your visit plan."]
        XCTAssertTrue(notification.waitForExistence(timeout:140));notification.tap()
        XCTAssertTrue(app.staticTexts["journey.detailName"].waitForExistence(timeout:10));XCTAssertEqual(app.scrollViews["journey.detail"].value as? String,planID)
        XCTAssertEqual(app.staticTexts["trip.selectedDate"].label,day)
    }

    @MainActor
    func testNotificationSettingsExplicitTimePermissionDenialAndRelaunch() throws {
        let app=try tripApp();app.launchEnvironment["KST_UI_TEST_NOTIFICATIONS"]="denied"
        app.launch();app.buttons["notifications.settings"].tap()
        XCTAssertTrue(app.switches["notifications.visits"].waitForExistence(timeout:5))
        XCTAssertEqual(app.switches["notifications.visits"].value as? String,"0")
        XCTAssertEqual(app.switches["notifications.evening"].value as? String,"0")
        XCTAssertEqual(app.textFields["notifications.time"].value as? String,"HH:mm")
        app.switches["notifications.visits"].coordinate(withNormalizedOffset:CGVector(dx:0.9,dy:0.5)).tap()
        XCTAssertEqual(app.switches["notifications.visits"].value as? String,"1");app.buttons["notifications.save"].tap()
        XCTAssertTrue(app.staticTexts["notifications.saved"].waitForExistence(timeout:5))
        XCTAssertTrue(app.staticTexts["notifications.denied"].exists)
        app.terminate();app.launch();app.buttons["notifications.settings"].tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@","1"),object:app.switches["notifications.visits"])],timeout:5),.completed)
        app.textFields["notifications.time"].tap();app.textFields["notifications.time"].typeText("21:17")
        app.switches["notifications.evening"].coordinate(withNormalizedOffset:CGVector(dx:0.9,dy:0.5)).tap()
        XCTAssertEqual(app.switches["notifications.evening"].value as? String,"1");app.buttons["notifications.save"].tap()
        XCTAssertTrue(app.staticTexts["notifications.saved"].waitForExistence(timeout:5))
        app.terminate();app.launch();app.buttons["notifications.settings"].tap()
        XCTAssertEqual(app.textFields["notifications.time"].value as? String,"21:17")
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@","1"),object:app.switches["notifications.evening"])],timeout:5),.completed)
    }

    @MainActor
    func testLaunchAndRelaunchShowsAppIdentity() {
        let app = XCUIApplication()
        app.launchEnvironment["KST_UI_TEST_STORAGE_ID"] = UUID().uuidString
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCTAssertTrue(app.staticTexts["app.title"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["app.title"].label, "Korean Signs Travel")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCTAssertTrue(app.staticTexts["app.title"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testHomeNavigatesToEachEmptyFeatureShell() {
        let app = XCUIApplication()
        app.launchEnvironment["KST_UI_TEST_STORAGE_ID"] = UUID().uuidString
        app.launch()

        XCTAssertTrue(app.navigationBars["Home"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts.matching(identifier: "screen.home").count, 0)

        let destinations: [(String, String, String, String)] = [
            ("tab.learn", "Learn", "screen.learn", "empty.learn"),
            ("tab.quiz", "Quiz", "screen.quiz", "empty.quiz"),
            ("tab.trip", "Trip", "screen.trip", "empty.trip"),
            ("tab.diary", "Diary", "screen.diary", "empty.diary"),
            ("tab.book", "Book", "screen.book", "empty.book")
        ]

        for (button, title, removedBodyTitle, emptyState) in destinations {
            XCTAssertTrue(app.buttons[button].waitForExistence(timeout: 3))
            app.buttons[button].tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 3))
            XCTAssertEqual(app.staticTexts.matching(identifier: removedBodyTitle).count, 0)
            XCTAssertTrue(app.staticTexts[emptyState].exists)
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.navigationBars["Home"].waitForExistence(timeout: 3))
        }
    }
}
