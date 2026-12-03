import Foundation
import Testing
@testable import TravelCore

@Test func undoRestoresProgressDueQueueAndRevealedCardAfterRetry() async throws {
    let store = TestLearningStore(), engine = try newLearningEngine(store: store)
    _ = try await engine.restore()
    let start = try await engine.start(eligibleIDs: ["a", "b", "c", "d"], locale: "en")
    let before = try await engine.reveal(token: #require(start.token))
    let rated = try await engine.rate(.again, token: #require(before.token))
    let eventID = try #require(rated.document.undo?.eventID)
    await store.setFailure(true)
    await #expect(throws: LearningTestFailure.self) { try await engine.undo(eventID: eventID) }
    #expect(await engine.snapshot() == rated)
    await store.setFailure(false)
    let undone = try await engine.retry()
    #expect(undone.document.run == before.document.run)
    #expect(undone.document.progress == before.document.progress)
    #expect(undone.document.events.last?.cancelled == true)
    #expect(undone.document.undo == nil)
    #expect(try await store.load(id: UUID())?.checkpoint.studiedSignIDs == [])
    await #expect(throws: LearningError.staleAction) { try await engine.undo(eventID: eventID) }
}

@Test func nextRatingAndSessionCompletionExpireOldUndo() async throws {
    let store = TestLearningStore(), engine = try newLearningEngine(store: store)
    _ = try await engine.restore()
    var state = try await engine.start(eligibleIDs: ["a", "b", "c"], locale: "en")
    state = try await engine.reveal(token: #require(state.token))
    state = try await engine.rate(.know, token: #require(state.token))
    let old = try #require(state.document.undo?.eventID)
    state = try await engine.reveal(token: #require(state.token))
    state = try await engine.rate(.know, token: #require(state.token))
    await #expect(throws: LearningError.staleAction) { try await engine.undo(eventID: old) }
    let newest = try #require(state.document.undo?.eventID)
    state = try await engine.reveal(token: #require(state.token))
    state = try await engine.rate(.know, token: #require(state.token))
    #expect(state.document.undo == nil)
    await #expect(throws: LearningError.staleAction) { try await engine.undo(eventID: newest) }
}

@Test func explicitEndKeepsRatingsAndExpiresUndoOnlyAfterSave() async throws {
    let store = TestLearningStore(), engine = try newLearningEngine(store: store)
    _ = try await engine.restore()
    var state = try await engine.start(eligibleIDs: ["a", "b"], locale: "en")
    state = try await engine.reveal(token: #require(state.token))
    state = try await engine.rate(.again, token: #require(state.token))
    await store.setFailure(true)
    await #expect(throws: LearningTestFailure.self) { try await engine.endSession() }
    #expect(await engine.snapshot() == state)
    await store.setFailure(false)
    let ended = try await engine.retry()
    #expect(ended.document.run?.currentID == nil && ended.document.undo == nil)
    #expect(ended.document.events == state.document.events)
    #expect(ended.document.progress == state.document.progress)
    let next = try await engine.start(eligibleIDs: ["a", "b"], locale: "en")
    #expect(next.document.run?.queue == ["a", "b"])
}
