import Foundation
import Testing
@testable import TravelCore

enum LearningTestFailure: Error { case write }
actor TestLearningStore: LearningStore {
    var value: VersionedCheckpoint<LearningCheckpoint>?
    var fail = false
    var receipts: [UUID: VersionedCheckpoint<LearningCheckpoint>] = [:]
    var commits = 0
    var loseReply = false
    func setFailure(_ value: Bool) { fail = value }
    func loseNextReply() { loseReply = true }
    func load(id: UUID) async throws -> VersionedCheckpoint<LearningCheckpoint>? { value }
    func commit(id: UUID, expectedRevision: Int64, operationID: UUID, checkpoint: LearningCheckpoint) async throws -> VersionedCheckpoint<LearningCheckpoint> {
        if fail { throw LearningTestFailure.write }
        if let prior = receipts[operationID] { return prior }
        guard expectedRevision == value?.revision ?? 0 else { throw StorageError.revisionConflict }
        let saved = VersionedCheckpoint(revision: expectedRevision + 1, checkpoint: checkpoint)
        value = saved; receipts[operationID] = saved; commits += 1
        if loseReply { loseReply = false; throw LearningTestFailure.write }
        return saved
    }
}

func newLearningEngine(store: TestLearningStore, now: Instant? = nil) throws -> LearningEngine {
    let fixed = try now ?? learningInstant()
    return LearningEngine(store: store, id: UUID(uuidString: "00000000-0000-0000-0000-000000000111")!, now: { fixed }, makeID: { UUID() })
}

@Test func lostSaveReplyRetriesWithoutDuplicateAndRestartReadsCommittedEvent() async throws {
    let store = TestLearningStore(), engine = try newLearningEngine(store: store)
    _ = try await engine.restore()
    let started = try await engine.start(eligibleIDs: ["a", "b"], locale: "en")
    let before = try await engine.reveal(token: #require(started.token))
    await store.loseNextReply()
    await #expect(throws: LearningTestFailure.self) { try await engine.rate(.know, token: #require(before.token)) }
    #expect(await engine.snapshot() == before)
    let recovered = try await engine.retry()
    #expect(recovered.document.events.count == 1)
    #expect(await store.commits == 3)
    let restarted = try newLearningEngine(store: store)
    #expect(try await restarted.restore() == recovered)
}

@Test func ratingWaitsForSuccessfulAtomicSaveAndRetryKeepsSameOperation() async throws {
    let store = TestLearningStore(), engine = try newLearningEngine(store: store)
    _ = try await engine.restore()
    _ = try await engine.start(eligibleIDs: ["a", "b"], locale: "en")
    let hidden = await engine.snapshot()
    await #expect(throws: LearningError.notReady) { try await engine.rate(.know, token: #require(hidden.token)) }
    let revealed = try await engine.reveal(token: #require(hidden.token))
    await store.setFailure(true)
    await #expect(throws: LearningTestFailure.self) { try await engine.rate(.know, token: #require(revealed.token)) }
    #expect(await engine.snapshot() == revealed)
    #expect(await engine.hasPendingSave)
    await store.setFailure(false)
    let rated = try await engine.retry()
    #expect(rated.document.run?.currentID == "b")
    #expect(rated.document.events.count == 1)
    #expect(rated.document.undo != nil)
    #expect(rated.document.progress["a"]?.streak == 1)
    #expect(await store.commits == 3)
    await #expect(throws: LearningError.notReady) { try await engine.retry() }
    await #expect(throws: LearningError.staleAction) { try await engine.rate(.know, token: #require(revealed.token)) }
}

@Test func concurrentRatingAndZoomCannotCreateExtraEvents() async throws {
    let store = TestLearningStore(), engine = try newLearningEngine(store: store)
    _ = try await engine.restore()
    let start = try await engine.start(eligibleIDs: ["a", "b"], locale: "en")
    let ready = try await engine.reveal(token: #require(start.token))
    let token = try #require(ready.token)
    await #expect(throws: LearningError.notReady) { try await engine.rate(.again, token: token, zoomed: true) }
    await withTaskGroup(of: Void.self) { group in
        for _ in 0..<8 { group.addTask { _ = try? await engine.rate(.know, token: token) } }
    }
    #expect(await engine.snapshot().document.events.count == 1)
}

@Test func backwardsClockKeepsExistingDueAndRecordsNewTimeWithIncreasingSequence() async throws {
    let store = TestLearningStore(), first = try newLearningEngine(store: store)
    _ = try await first.restore()
    let start = try await first.start(eligibleIDs: ["a", "b"], locale: "en")
    let ready = try await first.reveal(token: #require(start.token))
    let saved = try await first.rate(.know, token: #require(ready.token))
    let earlier = try learningInstant(1_699_000_000)
    let reopened = try newLearningEngine(store: store, now: earlier)
    _ = try await reopened.restore()
    let next = try await reopened.reveal(token: #require(saved.token))
    let result = try await reopened.rate(.again, token: #require(next.token))
    #expect(result.document.clockMovedBack)
    #expect(result.document.events.map(\.sequence) == [1, 2])
    #expect(result.document.events.last?.at == earlier)
    #expect(result.document.progress["a"] == saved.document.progress["a"])
    #expect(result.document.progress["b"]?.due == earlier)
}
