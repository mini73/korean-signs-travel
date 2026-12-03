import XCTest
import UIKit
import CryptoKit
import ImageIO
import UniformTypeIdentifiers

final class ContentQualityTests: XCTestCase {
    @MainActor
    func testMainAppBundledCandidatesWorkOfflineWithoutExternalFixture() throws {
        let app=XCUIApplication()
        app.launchEnvironment["KST_UI_TEST_STORAGE_ID"]=UUID().uuidString
        app.launchEnvironment["KST_UI_TEST_BUNDLED_CONTENT"]="1"
        app.launchEnvironment["KST_UI_TEST_OFFLINE"]="1"
        app.launch()
        XCTAssertTrue(app.staticTexts["content.candidatePreview"].waitForExistence(timeout:8))
        app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout:8))
        app.buttons["learning.start"].tap()
        XCTAssertTrue(app.staticTexts["learning.korean"].waitForExistence(timeout:5))
        let first=app.staticTexts["learning.korean"].label
        XCTAssertFalse(first.isEmpty)
        app.buttons["learning.zoom"].tap()
        XCTAssertTrue(app.buttons["content.photoCredits"].waitForExistence(timeout:5))
        app.buttons["content.photoCredits"].tap()
        XCTAssertTrue(app.staticTexts["myself (User:Piotrus)"].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["CC BY-SA 3.0"].isHittable)
        let creditsShot=XCTAttachment(screenshot:app.screenshot());creditsShot.name="Offline photo credits";creditsShot.lifetime = .keepAlways;add(creditsShot)
        app.buttons["content.photoCredits.close"].tap();app.buttons["learning.zoom.close"].tap()
        XCTAssertEqual(app.staticTexts["learning.korean"].label,first)
        app.otherElements["learning.card"].tap()
        app.buttons["learning.rate.know"].tap()
        app.buttons["learning.undo"].tap()
        XCTAssertEqual(app.staticTexts["learning.korean"].label,first)
        app.buttons["learning.leave"].tap();app.terminate();app.launch()
        app.buttons["tab.learn"].tap()
        XCTAssertEqual(app.staticTexts["learning.korean"].label,first)
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Main app bundled candidates offline";shot.lifetime = .keepAlways;add(shot)
        let rating = app.buttons["learning.rate.know"]
        for _ in 0..<5 {
            if rating.isHittable && rating.frame.maxY < app.frame.maxY - 65 { break }
            app.swipeUp()
        }
        XCTAssertLessThan(rating.frame.maxY, app.frame.maxY - 65)
        rating.tap()
        XCTAssertTrue(app.staticTexts["learning.korean"].waitForExistence(timeout: 5))
        let credit = app.staticTexts["learning.audioCredit"]
        for _ in 0..<5 {
            if credit.isHittable && credit.frame.maxY < app.frame.maxY - 65 { break }
            app.swipeUp()
        }
        XCTAssertTrue(credit.isHittable)
        XCTAssertLessThan(credit.frame.maxY, app.frame.maxY - 65)
        XCTAssertLessThan(app.buttons["learning.undo"].frame.height, 70)
        let replay = app.buttons["learning.pronunciation"]
        for _ in 0..<5 { if replay.isHittable { break }; app.swipeDown() }
        XCTAssertTrue(replay.isHittable)
        XCTAssertTrue(app.otherElements["learning.card"].buttons["learning.pronunciation"].exists)
        let controls = XCTAttachment(screenshot: app.screenshot()); controls.name = "Final candidate audio credit and Undo"; controls.lifetime = .keepAlways; add(controls)
    }

    @MainActor
    func testPhonePortraitLearnLayoutAndCancelledSwipe() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["KST_UI_TEST_STORAGE_ID"] = UUID().uuidString
        app.launchEnvironment["KST_UI_TEST_BUNDLED_CONTENT"] = "1"
        app.launchEnvironment["KST_UI_TEST_OFFLINE"] = "1"
        app.launchEnvironment["KST_UI_TEST_AUDIO_EVENTS"] = "1"
        app.launch()
        app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout: 8))
        XCTAssertLessThan(app.buttons["learning.start"].frame.maxY, app.buttons["tab.learn"].frame.minY)
        app.buttons["learning.start"].tap()
        let card = app.otherElements["learning.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.buttons["learning.pronunciation"].waitForExistence(timeout: 3), "Replay belongs inside the learning card")
        let replay = card.buttons["learning.pronunciation"]
        let auto = NSPredicate(format: "value CONTAINS %@", "|automatic:1|replay:0|active:true")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: auto, object: replay)], timeout: 5), .completed)
        replay.tap()
        XCTAssertTrue((replay.value as? String)?.contains("|automatic:1|replay:1|") == true)
        XCTAssertFalse(app.staticTexts["learning.meaning"].exists, "Replay must not reveal the meaning")
        card.tap()
        XCTAssertTrue(app.staticTexts["learning.meaning"].waitForExistence(timeout: 5))
        XCTAssertTrue((replay.value as? String)?.contains("|automatic:1|replay:1|") == true, "Reveal must not replay audio")
        let korean = app.staticTexts["learning.korean"].label
        let before = card.frame
        let begin = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        begin.press(forDuration: 0.1, thenDragTo: begin.withOffset(CGVector(dx: 45, dy: 0)))
        XCTAssertEqual(app.staticTexts["learning.korean"].label, korean)
        XCTAssertEqual(card.frame.minX, before.minX, accuracy: 2)
        XCTAssertEqual(app.staticTexts["learning.tally.know"].label, "0")
        XCTAssertEqual(app.staticTexts["learning.tally.again"].label, "0")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Phone portrait revealed and cancelled swipe"; shot.lifetime = .keepAlways; add(shot)
        print("PHONE_PORTRAIT_BOUNDS \(app.frame)")
        let rating = app.buttons["learning.rate.know"]
        // A short first card should expose both primary evaluations above the navigation.
        XCTAssertLessThanOrEqual(rating.frame.maxY, app.buttons["tab.learn"].frame.minY)
        XCTAssertTrue(rating.isHittable)
        XCTAssertTrue((replay.value as? String)?.contains("|automatic:1|replay:1|") == true, "Cancelled drag must not replay audio")
        rating.tap()
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: auto, object: app.buttons["learning.pronunciation"])], timeout: 5), .completed)
        let undo = app.buttons["learning.undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        for _ in 0..<6 {
            if undo.isHittable && undo.frame.maxY < app.buttons["tab.learn"].frame.minY { break }
            app.swipeUp()
        }
        XCTAssertLessThan(undo.frame.maxY, app.buttons["tab.learn"].frame.minY)
        undo.tap()
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: auto, object: app.buttons["learning.pronunciation"])], timeout: 5), .completed)
        XCTAssertEqual(app.staticTexts["learning.korean"].label, korean)
        XCTAssertEqual(app.staticTexts["learning.tally.know"].label, "0")
        XCTAssertFalse(app.buttons["learning.trip"].exists)
        let footer = app.buttons["learning.addPlan"]
        for _ in 0..<6 { if footer.isHittable { break }; app.swipeDown() }
        for _ in 0..<6 {
            if footer.isHittable && footer.frame.maxY < app.buttons["tab.learn"].frame.minY { break }
            app.swipeUp()
        }
        XCTAssertTrue(footer.isHittable)
        XCTAssertLessThan(footer.frame.maxY, app.buttons["tab.learn"].frame.minY)
        let bottom = XCTAttachment(screenshot: app.screenshot())
        bottom.name = "Phone portrait last controls above navigation"; bottom.lifetime = .keepAlways; add(bottom)
    }

    @MainActor
    func testCardAudioStopsForSettingsAndResumesOnlyOnCardEntry() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["KST_UI_TEST_STORAGE_ID"] = UUID().uuidString
        app.launchEnvironment["KST_UI_TEST_BUNDLED_CONTENT"] = "1"
        app.launchEnvironment["KST_UI_TEST_OFFLINE"] = "1"
        app.launchEnvironment["KST_UI_TEST_AUDIO_EVENTS"] = "1"
        app.launch(); app.buttons["tab.learn"].tap(); app.buttons["learning.start"].tap()
        let audio = app.buttons["learning.pronunciation"]
        func expect(_ value: String) {
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", value), object: audio)], timeout: 5), .completed)
        }
        expect("|automatic:1|replay:0|active:true")
        app.buttons["learning.settings"].tap()
        XCTAssertTrue(app.buttons["learning.settings.close"].waitForExistence(timeout: 5))
        app.buttons["learning.settings.close"].tap()
        expect("|automatic:1|replay:0|active:false")
        audio.tap(); expect("|automatic:1|replay:1|active:true")
        XCTAssertFalse(app.staticTexts["learning.meaning"].exists)
        app.buttons["learning.leave"].tap(); app.buttons["tab.learn"].tap()
        expect("|automatic:1|replay:0|active:true")
        XCTAssertFalse(app.staticTexts["learning.meaning"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "Automatic audio on card re-entry"; shot.lifetime = .keepAlways; add(shot)
    }

    @MainActor
    func testGeneratedNayoonAllThirteenOfflineWithUndoAndResume() throws {
        continueAfterFailure = false
        // Expected content travels with the test runner; a physical iPhone cannot read Mac paths.
        let url=try XCTUnwrap(Bundle(for:Self.self).url(forResource:"candidate-manifest",withExtension:"json"))
        let manifest=try JSONSerialization.jsonObject(with:Data(contentsOf:url)) as! [String:Any]
        let signs=(manifest["signs"] as! [[String:Any]]).sorted{($0["id"] as! String)<($1["id"] as! String)}
        let app=XCUIApplication();app.launchEnvironment["KST_UI_TEST_STORAGE_ID"]=UUID().uuidString
        app.launchEnvironment["KST_UI_TEST_BUNDLED_CONTENT"]="1";app.launchEnvironment["KST_UI_TEST_OFFLINE"]="1"
        app.launch();XCTAssertTrue(app.staticTexts["content.candidatePreview"].waitForExistence(timeout:8))
        // Candidate status is retained inside Home, not a banner above every screen.
        XCTAssertGreaterThanOrEqual(app.staticTexts["content.candidatePreview"].frame.minY, app.navigationBars.firstMatch.frame.maxY)
        app.buttons["tab.learn"].tap()
        app.buttons["learning.start"].tap()
        func reach(_ element:XCUIElement) {
            for _ in 0..<5 {if element.isHittable && element.frame.maxY < app.frame.maxY-65 {return};app.swipeUp()}
        }
        for (i,sign) in signs.enumerated() {
            if i==10 {app.buttons["learning.result.done"].tap();app.buttons["learning.start"].tap()}
            let audio=app.buttons["learning.pronunciation"],id=sign["id"] as! String
            XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@",id),object:audio)],timeout:5),.completed)
            XCTAssertEqual(app.staticTexts["learning.korean"].label,sign["korean"] as? String)
            reach(audio);XCTAssertTrue(audio.isHittable);audio.tap()
            let error=XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == true"),object:app.staticTexts["learning.pronunciationFailed"]);error.isInverted=true
            XCTAssertEqual(XCTWaiter.wait(for:[error],timeout:0.4),.completed)
            let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Nayoon local playback \(id)";shot.lifetime = .keepAlways;add(shot)
            app.otherElements["learning.card"].tap();let rating=app.buttons["learning.rate.know"];reach(rating);rating.tap()
            if i==0 {
                let undo = app.buttons["learning.undo"]
                XCTAssertLessThan(undo.frame.height, 70, "Audio attribution must not squeeze Undo into multiple short lines")
                app.buttons["learning.undo"].tap()
                XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@",id),object:audio)],timeout:5),.completed)
                app.buttons["learning.leave"].tap();app.terminate();app.launch();app.buttons["tab.learn"].tap()
                XCTAssertTrue(audio.waitForExistence(timeout:5));XCTAssertEqual(audio.value as? String,id)
                reach(audio);audio.tap();XCTAssertFalse(app.staticTexts["learning.pronunciationFailed"].exists)
                reach(rating);rating.tap()
            }
        }
        XCTAssertTrue(app.buttons["learning.result.done"].waitForExistence(timeout:5))
    }

    @MainActor
    func testBundledNewCandidatesHaveMatchingFourLanguageMeanings() throws {
        // Expected content travels with the test runner; a physical iPhone cannot read Mac paths.
        let url=try XCTUnwrap(Bundle(for:Self.self).url(forResource:"candidate-manifest",withExtension:"json"))
        let manifest=try JSONSerialization.jsonObject(with:Data(contentsOf:url)) as! [String:Any]
        let signs=(manifest["signs"] as! [[String:Any]]).filter{($0["id"] as! String).hasPrefix("commons-")}.sorted{($0["id"] as! String)<($1["id"] as! String)}
        for locale in ["en","ja","zh-Hans","zh-Hant"] {
            let app=XCUIApplication();app.launchEnvironment["KST_UI_TEST_STORAGE_ID"]=UUID().uuidString
            app.launchEnvironment["KST_UI_TEST_BUNDLED_CONTENT"]="1";app.launchEnvironment["KST_UI_TEST_OFFLINE"]="1"
            app.launch();app.buttons["tab.learn"].tap()
            if locale != "en" {app.buttons["learning.settings"].tap();app.buttons["learning.language.\(locale)"].tap()}
            app.buttons["learning.start"].tap()
            for sign in signs {
                // Small screens need real scrolling; an offscreen XCTest tap is not a completed rating.
                for _ in 0..<3 where !app.staticTexts["learning.korean"].isHittable {
                    app.coordinate(withNormalizedOffset:CGVector(dx:0.92,dy:0.35)).press(forDuration:0.05,thenDragTo:app.coordinate(withNormalizedOffset:CGVector(dx:0.92,dy:0.8)))
                }
                XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@",sign["korean"] as! String),object:app.staticTexts["learning.korean"])],timeout:5),.completed)
                XCTAssertTrue(app.buttons["learning.pronunciation"].waitForExistence(timeout:5))
                XCTAssertEqual(app.buttons["learning.pronunciation"].value as? String,sign["id"] as? String)
                app.otherElements["learning.card"].tap()
                let meaning=(sign["translations"] as! [[String:Any]]).first{$0["locale"] as? String == locale}!["meaning"] as! String
                XCTAssertTrue(app.staticTexts[meaning].exists)
                let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Bundled \(sign["id"]!) \(locale)";shot.lifetime = .keepAlways;add(shot)
                let rating=app.buttons["learning.rate.know"]
                for _ in 0..<4 {
                    if rating.isHittable && rating.frame.maxY < app.frame.maxY-30 {break}
                    app.coordinate(withNormalizedOffset:CGVector(dx:0.92,dy:0.8)).press(forDuration:0.05,thenDragTo:app.coordinate(withNormalizedOffset:CGVector(dx:0.92,dy:0.35)))
                }
                XCTAssertTrue(rating.isHittable);XCTAssertLessThan(rating.frame.maxY,app.frame.maxY-30)
                let visible=XCTAttachment(screenshot:app.screenshot());visible.name="Visible rating \(sign["id"]!) \(locale)";visible.lifetime = .keepAlways;add(visible)
                rating.tap()
            }
            app.terminate()
        }
    }

    @MainActor
    func testCandidatePreviewFourLanguagesPersistsRatingsAndConnectsQuizByID() throws {
        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source=root.appendingPathComponent("content/candidates/legacy-nine")
        let raw=try Data(contentsOf:source.appendingPathComponent("manifest.json"))
        let manifest=try JSONSerialization.jsonObject(with:raw) as! [String:Any]
        let signs=manifest["signs"] as! [[String:Any]]
        for (locale,studyLabel,startLabel) in [("en","Studied signs","Start quiz"),("ja","学習した看板","クイズを始める"),("zh-Hans","学过的招牌","开始测验"),("zh-Hant","學過的招牌","開始測驗")] {
            let app=XCUIApplication();app.launchEnvironment["KST_UI_TEST_STORAGE_ID"]=UUID().uuidString
            app.launchEnvironment["KST_UI_TEST_CONTENT_PATH"]=source.path
            app.launchEnvironment["KST_UI_TEST_CANDIDATE_PREVIEW"]="1"
            app.launchEnvironment["KST_UI_TEST_OFFLINE"]="1"
            app.launch();XCTAssertTrue(app.staticTexts["content.candidatePreview"].waitForExistence(timeout:8))
            app.buttons["tab.learn"].tap()
            if locale != "en" {
                app.buttons["learning.settings"].tap();app.buttons["learning.language.\(locale)"].tap()
            }
            XCTAssertTrue(app.buttons["learning.start"].waitForExistence(timeout:5));app.buttons["learning.start"].tap()
            for i in 0..<4 {
                let text=signs[i]["korean"] as! String
                XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@",text),object:app.staticTexts["learning.korean"])],timeout:5),.completed)
                XCTAssertFalse(app.buttons["learning.pronunciation"].exists)
                app.otherElements["learning.card"].tap()
                let rows=signs[i]["translations"] as! [[String:Any]],meaning=rows.first{$0["locale"] as? String == locale}!["meaning"] as! String
                XCTAssertTrue(app.staticTexts[meaning].exists)
                app.buttons["learning.rate.know"].tap()
            }
            XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@",signs[4]["korean"] as! String),object:app.staticTexts["learning.korean"])],timeout:5),.completed)
            app.buttons["learning.leave"].tap();app.terminate();app.launch()
            app.buttons["tab.learn"].tap()
            XCTAssertEqual(app.staticTexts["learning.korean"].label,signs[4]["korean"] as! String)
            app.buttons["learning.leave"].tap()
            let notice=["en":"Development candidates — not reviewed","ja":"開発候補・内容は未確認","zh-Hans":"开发候选内容，尚未审核","zh-Hant":"開發候選內容，尚未審核"]
            XCTAssertEqual(app.staticTexts["content.candidatePreview"].label,notice[locale])
            app.buttons["tab.quiz"].tap();app.buttons["quiz.openSettings"].tap()
            XCTAssertTrue(app.buttons["quiz.start"].waitForExistence(timeout:5))
            app.segmentedControls.buttons[studyLabel].tap();app.segmentedControls.buttons["4"].tap();app.buttons["quiz.start"].tap()
            XCTAssertTrue(app.buttons["quiz.option.sign-01"].waitForExistence(timeout:8))
            for n in 1...4 {XCTAssertTrue(app.buttons[String(format:"quiz.option.sign-%02d",n)].exists)}
            XCTAssertFalse(app.buttons["quiz.option.sign-05"].exists)
            let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Candidate Quiz - \(locale)";shot.lifetime = .keepAlways;add(shot)
            app.terminate()
        }
        XCTAssertEqual(try Data(contentsOf:source.appendingPathComponent("manifest.json")),raw)
    }

    @MainActor
    func testCandidatePackMissingAudioAndReviewGate() throws {
        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let app=XCUIApplication();app.launchEnvironment["KST_UI_TEST_STORAGE_ID"]=UUID().uuidString
        app.launchEnvironment["KST_UI_TEST_CONTENT_PATH"]=root.appendingPathComponent("content/candidates/legacy-nine").path
        app.launch();app.buttons["tab.learn"].tap()
        XCTAssertTrue(app.staticTexts["empty.learn"].waitForExistence(timeout:8))
        XCTAssertTrue(app.staticTexts["learning.unavailableCount"].label.contains("9"))
        XCTAssertFalse(app.buttons["learning.pronunciation"].exists)
    }

    @MainActor
    func testLocalAudioBindingSurvivesUndoRelaunchAndContentRename() throws {
        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source=root.appendingPathComponent("content/candidates/legacy-nine")
        let fixture=FileManager.default.temporaryDirectory.appendingPathComponent("candidate-fixture-"+UUID().uuidString)
        try FileManager.default.copyItem(at:source,to:fixture)
        defer {try? FileManager.default.removeItem(at:fixture)}
        var m=try JSONSerialization.jsonObject(with:Data(contentsOf:fixture.appendingPathComponent("manifest.json"))) as! [String:Any]
        var kinds=m["kinds"] as! [[String:Any]];for i in kinds.indices {kinds[i]["reviewed"]=true};m["kinds"]=kinds
        // Silent PCM is solely a decoder/binding fixture, never pronunciation or formal content.
        var bytes=Data();func ascii(_ s:String){bytes.append(contentsOf:s.utf8)};func u16(_ x:UInt16){var x=x.littleEndian;withUnsafeBytes(of:&x){bytes.append(contentsOf:$0)}};func u32(_ x:UInt32){var x=x.littleEndian;withUnsafeBytes(of:&x){bytes.append(contentsOf:$0)}}
        ascii("RIFF");u32(88236);ascii("WAVEfmt ");u32(16);u16(1);u16(1);u32(44100);u32(88200);u16(2);u16(16);ascii("data");u32(88200);bytes.append(Data(count:88200))
        try bytes.write(to:fixture.appendingPathComponent("test-silence.wav"))
        var signs=m["signs"] as! [[String:Any]]
        for i in signs.indices {
            signs[i]["reviewed"]=true;signs[i]["reviewReference"]="AUTOMATION ONLY NOT HUMAN APPROVAL"
            var rows=signs[i]["translations"] as! [[String:Any]];for j in rows.indices {rows[j]["reviewed"]=true};signs[i]["translations"]=rows
            if i<2 {signs[i]["pronunciation"]=["path":"test-silence.wav","sha256":SHA256.hash(data:bytes).map{String(format:"%02x",$0)}.joined(),"sourceVersion":1,"text":signs[i]["korean"]!,"language":"kor","reviewed":true,"approved":true,"reviewReference":"SILENT DECODER FIXTURE"]}
        }
        m["signs"]=signs
        try JSONSerialization.data(withJSONObject:m).write(to:fixture.appendingPathComponent("manifest.json"))
        let app=XCUIApplication();app.launchEnvironment["KST_UI_TEST_STORAGE_ID"]=UUID().uuidString
        app.launchEnvironment["KST_UI_TEST_CONTENT_PATH"]=fixture.path
        app.launchEnvironment["KST_UI_TEST_OFFLINE"]="1"
        app.launch();app.buttons["tab.learn"].tap();app.buttons["learning.start"].tap()
        let audio=app.buttons["learning.pronunciation"]
        XCTAssertTrue(audio.waitForExistence(timeout:8));XCTAssertEqual(audio.value as? String,"sign-01")
        audio.tap();XCTAssertFalse(app.staticTexts["learning.pronunciationFailed"].exists)
        XCTAssertEqual(app.staticTexts["learning.korean"].label,"약국")
        func reach(_ button: XCUIElement) {
            for _ in 0..<8 {
                if button.isHittable && button.frame.maxY < app.buttons["tab.learn"].frame.minY { return }
                if button.frame.minY < app.navigationBars.firstMatch.frame.maxY { app.swipeDown() } else { app.swipeUp() }
            }
            XCTAssertTrue(button.isHittable)
            XCTAssertLessThan(button.frame.maxY, app.buttons["tab.learn"].frame.minY)
        }
        app.otherElements["learning.card"].tap()
        reach(app.buttons["learning.rate.know"]); app.buttons["learning.rate.know"].tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == 'sign-02'"),object:audio)],timeout:5),.completed)
        reach(app.buttons["learning.undo"]); app.buttons["learning.undo"].tap()
        XCTAssertEqual(XCTWaiter.wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == 'sign-01'"),object:audio)],timeout:5),.completed)
        XCTAssertEqual(app.staticTexts["learning.korean"].label,"약국");reach(audio);audio.tap()
        XCTAssertFalse(app.staticTexts["learning.pronunciationFailed"].exists)
        app.buttons["learning.leave"].tap();app.terminate()
        var rows=signs[0]["translations"] as! [[String:Any]];rows[0]["meaning"]="Updated display name";signs[0]["translations"]=rows;m["signs"]=signs;m["version"]=2
        try JSONSerialization.data(withJSONObject:m).write(to:fixture.appendingPathComponent("manifest.json"))
        app.launch();app.buttons["tab.learn"].tap()
        XCTAssertTrue(audio.waitForExistence(timeout:8));XCTAssertEqual(audio.value as? String,"sign-01")
        XCTAssertTrue(app.staticTexts["Updated display name"].exists);reach(audio);audio.tap()
        XCTAssertFalse(app.staticTexts["learning.pronunciationFailed"].exists)
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Candidate photo and local audio binding - not pronunciation review";shot.lifetime = .keepAlways;add(shot)
    }
}
