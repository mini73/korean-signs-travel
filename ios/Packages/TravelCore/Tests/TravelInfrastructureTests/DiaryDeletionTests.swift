import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

private enum DeletionFailure:Error {case injected}
@Test func planDeletionIsAtomicAndKeepsBothDiariesPhotosAndSource() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let planBookID=UUID(),diaryBookID=UUID(),trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-04"),makeDayID:{UUID()})
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:1,input:PlanInput(kindID:"cafe",date:trip.endDate,time:LocalTime("12:00"),storeName:"Original cafe",address:"Private address",activity:"Tea",memo:"Private memo"),trip:trip)
    let root=url.deletingLastPathComponent(),source=root.appendingPathComponent("test-photo")
    try Data([9,8,7]).write(to:source)
    let media=try LocalMediaFiles(root:root)
    let photo=try await media.prepare(source:source,request:MediaPreparationRequest(tripID:trip.id,draftID:UUID(),revision:1,token:UUID(),mediaType:"image/png")).reference
    let day=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:"Day")
    let visit=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,plan:plan,text:"Visit",photos:[photo])
    let seed=try CoreDataSnapshotStore(url:url)
    _ = try await PlanningRepository(storage:seed,id:planBookID).commit(book:PlanBook(plans:[plan]),revision:0,operationID:UUID(),draft:nil)
    let before=try await DiaryRepository(storage:seed,id:diaryBookID).commit(DiaryBook(records:[day,visit]),revision:0,operationID:UUID())
    try await seed.close()
    let broken=try CoreDataSnapshotStore(url:url,beforeSave:{throw DeletionFailure.injected})
    let operation=VisitPlanDeletion(storage:broken,planBookID:planBookID,diaryBookID:diaryBookID)
    let command=try await operation.prepare(planID:plan.id,operationID:UUID(),kindLabel:"Cafe",locale:"en")
    await #expect(throws:DeletionFailure.self) {try await operation.apply(command)}
    #expect(try await PlanningRepository(storage:broken,id:planBookID).load()?.checkpoint.plans == [plan])
    #expect(try await DiaryRepository(storage:broken,id:diaryBookID).load() == before)
    try await broken.close()
    let live=try CoreDataSnapshotStore(url:url)
    let retry=VisitPlanDeletion(storage:live,planBookID:planBookID,diaryBookID:diaryBookID)
    try await retry.apply(command);try await retry.apply(command)
    #expect(try await PlanningRepository(storage:live,id:planBookID).load()?.checkpoint.plans.isEmpty == true)
    let after=try #require(await DiaryRepository(storage:live,id:diaryBookID).load())
    #expect(after.checkpoint.records == [day,visit])
    #expect(after.checkpoint.deletedPlans.count == 1)
    #expect(after.checkpoint.deletedPlans.first?.planID == plan.id)
    #expect(after.checkpoint.deletedPlans.first?.scheduledDate == trip.endDate)
    #expect(after.checkpoint.deletedPlans.first?.creationSequence == plan.sequence)
    #expect(after.checkpoint.records(tripID:trip.id,date:trip.startDate).count == 2)
    #expect(try await media.read(photo) == Data([9,8,7]))
    let edited=try after.checkpoint.saving(visit.editing(text:"Later edit",photos:[photo]))
    #expect(edited.deletedPlans == after.checkpoint.deletedPlans)
    await #expect(throws:TripError.targetNotFound) {try await retry.prepare(planID:plan.id,operationID:UUID(),kindLabel:"Cafe",locale:"en")}
    try await live.close()
}

@Test func deletedVisitDraftRemainsResumableAndCannotRestoreItsPlan() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let storage=try CoreDataSnapshotStore(url:url),planID=UUID(),diaryID=UUID()
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-04"),makeDayID:{UUID()})
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:1,input:PlanInput(kindID:"cafe",date:trip.startDate,time:nil,storeName:"",address:"",activity:"",memo:""),trip:trip)
    let planStore=PlanningRepository(storage:storage,id:planID),diaryStore=DiaryRepository(storage:storage,id:diaryID)
    _ = try await planStore.commit(book:PlanBook(plans:[plan]),revision:0,operationID:UUID(),draft:nil)
    let engine=DiaryEngine(store:diaryStore,makeID:{UUID()});try await engine.restore()
    var editor=try await engine.open(trip:trip,date:trip.startDate,plan:plan)
    editor.record=try editor.record.editing(text:"Unsaved visit",photos:[]);editor=try await engine.checkpoint(editor)
    let deletion=VisitPlanDeletion(storage:storage,planBookID:planID,diaryBookID:diaryID)
    try await deletion.apply(deletion.prepare(planID:plan.id,operationID:UUID(),kindLabel:"Cafe",locale:"en"))
    try await engine.restore(reload:true)
    #expect(await engine.activeDrafts().map(\.id) == [editor.id])
    let restored=try await engine.openDraft(id:editor.id)
    #expect(restored.record.text == "Unsaved visit")
    _ = try await engine.save(restored)
    #expect(await engine.snapshot().deletedPlans.count == 1)
    #expect(await engine.snapshot().records.first?.planID == plan.id)
    #expect(try await planStore.load()?.checkpoint.plans.isEmpty == true)
    try await storage.close()
}

