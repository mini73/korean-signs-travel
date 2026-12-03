import Foundation
import Testing
@testable import TravelCore

@Test func newCyclePreservesHistoryQuizScopeAndRoundTripsUndo() async throws {
    let store = TestLearningStore(), engine = try newLearningEngine(store: store)
    _ = try await engine.restore()
    var s = try await engine.start(eligibleIDs: ["a","b"], locale: "en")
    for _ in 0..<2 {
        s = try await engine.reveal(token: #require(s.token))
        s = try await engine.rate(.know, token: #require(s.token))
    }
    let old = s
    await store.setFailure(true)
    await #expect(throws: LearningTestFailure.self) { try await engine.startNewCycle(eligibleIDs: ["a","b"]) }
    #expect(await engine.snapshot() == old)
    await store.setFailure(false)
    s = try await engine.retry()
    #expect(s.document.events == old.document.events)
    #expect(s.document.cycleStartAfterSequence == 2)
    #expect(s.document.run == nil)
    let overview = s.document.reviewOverview(eligibleIDs: ["a","b"], now: try learningInstant())
    #expect(overview.new == 2)
    #expect(overview.due == 0)
    #expect(overview.nextReview == nil)
    let saved = try #require(await store.load(id: UUID()))
    #expect(saved.checkpoint.studiedSignIDs == ["a","b"])
    let reopened = try newLearningEngine(store: store)
    #expect(try await reopened.restore() == s)
    s = try await reopened.start(eligibleIDs: ["a","b"], locale: "en")
    #expect(s.document.run?.queue == ["a","b"])
    s = try await reopened.reveal(token: #require(s.token))
    let revealed = s
    s = try await reopened.rate(.again, token: #require(s.token))
    let third = try newLearningEngine(store: store)
    #expect(try await third.restore() == s)
    s = try await third.undo(eventID: #require(s.document.undo).eventID)
    #expect(s.document.run == revealed.document.run)
    #expect(s.document.events.count == 3)
    #expect(s.document.events.last?.cancelled == true)
}

@Test func cycleRejectsEmptyIncompleteAndActiveWithoutSaving() async throws {
    let store = TestLearningStore(), engine = try newLearningEngine(store: store)
    _ = try await engine.restore()
    await #expect(throws: LearningError.unavailable) { try await engine.startNewCycle(eligibleIDs: []) }
    await #expect(throws: LearningError.unavailable) { try await engine.startNewCycle(eligibleIDs: ["a"]) }
    let s = try await engine.start(eligibleIDs: ["a"], locale: "en")
    await #expect(throws: LearningError.unavailable) { try await engine.startNewCycle(eligibleIDs: ["a"]) }
    #expect(await engine.snapshot() == s)
}

@Test func cycleLostReplyAndFailedSaveRestartNeverDuplicateBoundary() async throws {
    for lostReply in [false, true] {
        let store = TestLearningStore(), engine = try newLearningEngine(store: store)
        _ = try await engine.restore()
        var s = try await engine.start(eligibleIDs: ["a"], locale: "en")
        s = try await engine.reveal(token: #require(s.token))
        s = try await engine.rate(.know, token: #require(s.token))
        let old = s
        if lostReply { await store.loseNextReply() } else { await store.setFailure(true) }
        await #expect(throws: LearningTestFailure.self) { try await engine.startNewCycle(eligibleIDs: ["a"]) }
        #expect(await engine.snapshot() == old)
        let restarted = try newLearningEngine(store: store)
        let disk = try await restarted.restore()
        #expect(disk.document.events == old.document.events)
        #expect(disk.document.cycleStartAfterSequence == (lostReply ? 1 : 0))
        await store.setFailure(false)
        let retried = try await engine.retry()
        #expect(retried.revision == old.revision + 1)
        #expect(retried.document.cycleStartAfterSequence == 1)
        #expect(retried.document.events == old.document.events)
        await #expect(throws: LearningError.notReady) { try await engine.retry() }
        await #expect(throws: LearningError.unavailable) { try await engine.startNewCycle(eligibleIDs: ["a"]) }
        #expect(await store.commits == 4)
        #expect(try await restarted.restore() == retried)
    }
}

@Test func nextRoundPreviewMatchesStartWithoutWritingOrChangingHistory() async throws {
    let store = TestLearningStore(), engine = try newLearningEngine(store: store)
    var s = try await engine.restore()
    let ids = ["b", "a", "c"]
    #expect(try s.document.nextBasicQueue(eligibleIDs: ids) == ["a", "b", "c"])
    #expect(await store.commits == 0)
    s = try await engine.start(eligibleIDs: ids, locale: "en")
    for rating: SelfRating in [.know, .again, .again] {
        s = try await engine.reveal(token: #require(s.token))
        s = try await engine.rate(rating, token: #require(s.token))
    }
    let saved = s, writes = await store.commits
    let candidates = ids + (0..<12).map { "new-\($0)" }
    let preview = try s.document.nextBasicQueue(eligibleIDs: candidates)
    #expect(preview.count == 10 && Array(preview.prefix(2)) == ["b", "c"])
    #expect(!preview.contains("a"))
    #expect(await store.commits == writes)
    #expect(await engine.snapshot() == saved)
    #expect(throws: StorageError.invalidRequest) { try s.document.nextBasicQueue(eligibleIDs: ["a", "a"]) }
    s = try await engine.start(eligibleIDs: candidates, locale: "en")
    #expect(s.document.run?.queue == preview)
    #expect(s.document.events == saved.document.events)
    var cancelled = saved.document
    cancelled.events[0].cancelled = true
    #expect(try cancelled.nextBasicQueue(eligibleIDs: ids) == ["b", "c", "a"])
    cancelled.cycleStartAfterSequence = cancelled.events.last!.sequence
    #expect(try cancelled.nextBasicQueue(eligibleIDs: ids) == ["a", "b", "c"])
}
