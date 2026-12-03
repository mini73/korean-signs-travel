import Foundation
import Testing
@testable import TravelCore

@Test func quizRunFreezesPermutationAndEnforcesAttempts() throws {
    let q = QuizItem(id: "q", prompt: "?", hint: "H", explanation: "E", answer: "a", options: ["b", "a", "c", "d"])
    var run = try QuizRun(id: UUID(), locale: "en", items: [q], choiceCount: 4)
    try run.pick("b", questionID: "q")
    #expect(run.currentResult == nil && run.showHint)
    #expect(throws: QuizError.self) { try run.pick("b", questionID: "q") }
    try run.pick("a", questionID: "q")
    #expect(run.currentResult == .hint)
    #expect(throws: QuizError.self) { try run.pick("c", questionID: "q") }
    #expect(run.items[0].options == ["b", "a", "c", "d"])
}

@Test func quizBuilderRejectsOutOfScopeAndFreezesSeededChoices() throws {
    var m = sampleManifest()
    m.signs = (0..<4).map { n in var s=m.signs[0]; s.id="s\(n)"; return s }
    m.questions = [.init(id: "q", signID: "s0", sourceVersion: 1, reviewed: true, translations: [.init(locale: "en", sourceVersion: 1, reviewed: true, prompt: "?", hint: "H", explanation: "E", choices: (0..<4).map { .init(id: "s\($0)", text: "Option \($0)", correct: $0 == 0) })])]
    let assets = ["photos/test.bin":String(repeating:"a",count:64)]
    let all = try QuizCandidates(manifest:m,locale:"en",assets:assets,studiedIDs:[],learnedOnly:false,allowTestFixtures:true)
    var rng = QuizTestRandom()
    let run = try all.start(locale:"en",choiceCount:4,id:UUID(),random:&rng)
    #expect(run.items.count == 1)
    #expect(try all.availableQuestionCount(choiceCount: 4) == run.items.count)
    #expect(Set(run.current.options) == Set(["s0","s1","s2","s3"]))
    let studied = try QuizCandidates(manifest:m,locale:"en",assets:assets,studiedIDs:["s0"],learnedOnly:true,allowTestFixtures:true)
    #expect(throws: QuizError.insufficientPhotos) { try studied.start(locale:"en",choiceCount:2,id:UUID(),random:&rng) }
}
struct QuizTestRandom: RandomNumberGenerator {
    var state: UInt64 = 42
    mutating func next() -> UInt64 { state = state &* 6364136223846793005 &+ 1; return state }
}

@Test func quizTwoAndFourChoicesNeverGrantExtraAttempts() throws {
    for count in [2,4] {
        let options=Array(["a","b","c","d"].prefix(count))
        for correctFirst in [false,true] {
            var run=try QuizRun(id:UUID(),locale:"en",items:[QuizItem(id:"q",prompt:"?",hint:"H",explanation:"E",answer:"a",options:options)],choiceCount:count)
            let original=run
            #expect(throws: QuizError.invalid) { try run.pick("a",questionID:"q",zoomed:true) }
            #expect(run == original)
            try run.pick(correctFirst ? "a" : "b",questionID:"q")
            if count == 4 && !correctFirst {
                #expect(run.showHint && !run.complete)
                try run.pick("c",questionID:"q")
            }
            #expect(run.currentResult == (correctFirst ? .first : .miss))
            #expect(throws: QuizError.invalid) { try run.pick("a",questionID:"q") }
            #expect(throws: QuizError.invalid) { try run.next() }
        }
    }
}

@Test func quizDistinguishesMissingPhotosFromEmptyScope() throws {
    let candidates=try QuizCandidates(manifest:sampleManifest(),locale:"en",assets:[:],studiedIDs:[],learnedOnly:false,allowTestFixtures:true)
    var rng=QuizTestRandom()
    #expect(throws: QuizError.insufficientPhotos) { try candidates.start(locale:"en",choiceCount:2,id:UUID(),random:&rng) }
}

@Test func quizFourConfigurationsCapAtFiveUniqueQuestions() throws {
    var m=sampleManifest()
    let first=m.signs[0]
    m.signs=(0..<6).map { n in var s=first; s.id="s\(n)"; return s }
    m.questions=(0..<7).map { n in .init(id:"q\(n)",signID:"s0",sourceVersion:1,reviewed:true,translations:[.init(locale:"en",sourceVersion:1,reviewed:true,prompt:"Q\(n)",hint:"H",explanation:"E",choices:(0..<6).map { .init(id:"s\($0)",text:"Choice \($0)",correct:$0 == 0) })]) }
    for learned in [true,false] {
        for count in [2,4] {
            let pool=try QuizCandidates(manifest:m,locale:"en",assets:["photos/test.bin":String(repeating:"a",count:64)],studiedIDs:["s0","s1","s2","s3"],learnedOnly:learned,allowTestFixtures:true)
            var rng=QuizTestRandom()
            let run=try pool.start(locale:"en",choiceCount:count,id:UUID(),random:&rng)
            #expect(run.items.count == 5 && Set(run.items.map(\.id)).count == 5)
            #expect(try pool.availableQuestionCount(choiceCount: count) == run.items.count)
            #expect(run.items.allSatisfy { $0.options.count == count })
            if learned { #expect(run.items.allSatisfy { Set($0.options).isSubset(of:Set(["s0","s1","s2","s3"])) }) }
        }
    }
}

@Test func quizCannotReuseCandidatesUnderDifferentLocale() throws {
    let candidates=try QuizCandidates(manifest:sampleManifest(),locale:"en",assets:[:],studiedIDs:[],learnedOnly:false,allowTestFixtures:true)
    var rng=QuizTestRandom()
    #expect(throws: QuizError.invalid) { try candidates.start(locale:"ja",choiceCount:2,id:UUID(),random:&rng) }
}

@Test func quizAvailabilityUsesSameShortageRulesWithoutCreatingRound() throws {
    let m = sampleManifest(), assets = ["photos/test.bin": String(repeating: "a", count: 64)]
    let empty = try QuizCandidates(manifest:m,locale:"en",assets:assets,studiedIDs:[],learnedOnly:true,allowTestFixtures:true)
    #expect(throws: QuizError.noSigns) { try empty.availableQuestionCount(choiceCount:2) }
    let missing = try QuizCandidates(manifest:m,locale:"en",assets:[:],studiedIDs:[],learnedOnly:false,allowTestFixtures:true)
    #expect(throws: QuizError.insufficientPhotos) { try missing.availableQuestionCount(choiceCount:4) }
    #expect(throws: QuizError.invalid) { try missing.availableQuestionCount(choiceCount:3) }
    var withoutQuestions = m
    var second = m.signs[0]; second.id = "second"
    withoutQuestions.signs.append(second); withoutQuestions.questions = []
    let noQuestions = try QuizCandidates(manifest:withoutQuestions,locale:"en",assets:assets,studiedIDs:[],learnedOnly:false,allowTestFixtures:true)
    #expect(throws: QuizError.noQuestions) { try noQuestions.availableQuestionCount(choiceCount:2) }
}