@Test func trashRestoreAndPermanentDeletionKeepDiaryAndLegacySource() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let store=try CoreDataSnapshotStore(url:url),pid=UUID(),did=UUID()
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-04"),makeDayID:{UUID()})
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:1,input:PlanInput(kindID:"cafe",date:trip.startDate,time:nil,storeName:"Cafe",address:"A",activity:"Tea",memo:"M"),trip:trip)
    let diary=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,plan:plan,text:"Keep")
    _ = try await PlanningRepository(storage:store,id:pid).commit(book:PlanBook(plans:[plan]),revision:0,operationID:UUID(),draft:nil)
    _ = try await DiaryRepository(storage:store,id:did).commit(DiaryBook(records:[diary]),revision:0,operationID:UUID())
    let planning=PlanningEngine(store:PlanningRepository(storage:store,id:pid),makeID:{UUID()});try await planning.restore()
    var draft=try await planning.open(target:DraftTarget(context:.tripPlan,tripID:trip.id,localDate:trip.startDate,sourceSignID:nil,targetID:plan.id),kindID:"cafe")
    draft=try await planning.saveDraft(draft)
    let service=VisitPlanDeletion(storage:store,planBookID:pid,diaryBookID:did)
    try await service.apply(service.prepare(planID:plan.id,operationID:UUID(),kindLabel:"Cafe",locale:"en"))
    #expect(try await PlanningRepository(storage:store,id:pid).load()?.checkpoint.trashedPlans == [plan])
    let restore=try await service.prepareRestore(planID:plan.id,trip:trip,operationID:UUID())
    try await service.apply(restore);try await service.apply(restore)
    #expect(try await PlanningRepository(storage:store,id:pid).load()?.checkpoint.plans == [plan])
    #expect(try await DiaryRepository(storage:store,id:did).load()?.checkpoint.records == [diary])
    #expect(try await DiaryRepository(storage:store,id:did).load()?.checkpoint.deletedPlans.isEmpty == true)
    try await service.apply(service.prepare(planID:plan.id,operationID:UUID(),kindLabel:"Cafe",locale:"en"))
    try await service.apply(service.preparePermanentDeletion(planID:plan.id,operationID:UUID()))
    #expect(try await PlanningRepository(storage:store,id:pid).load()?.checkpoint.trashedPlans.isEmpty == true)
    try await planning.restore(reload:true)
    #expect(await planning.activeDrafts().isEmpty)
    let archived=try #require(await DraftRepository(storage:store).load(id:draft.id))
    if case let .plan(bytes)=archived.checkpoint.payload {
        let body=try #require(JSONSerialization.jsonObject(with:bytes) as? [String:Any])
        let input=try #require(body["input"] as? [String:Any])
        #expect(input["address"] as? String == "");#expect(input["memo"] as? String == "")
    } else {Issue.record("Not a plan draft") }
    #expect(try await DiaryRepository(storage:store,id:did).load()?.checkpoint.records == [diary])
    #expect(try await DiaryRepository(storage:store,id:did).load()?.checkpoint.deletedPlans.first?.creationSequence == 1)
    await #expect(throws:(any Error).self) {try await service.prepareRestore(planID:plan.id,trip:trip,operationID:UUID())}
    try await store.close()
}

