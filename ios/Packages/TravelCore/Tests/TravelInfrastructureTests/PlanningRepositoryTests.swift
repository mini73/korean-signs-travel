import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

@Test func planAndDraftCommitTogetherAndKeepOtherScopes() async throws {
    let url=try temporaryStoreURL(); defer { try? FileManager.default.removeItem(at:url.deletingLastPathComponent()) }
    let storage=try CoreDataSnapshotStore(url:url)
    let repo=PlanningRepository(storage:storage,id:UUID()), draftID=UUID(), op=UUID()
    let target=try DraftTarget(context:.tripPlan,tripID:nil,localDate:nil,sourceSignID:nil,targetID:nil)
    let draft=try DraftCheckpoint(target:target,payload:.plan(Data("{}".utf8)),attachments:[],pendingMedia:nil)
    let book=try PlanBook(plans:[],draftIDs:[draftID])
    let saved=try await repo.commit(book:book,revision:0,operationID:op,draft:PlanDraftWrite(id:draftID,revision:0,checkpoint:draft))
    #expect(saved.revision == 1)
    #expect(try await repo.load()?.checkpoint == book)
    #expect(try await DraftRepository(storage:storage).load(id:draftID)?.checkpoint == draft)
    #expect(try await repo.commit(book:book,revision:0,operationID:op,draft:PlanDraftWrite(id:draftID,revision:0,checkpoint:draft)) == saved)
    try await storage.close()
}

private enum PlanWriteFailure:Error {case injected}
@Test func atomicPlanDraftFailureLeavesBothRecordsAndUnrelatedDataUnchanged() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let id=UUID(),draftID=UUID(),userID=UUID(),operation=UUID()
    let seed=try CoreDataSnapshotStore(url:url)
    let unrelated=try await QuizRepository(storage:seed).commit(id:userID,expectedRevision:0,operationID:UUID(),checkpoint:QuizCheckpoint(completedResults:Data("[]".utf8)))
    try await seed.close()
    let failing=try CoreDataSnapshotStore(url:url,beforeSave:{throw PlanWriteFailure.injected})
    let repo=PlanningRepository(storage:failing,id:id)
    let target=try DraftTarget(context:.tripPlan,tripID:nil,localDate:nil,sourceSignID:nil,targetID:nil)
    let draft=try DraftCheckpoint(target:target,payload:.plan(Data("{}".utf8)),attachments:[],pendingMedia:nil)
    let book=try PlanBook(plans:[],draftIDs:[draftID]), write=PlanDraftWrite(id:draftID,revision:0,checkpoint:draft)
    await #expect(throws:PlanWriteFailure.self) {try await repo.commit(book:book,revision:0,operationID:operation,draft:write)}
    #expect(try await repo.load() == nil)
    #expect(try await repo.draft(id:draftID) == nil)
    #expect(try await QuizRepository(storage:failing).load(id:userID) == unrelated)
    try await failing.close()
    let live=try CoreDataSnapshotStore(url:url)
    let retry=PlanningRepository(storage:live,id:id)
    let saved=try await retry.commit(book:book,revision:0,operationID:operation,draft:write)
    #expect(try await retry.commit(book:book,revision:0,operationID:operation,draft:write) == saved)
    #expect(try await retry.draft(id:draftID)?.revision == 1)
    try await live.close()
}
