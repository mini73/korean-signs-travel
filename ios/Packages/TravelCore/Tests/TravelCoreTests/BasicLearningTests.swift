import Foundation
import Testing
@testable import TravelCore

@Test func basicRunRatesDistinctCardsAndPrioritizesAgainNextRun() async throws {
    let store = TestLearningStore(), engine = try newLearningEngine(store: store)
    _ = try await engine.restore()
    var state = try await engine.start(eligibleIDs: ["a","b","c","d"], locale: "en")
    for id in ["a","b","c","d"] {
        #expect(state.document.run?.currentID == id)
        state = try await engine.reveal(token: #require(state.token))
        state = try await engine.rate(id == "a" ? .again : .know, token: #require(state.token))
    }
    #expect(state.document.run?.currentID == nil)
    #expect(state.document.summary.evaluations == 4)
    let reopened = try newLearningEngine(store: store)
    #expect(try await reopened.restore() == state)
    let next = try await reopened.start(eligibleIDs: ["a","b","c","d","e"], locale: "en")
    #expect(next.document.run?.queue == ["a","e"])
}

@Test func basicPolicyUndoAndFailedSavePreserveVersionAndQueue() async throws {
    let store = TestLearningStore(), engine = try newLearningEngine(store: store)
    _ = try await engine.restore()
    var before = try await engine.start(eligibleIDs: ["a","b"], locale: "en")
    before = try await engine.reveal(token: #require(before.token))
    await store.setFailure(true)
    await #expect(throws: LearningTestFailure.self) { try await engine.rate(.again, token: #require(before.token)) }
    #expect(await engine.snapshot() == before)
    await store.setFailure(false)
    let saved = try await engine.retry()
    #expect(saved.document.run?.policyVersion == 2)
    let reopened = try newLearningEngine(store: store)
    #expect(try await reopened.restore() == saved)
    let undone = try await reopened.undo(eventID: #require(saved.document.undo).eventID)
    #expect(undone.document.run == before.document.run)
    #expect(undone.document.events.last?.cancelled == true)
}
