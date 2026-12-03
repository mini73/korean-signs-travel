import Foundation
import Testing
@testable import TravelCore

actor TestQuizStore: QuizResultStore {
    var value: VersionedCheckpoint<QuizCheckpoint>?
    var fail = false
    var receipts: [UUID: VersionedCheckpoint<QuizCheckpoint>] = [:]
    func setFailure(_ value: Bool) { fail = value }
    func load(id: UUID) async throws -> VersionedCheckpoint<QuizCheckpoint>? { value }
    func commit(id: UUID, expectedRevision: Int64, operationID: UUID, checkpoint: QuizCheckpoint) async throws -> VersionedCheckpoint<QuizCheckpoint> {
        if fail { throw StorageError.closed }
        if let old=receipts[operationID] { return old }
        guard expectedRevision == value?.revision ?? 0 else { throw StorageError.revisionConflict }
        let saved=VersionedCheckpoint(revision:expectedRevision+1,checkpoint:checkpoint)
        receipts[operationID]=saved; value=saved; return saved
    }
}
@Test func quizHistoryFailureRetryAndTwentyLimit() async throws {
    let store=TestQuizStore(), id=UUID()
    let history=QuizHistory(store:store,id:id)
    _ = try await history.restore()
    for i in 0..<21 {
        var run=try QuizRun(id:UUID(),locale:"en",items:[QuizItem(id:"q",prompt:"?",hint:"H",explanation:"E",answer:"a",options:["a","b"])],choiceCount:2)
        try run.pick("a",questionID:"q")
        if i == 20 {
            await store.setFailure(true)
            await #expect(throws: StorageError.closed) { try await history.save(run,at:Instant(Date(timeIntervalSince1970:100))) }
            #expect(await history.results.count == 20)
            await store.setFailure(false)
            _ = try await history.retry()
        } else { _ = try await history.save(run,at:Instant(Date(timeIntervalSince1970:100))) }
    }
    #expect(await history.results.count == 20)
    let reopened=QuizHistory(store:store,id:id)
    #expect(try await reopened.restore().count == 20)
}

@Test func malformedQuizCompletionCannotRestore() async throws {
    let store=TestQuizStore(), id=UUID()
    let data=Data("[{\"run\":{\"id\":\"00000000-0000-0000-0000-000000000001\",\"locale\":\"en\",\"items\":[],\"choiceCount\":2,\"index\":99,\"picks\":[],\"outcomes\":[]},\"at\":0}]".utf8)
    _ = try await store.commit(id:id,expectedRevision:0,operationID:UUID(),checkpoint:QuizCheckpoint(completedResults:data))
    let history=QuizHistory(store:store,id:id)
    await #expect(throws: (any Error).self) { try await history.restore() }
}
