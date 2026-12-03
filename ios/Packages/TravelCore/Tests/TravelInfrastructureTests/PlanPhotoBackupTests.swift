import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

private actor PlanFailOnce:SnapshotStore {
    let base:any SnapshotStore
    var failed=false
    init(_ base:any SnapshotStore) {self.base=base}
    func read(_ key:SnapshotKey) async throws -> StoredSnapshot? {try await base.read(key)}
    func commit(operationID:UUID,changes:[SnapshotMutation]) async throws -> CommitReceipt {
        if !failed {failed=true;throw StorageError.closed}
        return try await base.commit(operationID:operationID,changes:changes)
    }
}
@Test func planPhotoFailureRetryTrashBackupAndPermanentDeletionPreserveRecords() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let app=root.appendingPathComponent("app"),owner=try LocalRestoreStore(root:app),client=await owner.client()
    let pid=UUID(uuidString:"00000000-0000-0000-0000-000000000004")!,did=UUID(uuidString:"00000000-0000-0000-0000-000000000005")!,tid=UUID(uuidString:"00000000-0000-0000-0000-000000000003")!
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-04"),makeDayID:{UUID()})
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:1,input:PlanInput(kindID:"cafe",date:trip.startDate,time:LocalTime("15:00"),storeName:"Cafe",address:"Address",activity:"Tea",memo:"Private"),trip:trip)
    let encoder=JSONEncoder()
    _ = try await client.commit(operationID:UUID(),changes:[SnapshotMutation(key:SnapshotKey(scope:.travel,id:tid),expectedRevision:0,payload:encoder.encode(TravelCheckpoint(graph:encoder.encode(TripCatalog().adding(trip)))))])
    let repo=PlanningRepository(storage:client,id:pid),diaries=DiaryRepository(storage:client,id:did)
    _ = try await repo.commit(book:PlanBook(plans:[plan]),revision:0,operationID:UUID(),draft:nil)
    let source=root.appendingPathComponent("original");try Data([1,2,3]).write(to:source)
    let diaryPhoto=try await client.prepare(source:source,request:MediaPreparationRequest(tripID:trip.id,draftID:UUID(),revision:1,token:UUID(),mediaType:"image/png"))
    let diary=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,plan:plan,text:"Keep text",photos:[diaryPhoto.reference])
    let day=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:"Keep day diary")
    _ = try await diaries.commit(DiaryBook(records:[day,diary]),revision:0,operationID:UUID())
    let fixture=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/legacy-learning-v1.json")
    let learningBytes=try Data(contentsOf:fixture)
    let learningKey=SnapshotKey(scope:.learning,id:UUID(uuidString:"00000000-0000-0000-0000-000000000001")!)
    _ = try await client.commit(operationID:UUID(),changes:[SnapshotMutation(key:learningKey,expectedRevision:0,payload:learningBytes)])
    _ = try await NotificationSettingsRepository(storage:client).commit(NotificationSettings(visitsEnabled:true),revision:0,operationID:UUID())
    let history=QuizHistory(store:QuizRepository(storage:client),id:UUID(uuidString:"00000000-0000-0000-0000-000000000002")!)
    _ = try await history.restore()
    var quiz=try QuizRun(id:UUID(),locale:"en",items:[QuizItem(id:"q",prompt:"?",hint:"H",explanation:"E",answer:"a",options:["a","c"])],choiceCount:2)
    try quiz.pick("a",questionID:"q")
    _ = try await history.save(quiz,at:Instant(Date(timeIntervalSince1970:1793650000)))
    let unrelated=try await client.captureForBackup().filter{$0.key.id != pid && $0.key.id != did}
    let exporter=LocalBackupPackages(root:root.appendingPathComponent("exports"))
    let legacy=try await exporter.prepare(source:client,media:client,contentReferences:[])
    let validator=LocalBackupValidator(root:root.appendingPathComponent("validation"))
    _ = try await validator.validate(legacy.directory)
    let service=VisitPlanDeletion(storage:client,planBookID:pid,diaryBookID:did)
    let first=try await client.preparePlanPhoto(source:source,request:MediaPreparationRequest(tripID:trip.id,draftID:plan.id,revision:1,token:UUID(),mediaType:"image/png"))
    try await service.apply(service.preparePhoto(first,planID:plan.id,operationID:UUID()))
    try await client.removeUnreferencedPlanPhotos()
    let second=try await client.preparePlanPhoto(source:source,request:MediaPreparationRequest(tripID:trip.id,draftID:plan.id,revision:2,token:UUID(),mediaType:"image/png"))
    let broken=VisitPlanDeletion(storage:PlanFailOnce(client),planBookID:pid,diaryBookID:did)
    let command=try await broken.preparePhoto(second,planID:plan.id,operationID:UUID())
    await #expect(throws:StorageError.closed) {try await broken.apply(command)}
    #expect(try await repo.load()?.checkpoint.representativePhotos[plan.id] == first.reference)
    #expect(try await client.read(first.reference) == Data([1,2,3]))
    try await broken.apply(command);try await broken.apply(command)
    try await client.removeUnreferencedPlanPhotos()
    #expect(try await repo.load()?.checkpoint.representativePhotos[plan.id] == second.reference)
    await #expect(throws:MediaError.missingPreparedFile) {try await client.read(first.reference)}
    // An uncommitted import is a cancelled/interrupted candidate, never a reason to remove the saved photo.
    let orphan=try await client.preparePlanPhoto(source:source,request:MediaPreparationRequest(tripID:trip.id,draftID:plan.id,revision:4,token:UUID(),mediaType:"image/png"))
    try await client.removeUnreferencedPlanPhotos()
    await #expect(throws:MediaError.missingPreparedFile) {try await client.read(orphan.reference)}
    #expect(try await client.read(second.reference) == Data([1,2,3]))
    try await service.apply(service.prepare(planID:plan.id,operationID:UUID(),kindLabel:"Cafe",locale:"en"))
    let before=try await client.captureForBackup()
    #expect(before.filter{$0.key.id != pid && $0.key.id != did}==unrelated)
    let package=try await exporter.prepare(source:client,media:client,contentReferences:[])
    #expect(package.manifest.media.sorted{$0.relativePath<$1.relativePath} == [second.reference,diaryPhoto.reference].sorted{$0.relativePath<$1.relativePath})
    let restored=try LocalRestoreStore(root:root.appendingPathComponent("restored"))
    let preview=try await restored.preview(package.directory)
    _ = try await restored.restore(preview,confirmed:true)
    let live=await restored.client()
    #expect(try await live.captureForBackup()==before)
    #expect(try await live.read(second.reference)==Data([1,2,3]))
    #expect(try await DiaryRepository(storage:live,id:did).load()?.checkpoint.records==[day,diary])
    let restoreService=VisitPlanDeletion(storage:live,planBookID:pid,diaryBookID:did)
    let removal=try await restoreService.preparePermanentDeletion(planID:plan.id,operationID:UUID())
    let failing=VisitPlanDeletion(storage:PlanFailOnce(live),planBookID:pid,diaryBookID:did)
    await #expect(throws:StorageError.closed) {try await failing.apply(removal)}
    #expect(try await PlanningRepository(storage:live,id:pid).load()?.checkpoint.trashedPlans == [plan])
    try await failing.apply(removal);try await failing.apply(removal)
    try await live.removeUnreferencedPlanPhotos();try await live.removeUnreferencedPlanPhotos()
    await #expect(throws:MediaError.missingPreparedFile) {try await live.read(second.reference)}
    #expect(try await live.read(diaryPhoto.reference)==Data([1,2,3]))
    #expect(try await DiaryRepository(storage:live,id:did).load()?.checkpoint.records==[day,diary])
    let after=try await live.captureForBackup()
    #expect(before.filter{$0.key.id != pid && $0.key.id != did}==after.filter{$0.key.id != pid && $0.key.id != did})
    let keptDiaries=try #require(await DiaryRepository(storage:live,id:did).load()).checkpoint
    let keptPlans=try #require(await PlanningRepository(storage:live,id:pid).load()).checkpoint
    let done=try trip.completing(at:Instant(Date(timeIntervalSince1970:1793650000)))
    let recap=try BookInput(trip:done,diaries:keptDiaries,plans:keptPlans)
    #expect(recap.entries.map(\.record)==[day,diary])
    #expect(recap.entries.last?.record.photos==[diaryPhoto.reference])
    #expect(recap.entries.last?.creationSequence==plan.sequence)
    let engine=PlanningEngine(store:PlanningRepository(storage:live,id:pid),makeID:{UUID()})
    try await engine.restore()
    let draft=try await engine.open(target:DraftTarget(context:.tripPlan,tripID:trip.id,localDate:trip.startDate,sourceSignID:nil,targetID:nil),kindID:"cafe")
    _ = try await engine.saveDraft(draft)
    let next=try await engine.savePlan(draftID:draft.id,trip:trip)
    #expect(next.sequence>plan.sequence)
    #expect(FileManager.default.fileExists(atPath:legacy.directory.path));#expect(FileManager.default.fileExists(atPath:package.directory.path))
    #expect(try Data(contentsOf:source)==Data([1,2,3]))
    try await restored.close();try await owner.close()
}
