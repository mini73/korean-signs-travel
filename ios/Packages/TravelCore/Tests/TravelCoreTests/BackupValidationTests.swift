import Foundation
import Testing
@testable import TravelCore

@Test func backupValidationAcceptsEmptyPayloadAndRejectsProjectionChanges() throws {
    let payload=try BackupPayload(snapshot:BackupSnapshot(records:[]))
    #expect(try BackupValidation.validate(files:payload.files,media:[]).records.isEmpty)
    var changed=payload.files
    changed[.settings]=Data(#"{"schemaVersion":1,"locale":"ja","snapshots":[]}"#.utf8)
    #expect(throws:(any Error).self) {try BackupValidation.validate(files:changed,media:[])}
    changed=payload.files
    changed[.savedPlaces]=Data(#"{"schemaVersion":0,"snapshots":[]}"#.utf8)
    #expect(throws:(any Error).self) {try BackupValidation.validate(files:changed,media:[])}
}
@Test func backupJSONBudgetRejectsDepthAndCountsEmbeddedObjects() throws {
    #expect(throws:(any Error).self) {try BackupValidation.checkJSON(Data((String(repeating:"[",count:65)+"0"+String(repeating:"]",count:65)).utf8))}
    let nested=Data(#"[{"id":"a"},{"id":"b"}]"#.utf8).base64EncodedString()
    let bytes=Data("{\"graph\":\"\(nested)\"}".utf8)
    #expect(try BackupValidation.checkJSON(bytes) == 2)
}
@Test func backupValidationRejectsDuplicateSnapshotKeys() throws {
    let value=try StoredSnapshot(key:SnapshotKey(scope:.travel,id:UUID(uuidString:"00000000-0000-0000-0000-000000000003")!),revision:1,payload:JSONEncoder().encode(TravelCheckpoint(graph:JSONEncoder().encode(TripCatalog()))))
    let payload=try BackupPayload(snapshot:BackupSnapshot(records:[value]))
    var files=payload.files
    files[.trips]=try JSONSerialization.data(withJSONObject:["schemaVersion":1,"snapshots":[JSONSerialization.jsonObject(with:JSONEncoder().encode(value)),JSONSerialization.jsonObject(with:JSONEncoder().encode(value))]])
    #expect(throws:(any Error).self) {try BackupValidation.validate(files:files,media:[])}
}

private func validationRow(_ number:Int,_ value:some Encodable) throws -> StoredSnapshot {
    StoredSnapshot(key:SnapshotKey(scope:.travel,id:UUID(uuidString:String(format:"00000000-0000-0000-0000-%012d",number))!),revision:1,payload:try JSONEncoder().encode(TravelCheckpoint(graph:JSONEncoder().encode(value))))
}
@Test func backupValidationPreservesDeletedAndUnlinkedDiariesAndChecksOwners() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"Synthetic",start:LocalDate("2026-11-04"),end:LocalDate("2026-11-04"),makeDayID:{UUID()})
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:1,input:PlanInput(kindID:"cafe",date:trip.startDate,time:nil,storeName:"test",address:"",activity:"",memo:""),trip:trip)
    let record=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,plan:plan,text:"Retained")
    for sources in [[],[DeletedPlanSource(plan:plan,kindLabel:"Cafe",locale:"en")]] {
        let rows=try [validationRow(3,TripCatalog().adding(trip)),validationRow(5,DiaryBook(records:[record],deletedPlans:sources))]
        let payload=try BackupPayload(snapshot:BackupSnapshot(records:rows))
        #expect(try BackupValidation.validate(files:payload.files,media:[]).records==rows)
        var bad=rows;bad.removeFirst()
        let broken=try BackupPayload(snapshot:BackupSnapshot(records:bad))
        #expect(throws:BackupValidationError.invalidReference) {try BackupValidation.validate(files:broken.files,media:[])}
    }
    let rows=try [validationRow(3,TripCatalog().adding(trip)),validationRow(4,PlanBook(plans:[plan])),validationRow(5,DiaryBook(records:[record],deletedPlans:[DeletedPlanSource(plan:plan,kindLabel:"Cafe",locale:"en")]))]
    let payload=try BackupPayload(snapshot:BackupSnapshot(records:rows))
    #expect(throws:BackupValidationError.invalidReference) {try BackupValidation.validate(files:payload.files,media:[])}
}
@Test func backupValidationInspectsLearningAndDraftBodiesWithoutChangingBytes() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"Synthetic",start:LocalDate("2026-11-04"),end:LocalDate("2026-11-04"),makeDayID:{UUID()})
    let editor=DiaryEditor(id:UUID(),revision:1,record:try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:"draft"),base:nil,saved:false,pendingMedia:nil)
    let rows=try [validationRow(3,TripCatalog().adding(trip)),validationRow(5,DiaryBook(draftIDs:[editor.id])),StoredSnapshot(key:SnapshotKey(scope:.draft,id:editor.id),revision:1,payload:JSONEncoder().encode(editor.checkpoint(saved:false))),StoredSnapshot(key:SnapshotKey(scope:.learning,id:UUID(uuidString:"00000000-0000-0000-0000-000000000001")!),revision:1,payload:JSONEncoder().encode(LearningDocument().checkpoint()))]
    let snapshot=try BackupSnapshot(records:rows),payload=try BackupPayload(snapshot:snapshot)
    #expect(try BackupValidation.validate(files:payload.files,media:[])==snapshot)
}
@Test func backupJSONBudgetRejectsTooManyRecordsAndEncodedDepth() throws {
    let many="["+Array(repeating:#"{"id":"test"}"#,count:100_001).joined(separator:",")+"]"
    #expect(throws:BackupValidationError.limitExceeded) {try BackupValidation.checkJSON(Data(many.utf8))}
    let deep=String(repeating:"[",count:64)+"0"+String(repeating:"]",count:64)
    #expect(throws:BackupValidationError.limitExceeded) {try BackupValidation.checkJSON(Data("{\"graph\":\"\(Data(deep.utf8).base64EncodedString())\"}".utf8))}
}

@Test func backupValidationRejectsPlanDraftSavedIDOwnedByAnotherTrip() throws {
    let a=try Trip.newKorean(id:UUID(),name:"A",start:LocalDate("2026-11-04"),end:LocalDate("2026-11-04"),makeDayID:{UUID()})
    let b=try Trip.newKorean(id:UUID(),name:"B",start:a.startDate,end:a.endDate,makeDayID:{UUID()})
    let input=PlanInput(kindID:"cafe",date:a.startDate,time:nil,storeName:"",address:"",activity:"",memo:"")
    let plan=try VisitPlan(id:UUID(),tripID:b.id,sequence:1,input:input,trip:b)
    let target=try DraftTarget(context:.tripPlan,tripID:a.id,localDate:a.startDate,sourceSignID:nil,targetID:nil)
    let editor=PlanEditor(id:UUID(),revision:1,target:target,input:input,savedPlanID:plan.id,basePlan:nil,attachments:[],pendingMedia:nil)
    let row=try StoredSnapshot(key:SnapshotKey(scope:.draft,id:editor.id),revision:1,payload:JSONEncoder().encode(editor.checkpoint(savedPlanID:plan.id)))
    let records=try [validationRow(3,TripCatalog().adding(a).adding(b)),validationRow(4,PlanBook(plans:[plan],draftIDs:[editor.id])),row]
    let payload=try BackupPayload(snapshot:BackupSnapshot(records:records))
    #expect(throws:BackupValidationError.invalidReference) {try BackupValidation.validate(files:payload.files,media:[])}
}
@Test func backupValidationRejectsDraftDiaryIDReboundToAnotherTrip() throws {
    let a=try Trip.newKorean(id:UUID(),name:"A",start:LocalDate("2026-11-04"),end:LocalDate("2026-11-04"),makeDayID:{UUID()})
    let b=try Trip.newKorean(id:UUID(),name:"B",start:a.startDate,end:a.endDate,makeDayID:{UUID()})
    let existing=try DiaryRecord(id:UUID(),trip:b,date:b.startDate,text:"saved")
    let editor=DiaryEditor(id:UUID(),revision:1,record:try DiaryRecord(id:existing.id,trip:a,date:a.startDate,text:"draft"),base:nil,saved:false,pendingMedia:nil)
    let row=try StoredSnapshot(key:SnapshotKey(scope:.draft,id:editor.id),revision:1,payload:JSONEncoder().encode(editor.checkpoint(saved:false)))
    let records=try [validationRow(3,TripCatalog().adding(a).adding(b)),validationRow(5,DiaryBook(records:[existing],draftIDs:[editor.id])),row]
    let payload=try BackupPayload(snapshot:BackupSnapshot(records:records))
    #expect(throws:BackupValidationError.invalidReference) {try BackupValidation.validate(files:payload.files,media:[])}
}

@Test func backupValidationAcceptsCompletedQuizWithoutChangingLearningLocale() throws {
    let item=QuizItem(id:"q",prompt:"Synthetic",hint:"hint",explanation:"test",answer:"a",options:["a","b"])
    var run=try QuizRun(id:UUID(),locale:"ja",items:[item],choiceCount:2)
    try run.pick("a",questionID:"q")
    let completion=try QuizCompletion(run:run,at:Instant(Date(timeIntervalSince1970:0)))
    var learning=LearningDocument();learning.locale="ja"
    let rows=try [StoredSnapshot(key:SnapshotKey(scope:.quiz,id:UUID(uuidString:"00000000-0000-0000-0000-000000000002")!),revision:1,payload:JSONEncoder().encode(QuizCheckpoint(completedResults:JSONEncoder().encode([completion])))),StoredSnapshot(key:SnapshotKey(scope:.learning,id:UUID(uuidString:"00000000-0000-0000-0000-000000000001")!),revision:1,payload:JSONEncoder().encode(learning.checkpoint()))]
    let snapshot=try BackupSnapshot(records:rows),payload=try BackupPayload(snapshot:snapshot)
    #expect(try BackupValidation.validate(files:payload.files,media:[])==snapshot)
}
