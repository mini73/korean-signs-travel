import Foundation
import Testing
@testable import TravelCore

@Test func quizScopeNeverAddsUnstudiedDistractors() throws {
    let m = sampleManifest()
    let candidates = try QuizCandidates(manifest: m, locale: "en", assets: ["photos/test.bin": String(repeating: "a", count: 64)], studiedIDs: [], learnedOnly: true, allowTestFixtures: true)
    #expect(candidates.signs.isEmpty)
    #expect(candidates.questions.isEmpty)
}

@Test func quizScopesFilterBothAnswersAndPhotosWithoutLearningWrites() throws {
    var m = sampleManifest()
    var second = m.signs[0]; second.id = "second"; m.signs.append(second)
    m.questions = m.signs.map { sign in
        .init(id: "q-" + sign.id, signID: sign.id, sourceVersion: 1, reviewed: true,
              translations: [.init(locale: "en", sourceVersion: 1, reviewed: true, prompt: "Which?", hint: "Context", explanation: "Meaning",
                  choices: [.init(id: "test-sign", text: "One", correct: sign.id == "test-sign"), .init(id: "second", text: "Two", correct: sign.id == "second")])])
    }
    let assets = ["photos/test.bin": String(repeating: "a", count: 64)]
    let studied = try QuizCandidates(manifest: m, locale: "en", assets: assets, studiedIDs: ["second"], learnedOnly: true, allowTestFixtures: true)
    #expect(studied.signs.map(\.id) == ["second"])
    #expect(studied.questions.map(\.signID) == ["second"])
    let all = try QuizCandidates(manifest: m, locale: "en", assets: assets, studiedIDs: [], learnedOnly: false, allowTestFixtures: true)
    #expect(all.signs.count == 2 && all.questions.count == 2)
    #expect(try QuizCandidates(manifest: m, locale: "ja", assets: assets, studiedIDs: [], learnedOnly: false, allowTestFixtures: true).questions.isEmpty)
}

@Test func quizIdentitySurvivesRenamingAndNeverDowngradesFourChoices() throws {
    var m = sampleManifest()
    let first = m.signs[0]
    m.signs = (0..<4).map { n in var sign = first; sign.id = "s\(n)"; sign.korean = "Same display name"; return sign }
    m.questions = [.init(id: "q", signID: "s0", sourceVersion: 1, reviewed: true,
        translations: [.init(locale: "en", sourceVersion: 1, reviewed: true, prompt: "Changed translation", hint: "H", explanation: "E",
            choices: (0..<4).map { .init(id: "s\($0)", text: "Renamed choice \($0)", correct: $0 == 0) })])]
    let assets = ["photos/test.bin": String(repeating: "a", count: 64)]
    var random = QuizTestRandom()
    let limited = try QuizCandidates(manifest: m, locale: "en", assets: assets, studiedIDs: ["s0","s1","s2"], learnedOnly: true, allowTestFixtures: true)
    #expect(throws: QuizError.insufficientPhotos) { try limited.start(locale: "en", choiceCount: 4, id: UUID(), random: &random) }
    let full = try QuizCandidates(manifest: m, locale: "en", assets: assets, studiedIDs: ["s0","s1","s2","s3"], learnedOnly: true, allowTestFixtures: true)
    let run = try full.start(locale: "en", choiceCount: 4, id: UUID(), random: &random)
    #expect(run.current.answer == "s0")
    #expect(Set(run.current.options) == Set(["s0","s1","s2","s3"]))
    #expect(run.items.count == 1) // Other learned signs have photos but no questions.
    m.questions = []
    let noQuestions = try QuizCandidates(manifest: m, locale: "en", assets: assets, studiedIDs: ["s0","s1","s2","s3"], learnedOnly: true, allowTestFixtures: true)
    #expect(throws: QuizError.noQuestions) { try noQuestions.start(locale: "en", choiceCount: 4, id: UUID(), random: &random) }
}
