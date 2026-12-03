import Foundation

public struct QuizCandidates: Sendable {
    let locale: String
    public let scopeSignCount: Int
    public let signs: [ContentManifest.Sign]
    public let questions: [ContentManifest.Question]
    public init(manifest: ContentManifest, locale: String, assets: [String: String], studiedIDs: [String], learnedOnly: Bool, allowTestFixtures: Bool = false) throws {
        self.locale = locale
        let studied = Set(studiedIDs)
        scopeSignCount = manifest.signs.filter { !learnedOnly || studied.contains($0.id) }.count
        signs = try manifest.eligibleSigns(locale: locale, assets: assets, allowTestFixtures: allowTestFixtures)
            .filter { !learnedOnly || studied.contains($0.id) }
        let ids = Set(signs.map(\.id))
        questions = try manifest.eligibleQuestions(locale: locale, assets: assets, allowTestFixtures: allowTestFixtures)
            .filter { ids.contains($0.signID) }
    }
}
