import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

private enum DiaryFailure:Error {case injected}
@Test func diaryFailureRetryReopenPreservesOtherScopesAndSingleRecord() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let id=UUID(),otherID=UUID(),operation=UUID()
    let seed=try CoreDataSnapshotStore(url:url)
    let other=try await QuizRepository(storage:seed).commit(id:otherID,expectedRevision:0,operationID:UUID(),checkpoint:QuizCheckpoint(completedResults:Data("[]".utf8)))
    try await seed.close()
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-03"),makeDayID:{UUID()})
    let book=try DiaryBook(records:[DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:"Keep")])
    let broken=try CoreDataSnapshotStore(url:url,beforeSave:{throw DiaryFailure.injected})
    let repo=DiaryRepository(storage:broken,id:id)
    await #expect(throws:DiaryFailure.self) {try await repo.commit(book,revision:0,operationID:operation)}
    #expect(try await repo.load() == nil)
    #expect(try await QuizRepository(storage:broken).load(id:otherID) == other)
    try await broken.close()
    let live=try CoreDataSnapshotStore(url:url)
    let retry=DiaryRepository(storage:live,id:id)
    let saved=try await retry.commit(book,revision:0,operationID:operation)
    #expect(try await retry.commit(book,revision:0,operationID:operation) == saved)
    await #expect(throws:StorageError.revisionConflict) {try await retry.commit(book,revision:0,operationID:UUID())}
    try await live.close()
    let reopened=try CoreDataSnapshotStore(url:url)
    #expect(try await DiaryRepository(storage:reopened,id:id).load()?.checkpoint == book)
    #expect(try await QuizRepository(storage:reopened).load(id:otherID) == other)
    try await reopened.close()
}

@Test func diaryDraftAndSavedRecordRemainDistinctAcrossReopen() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let storage=try CoreDataSnapshotStore(url:url),id=UUID()
    let repo=DiaryRepository(storage:storage,id:id)
    let engine=DiaryEngine(store:repo,makeID:{UUID()})
    try await engine.restore()
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-03"),makeDayID:{UUID()})
    var editor=try await engine.open(trip:trip,date:trip.startDate)
    editor.record=try editor.record.editing(text:"Unfinished",photos:[])
    _ = try await engine.checkpoint(editor)
    #expect(try await repo.load()?.checkpoint.records.isEmpty == true)
    let second=DiaryEngine(store:repo,makeID:{UUID()});try await second.restore()
    let restored=try await second.open(trip:trip,date:trip.startDate)
    #expect(restored.record.text == "Unfinished" && restored.id == editor.id)
    let saved=try await second.save(restored)
    #expect(saved.record.id == editor.record.id)
    #expect(try await repo.load()?.checkpoint.records == [saved.record])
    let edited=try await second.open(trip:trip,date:trip.startDate)
    #expect(edited.record.id == saved.record.id && edited.id != saved.id)
    #expect(edited.record.text == "Unfinished")
    try await storage.close()
}

@Test func diaryDraftCannotBeRetargetedByReplacingItsRecord() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let storage=try CoreDataSnapshotStore(url:url),engine=DiaryEngine(store:DiaryRepository(storage:storage,id:UUID()),makeID:{UUID()})
    try await engine.restore()
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-04"),makeDayID:{UUID()})
    var editor=try await engine.checkpoint(engine.open(trip:trip,date:trip.startDate))
    editor.record=try DiaryRecord(id:editor.record.id,trip:trip,date:trip.endDate,text:"Wrong day")
    await #expect(throws:StorageError.staleDraftOperation) {try await engine.checkpoint(editor)}
    try await storage.close()
}

@Test func diaryPhotoCompletionKeepsOriginalTargetAndRejectsLateDuplicate() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let storage=try CoreDataSnapshotStore(url:url),engine=DiaryEngine(store:DiaryRepository(storage:storage,id:UUID()),makeID:{UUID()})
    try await engine.restore()
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-04"),makeDayID:{UUID()})
    let original=try await engine.open(trip:trip,date:trip.startDate)
    let waiting=try await engine.beginPhoto(original,token:UUID())
    await #expect(throws:StorageError.invalidRequest) {try await engine.save(waiting)}
    let other=try await engine.checkpoint(engine.open(trip:trip,date:trip.endDate))
    let media=try LocalMediaFiles(root:url.deletingLastPathComponent())
    let source=url.deletingLastPathComponent().appendingPathComponent("photo-fixture")
    try Data([1,2,3,4]).write(to:source)
    let request=MediaPreparationRequest(tripID:trip.id,draftID:waiting.id,revision:waiting.revision,token:try #require(waiting.pendingMedia?.token),mediaType:"image/png")
    let prepared=try await media.prepare(source:source,request:request)
    let complete=try await engine.finishPhoto(waiting,prepared:prepared)
    #expect(complete.record.date == trip.startDate && complete.record.photos == [prepared.reference])
    await #expect(throws:(any Error).self) {try await engine.finishPhoto(waiting,prepared:prepared)}
    #expect(try await engine.open(trip:trip,date:trip.endDate).record.photos == other.record.photos)
    let saved=try await engine.save(complete)
    #expect(saved.record.text.isEmpty && saved.record.hasContent)
    #expect(try await media.read(prepared.reference) == Data([1,2,3,4]))
    try await storage.close()
}

@Test func failedDiarySaveDoesNotMarkDraftSavedAndRestartCanRecoverIt() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let id=UUID(),trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-03"),makeDayID:{UUID()})
    let first=try CoreDataSnapshotStore(url:url),engine=DiaryEngine(store:DiaryRepository(storage:first,id:id),makeID:{UUID()})
    try await engine.restore();var editor=try await engine.open(trip:trip,date:trip.startDate)
    editor.record=try editor.record.editing(text:"Recover draft",photos:[])
    _ = try await engine.checkpoint(editor);try await first.close()
    let broken=try CoreDataSnapshotStore(url:url,beforeSave:{throw DiaryFailure.injected})
    let failing=DiaryEngine(store:DiaryRepository(storage:broken,id:id),makeID:{UUID()})
    try await failing.restore();let recovered=try await failing.open(trip:trip,date:trip.startDate)
    await #expect(throws:DiaryFailure.self) {try await failing.save(recovered)}
    #expect(try await DiaryRepository(storage:broken,id:id).load()?.checkpoint.records.isEmpty == true)
    try await broken.close()
    let live=try CoreDataSnapshotStore(url:url),retry=DiaryEngine(store:DiaryRepository(storage:live,id:id),makeID:{UUID()})
    try await retry.restore();let draft=try await retry.open(trip:trip,date:trip.startDate)
    #expect(!draft.saved && draft.record.text == "Recover draft" && draft.record.id == editor.record.id)
    _ = try await retry.save(draft)
    #expect(try await DiaryRepository(storage:live,id:id).load()?.checkpoint.records.count == 1)
    try await live.close()
}
