import Testing
@testable import TravelCore

@Test func learningSessionUsesOnlyEligibleReviewedCards() throws {
    let manifest = sampleManifest()
    let assets = ["photos/test.bin": String(repeating: "a", count: 64)]

    let start = try LearningSessionBuilder(manifest: manifest, locale: "en", assets: assets, allowTestFixtures: true).start()

    #expect(start == .ready([LearningCard(
        signID: "test-sign",
        korean: "시험",
        meaning: "Test",
        context: "Synthetic input",
        photoPath: "photos/test.bin",
        focus: .init(x: 0.1, y: 0.2, width: 0.4, height: 0.5)
    )]))
}

@Test func learningSessionReportsUnavailableForEmptyOrMissingAssets() throws {
    let empty = ContentManifest(schemaVersion: 1, id: "empty", version: 1, testOnly: false, kinds: [], signs: [])
    #expect(try LearningSessionBuilder(manifest: empty, locale: "en", assets: [:]).start() == .unavailable)

    let manifest = sampleManifest()
    #expect(try LearningSessionBuilder(manifest: manifest, locale: "en", assets: [:], allowTestFixtures: true).start() == .unavailable)
}

@Test func learningSessionDoesNotSubstituteAnotherLocale() throws {
    let manifest = sampleManifest()
    let assets = ["photos/test.bin": String(repeating: "a", count: 64)]

    #expect(try LearningSessionBuilder(manifest: manifest, locale: "ja", assets: assets, allowTestFixtures: true).start() == .unavailable)
}