@Test func representativeCleanupProtectsDiaryReferencesAndSurvivesRestart() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let app=root.appendingPathComponent("app"),store=try LocalRestoreStore(root:app),client=await store.client()
    let pid=UUID(uuidString:"00000000-0000-0000-0000-000000000004")!,did=UUID(uuidString:"00000000-0000-0000-0000-000000000005")!
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-04"),makeDayID:{UUID()})
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:1,input:PlanInput(kindID:"cafe",date:trip.startDate,time:nil,storeName:"Cafe",address:"A",activity:"Tea",memo:"M"),trip:trip)
    let source=root.appendingPathComponent("photo");try Data([1,2,3]).write(to:source)
    let photo=try await client.prepare(source:source,request:MediaPreparationRequest(tripID:trip.id,draftID:plan.id,revision:1,token:UUID(),mediaType:"image/png"))
    let exclusive=try await client.prepare(source:source,request:MediaPreparationRequest(tripID:trip.id,draftID:plan.id,revision:1,token:UUID(),mediaType:"image/png"))
    let diary=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,plan:plan,text:"Keep",photos:[photo.reference])
    _ = try await PlanningRepository(storage:client,id:pid).commit(book:PlanBook(pendingPhotoRemoval:[photo.reference,exclusive.reference]),revision:0,operationID:UUID(),draft:nil)
    _ = try await DiaryRepository(storage:client,id:did).commit(DiaryBook(records:[diary],deletedPlans:[DeletedPlanSource(plan:plan,kindLabel:"Cafe",locale:"en")]),revision:0,operationID:UUID())
    try await store.close()
    let reopened=try LocalRestoreStore(root:app),live=await reopened.client()
    try await live.removeUnreferencedPlanPhotos();try await live.removeUnreferencedPlanPhotos()
    #expect(try await live.read(photo.reference) == Data([1,2,3]))
    await #expect(throws:MediaError.missingPreparedFile) {try await live.read(exclusive.reference)}
    #expect(try await PlanningRepository(storage:live,id:pid).load()?.checkpoint.pendingPhotoRemoval.isEmpty == true)
    #expect(try Data(contentsOf:source) == Data([1,2,3]))
    try await reopened.close()
}

@Test func representativeCleanupDefersWhileDiaryPhotoIsProcessing() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let store=try LocalRestoreStore(root:root),client=await store.client(),trip=UUID(),draft=UUID()
    let target=try DraftTarget(context:.dayDiary,tripID:trip,localDate:LocalDate("2026-11-03"),sourceSignID:nil,targetID:UUID())
    let checkpoint=try DraftCheckpoint(target:target,payload:.dayDiary(Data("{}".utf8)),attachments:[],pendingMedia:DraftMediaPreparation(token:UUID(),baseRevision:1))
    _ = try await DraftRepository(storage:client).commit(id:draft,expectedRevision:0,operationID:UUID(),checkpoint:checkpoint)
    try await client.removeUnreferencedPlanPhotos()
    #expect(try await DraftRepository(storage:client).load(id:draft)?.checkpoint == checkpoint)
    try await store.close()
}

@Test func interruptedPermanentFileCleanupRetriesWithoutDeletingOtherFiles() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let app=root.appendingPathComponent("app"),store=try LocalRestoreStore(root:app),client=await store.client()
    let source=root.appendingPathComponent("photo"),bytes=Data([4,5,6]);try bytes.write(to:source)
    let request={try MediaPreparationRequest(tripID:UUID(),draftID:UUID(),revision:1,token:UUID(),mediaType:"image/png")}
    let first=try await client.prepare(source:source,request:request()).reference
    let second=try await client.prepare(source:source,request:request()).reference
    let retained=try await client.prepare(source:source,request:request()).reference
    let pid=UUID(uuidString:"00000000-0000-0000-0000-000000000004")!
    _ = try await PlanningRepository(storage:client,id:pid).commit(book:PlanBook(pendingPhotoRemoval:[first,second]),revision:0,operationID:UUID(),draft:nil)
    // Corrupt only an isolated candidate so cleanup stops after removing the first file.
    let files=FileManager.default.enumerator(at:app,includingPropertiesForKeys:nil)!
    let secondFile=try #require(files.allObjects.compactMap{$0 as? URL}.first{$0.lastPathComponent == String(second.relativePath.dropFirst(6))})
    try Data([0]).write(to:secondFile)
    await #expect(throws:MediaError.checksumMismatch) {try await client.removeUnreferencedPlanPhotos()}
    #expect(try await PlanningRepository(storage:client,id:pid).load()?.checkpoint.pendingPhotoRemoval == [first,second])
    await #expect(throws:MediaError.missingPreparedFile) {try await client.read(first)}
    #expect(try await client.read(retained) == bytes)
    try bytes.write(to:secondFile);try await store.close()
    let reopened=try LocalRestoreStore(root:app),live=await reopened.client()
    try await live.removeUnreferencedPlanPhotos();try await live.removeUnreferencedPlanPhotos()
    await #expect(throws:MediaError.missingPreparedFile) {try await live.read(second)}
    #expect(try await live.read(retained) == bytes)
    #expect(try await PlanningRepository(storage:live,id:pid).load()?.checkpoint.pendingPhotoRemoval.isEmpty == true)
    #expect(try Data(contentsOf:source) == bytes)
    try await reopened.close()
}
