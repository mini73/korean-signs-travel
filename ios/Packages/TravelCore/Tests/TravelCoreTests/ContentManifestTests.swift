import Foundation
import Testing
@testable import TravelCore

func sampleManifest() -> ContentManifest {
    ContentManifest(schemaVersion: 1, id: "synthetic-test", version: 1, testOnly: true,
        kinds: [.init(id: "test-kind", reviewed: true)], signs: [
            .init(id: "test-sign", kindID: "test-kind", sourceVersion: 1, korean: "시험",
                  reviewed: true, rightsReference: "TEST ONLY", reviewReference: "synthetic-review",
                  photo: .init(path: "photos/test.bin", sha256: String(repeating: "a", count: 64),
                               focus: .init(x: 0.1, y: 0.2, width: 0.4, height: 0.5)),
                  translations: [.init(locale: "en", sourceVersion: 1, reviewed: true,
                                       meaning: "Test", context: "Synthetic input")])])
}

@Test func syntheticPackCannotEnterProduction() throws {
    #expect(throws: ContentError.testOnly) { try sampleManifest().eligibleSigns(locale: "en", assets: ["photos/test.bin": String(repeating: "a", count: 64)]) }
}

@Test func reviewedFixtureIsEligibleOnlyInExplicitTestMode() throws {
    let m = sampleManifest()
    #expect(try m.eligibleSigns(locale: "en", assets: ["photos/test.bin": String(repeating: "a", count: 64)], allowTestFixtures: true).map(\.id) == ["test-sign"])
}

@Test func missingAndStaleTranslationsNeverFallBackToEnglish() throws {
    var m = sampleManifest()
    let assets = ["photos/test.bin": String(repeating: "a", count: 64)]
    #expect(try m.eligibleSigns(locale: "ja", assets: assets, allowTestFixtures: true).isEmpty)
    m.signs[0].translations[0].sourceVersion = 0
    #expect(try m.eligibleSigns(locale: "en", assets: assets, allowTestFixtures: true).isEmpty)
}

@Test func reviewRightsFocusAndAssetsGateEligibility() throws {
    let good = sampleManifest()
    let assets = ["photos/test.bin": String(repeating: "a", count: 64)]
    for variant in 0..<7 {
        var m = good
        switch variant {
        case 0: m.signs[0].reviewed = false
        case 1: m.signs[0].rightsReference = ""
        case 2: m.signs[0].reviewReference = ""
        case 3: m.signs[0].photo.focus.width = 2
        case 4: m.signs[0].translations[0].reviewed = false
        case 5: m.kinds[0].reviewed = false
        default: m.signs[0].translations[0].meaning = " "
        }
        #expect(try m.eligibleSigns(locale: "en", assets: assets, allowTestFixtures: true).isEmpty)
    }
    #expect(try good.eligibleSigns(locale: "en", assets: [:], allowTestFixtures: true).isEmpty)
    #expect(try good.eligibleSigns(locale: "en", assets: ["photos/test.bin": "wrong"], allowTestFixtures: true).isEmpty)
}

@Test func structuralCorruptionIsRejected() throws {
    for variant in 0..<4 {
        var m = sampleManifest()
        switch variant {
        case 0: m.signs.append(m.signs[0])
        case 1: m.schemaVersion = 9
        case 2: m.signs[0].kindID = "missing"
        default: m.signs[0].photo.path = "../private.jpg"
        }
        #expect(throws: ContentError.self) { try m.eligibleSigns(locale: "en", assets: [:], allowTestFixtures: true) }
    }
}

@Test func fourLocalesAreTargetsNotAutomaticallyAvailable() {
    #expect(ContentLocale.targets == ["en", "ja", "zh-Hans", "zh-Hant"])
    #expect(!ContentLocale.targets.contains("ko"))
    #expect(ContentLocale.candidates.count == 8)
}

@Test func quizRequiresReviewedCurrentUniqueAnswerAndAllTexts() throws {
    var m = sampleManifest()
    m.questions = [.init(id: "test-q", signID: "test-sign", sourceVersion: 1, reviewed: true,
        translations: [.init(locale: "en", sourceVersion: 1, reviewed: true, prompt: "Test?", hint: "Hint", explanation: "Explanation",
            choices: [.init(id: "a", text: "A", correct: true), .init(id: "b", text: "B", correct: false)])])]
    let assets = ["photos/test.bin": String(repeating: "a", count: 64)]
    #expect(try m.eligibleQuestions(locale: "en", assets: assets, allowTestFixtures: true).count == 1)
    let original = m
    for variant in 0..<5 {
        m = original
        switch variant {
        case 0: m.questions[0].translations[0].choices[1].correct = true
        case 1: m.questions[0].translations[0].hint = ""
        case 2: m.questions[0].translations[0].sourceVersion = 0
        case 3: m.questions[0].reviewed = false
        default: m.questions[0].translations[0].choices[1].text = "A"
        }
        #expect(try m.eligibleQuestions(locale: "en", assets: assets, allowTestFixtures: true).isEmpty)
    }
}
