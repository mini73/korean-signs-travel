import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

@Test func draftRestoresOriginalDateAndPlanSaveDoesNotRepeat() async throws {
    let url=try temporaryStoreURL(); defer { try? FileManager.default.removeItem(at:url.deletingLastPathComponent()) }
    let storage=try CoreDataSnapshotStore(url:url)
    let repo=PlanningRepository(storage:storage,id:UUID())
    let engine=PlanningEngine(store:repo,makeID:{UUID()}); try await engine.restore()
    let day=try LocalDate("2026-11-02"), tripID=UUID()
    let trip=try Trip.newKorean(id:tripID,name:"T",start:day,end:day.adding(days:2),makeDayID:{UUID()})
    let target=try DraftTarget(context:.tripPlan,tripID:tripID,localDate:day,sourceSignID:nil,targetID:nil)
    var draft=try await engine.open(target:target,kindID:"kind")
    draft.input.memo="preserve"
    draft=try await engine.saveDraft(draft)
    let restored=try await engine.open(target:target,kindID:"other")
    #expect(restored.id == draft.id && restored.input.memo == "preserve")
    let saved=try await engine.savePlan(draftID:draft.id,trip:trip)
    #expect(saved.input.date == day && saved.input.memo == "preserve")
    await #expect(throws:(any Error).self) { try await engine.savePlan(draftID:draft.id,trip:trip) }
    #expect(await engine.snapshot().plans.count == 1)
    try await storage.close()
}

@Test func savedPlanDateEditKeepsOriginalDraftAndPlanID() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let storage=try CoreDataSnapshotStore(url:url), day=try LocalDate("2026-11-02")
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:day,end:day.adding(days:2),makeDayID:{UUID()})
    let engine=PlanningEngine(store:PlanningRepository(storage:storage,id:UUID()),makeID:{UUID()});try await engine.restore()
    let initial=try DraftTarget(context:.tripPlan,tripID:trip.id,localDate:day,sourceSignID:nil,targetID:nil)
    let draft=try await engine.saveDraft(engine.open(target:initial,kindID:"k"))
    let plan=try await engine.savePlan(draftID:draft.id,trip:trip)
    let editTarget=try DraftTarget(context:.tripPlan,tripID:trip.id,localDate:day,sourceSignID:nil,targetID:plan.id)
    let editor=try await engine.open(target:editTarget,kindID:"k")
    let nextTarget=try DraftTarget(context:.tripPlan,tripID:trip.id,localDate:day.adding(days:1),sourceSignID:nil,targetID:plan.id)
    let moved=try await engine.retargetEditingDraft(editor,target:nextTarget)
    _ = try await engine.saveDraft(moved)
    let edited=try await engine.savePlan(draftID:moved.id,trip:trip)
    #expect(edited.id == plan.id && edited.input.date != plan.input.date)
    #expect(await engine.snapshot().plans.count == 1)
    try await storage.close()
}

@Test func staleEditingDraftCannotOverwriteNewerSavedPlan() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let storage=try CoreDataSnapshotStore(url:url),day=try LocalDate("2026-11-02")
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:day,end:day,makeDayID:{UUID()})
    let engine=PlanningEngine(store:PlanningRepository(storage:storage,id:UUID()),makeID:{UUID()});try await engine.restore()
    let seedTarget=try DraftTarget(context:.tripPlan,tripID:trip.id,localDate:day,sourceSignID:nil,targetID:nil)
    let seed=try await engine.saveDraft(engine.open(target:seedTarget,kindID:"k"))
    let plan=try await engine.savePlan(draftID:seed.id,trip:trip)
    let a=try DraftTarget(context:.tripPlan,tripID:trip.id,localDate:day,sourceSignID:nil,targetID:plan.id)
    let b=try DraftTarget(context:.learnPlan,tripID:trip.id,localDate:day,sourceSignID:"sign",targetID:plan.id)
    var first=try await engine.open(target:a,kindID:"k"),second=try await engine.open(target:b,kindID:"k")
    first.input.memo="newer";second.input.memo="older"
    first=try await engine.saveDraft(first);second=try await engine.saveDraft(second)
    _ = try await engine.savePlan(draftID:first.id,trip:trip)
    await #expect(throws:StorageError.revisionConflict) {try await engine.savePlan(draftID:second.id,trip:trip)}
    #expect(await engine.snapshot().plans.first?.input.memo == "newer")
    try await storage.close()
}

@Test func processingMediaCannotBeDroppedByPlanSaveOrTargetChange() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let storage=try CoreDataSnapshotStore(url:url),repoID=UUID(),draftID=UUID(),day=try LocalDate("2026-11-02")
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:day,end:day.adding(days:1),makeDayID:{UUID()})
    let input=PlanInput(kindID:"k",date:day,time:nil,storeName:"",address:"",activity:"",memo:"keep")
    let object=try JSONSerialization.jsonObject(with:JSONEncoder().encode(input))
    let data=try JSONSerialization.data(withJSONObject:["schemaVersion":1,"input":object])
    let target=try DraftTarget(context:.tripPlan,tripID:trip.id,localDate:day,sourceSignID:nil,targetID:nil)
    let checkpoint=try DraftCheckpoint(target:target,payload:.plan(data),attachments:[],pendingMedia:DraftMediaPreparation(token:UUID(),baseRevision:1))
    let repo=PlanningRepository(storage:storage,id:repoID)
    _ = try await repo.commit(book:PlanBook(plans:[],draftIDs:[draftID]),revision:0,operationID:UUID(),draft:PlanDraftWrite(id:draftID,revision:0,checkpoint:checkpoint))
    let engine=PlanningEngine(store:repo,makeID:{UUID()});try await engine.restore()
    let original=try await engine.open(target:target,kindID:"k")
    let other=try DraftTarget(context:.tripPlan,tripID:UUID(),localDate:day,sourceSignID:nil,targetID:nil)
    await #expect(throws:(any Error).self) {try await engine.fork(original,target:other)}
    await #expect(throws:(any Error).self) {try await engine.savePlan(draftID:draftID,trip:trip)}
    #expect(try await repo.draft(id:draftID)?.checkpoint == checkpoint)
    try await storage.close()
}
