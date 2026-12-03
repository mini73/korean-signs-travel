import Foundation
import Testing
@testable import TravelCore

@Test func backupPayloadPreservesSourceBytesDiaryOrderAndSharedPhotoReferences() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"Keep",start:LocalDate("2026-11-04"),end:LocalDate("2026-11-06"),makeDayID:{UUID()})
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:7,input:PlanInput(kindID:"cafe",date:trip.startDate,time:nil,storeName:"Cafe",address:"private",activity:"",memo:"private memo"),trip:trip)
    let photo=try MediaReference(relativePath:"media/"+UUID().uuidString,checksum:String(repeating:"a",count:64),byteCount:10,mediaType:"image/jpeg")
    let visit=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,plan:plan,text:"Visit",photos:[photo])
    let day=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:"Day",photos:[photo])
    let diaries=try DiaryBook(records:[visit,day],deletedPlans:[DeletedPlanSource(plan:plan,kindLabel:"Cafe",locale:"en")])
    let encoder=JSONEncoder()
    func stored(_ n:Int,_ value:some Encodable)throws->StoredSnapshot {
        StoredSnapshot(key:SnapshotKey(scope:.travel,id:UUID(uuidString:String(format:"00000000-0000-0000-0000-%012d",n))!),revision:3,payload:try encoder.encode(TravelCheckpoint(graph:encoder.encode(value))))
    }
    let records=try [stored(3,TripCatalog().adding(trip)),stored(4,PlanBook()),stored(5,diaries),stored(6,NotificationSettings())]
    let capture=try BackupSnapshot(records:records),payload=try BackupPayload(snapshot:capture)
    #expect(payload.files.count == 9);#expect(payload.media == [photo])
    let file=try #require(payload.files[.diaries])
    struct Section:Decodable {let schemaVersion:Int;let snapshots:[StoredSnapshot]}
    let section=try JSONDecoder().decode(Section.self,from:file)
    #expect(section.snapshots == [records[2]])
    let checkpoint=try JSONDecoder().decode(TravelCheckpoint.self,from:section.snapshots[0].payload)
    let restored=try JSONDecoder().decode(DiaryBook.self,from:checkpoint.graph)
    #expect(restored == diaries);#expect(restored.records.map(\.id) == [visit.id,day.id])
    struct Deleted:Decodable {let records:[DeletedPlanSource]}
    #expect(try JSONDecoder().decode(Deleted.self,from:#require(payload.files[.deletedPlanSources])).records == diaries.deletedPlans)
    #expect(capture.records == records.sorted{$0.key.storageKey < $1.key.storageKey})
}
@Test func backupPayloadRejectsUnknownStoredDataInsteadOfSilentlyDroppingIt() throws {
    let unknown=StoredSnapshot(key:SnapshotKey(scope:.travel,id:UUID()),revision:1,payload:Data("{}".utf8))
    #expect(throws:StorageError.unsupportedSchema) {try BackupPayload(snapshot:BackupSnapshot(records:[unknown]))}
}
@Test func backupPayloadRejectsMissingIndexedDraftAndMalformedDiaryBody() throws {
    let book=try PlanBook(draftIDs:[UUID()])
    let bytes=try JSONEncoder().encode(TravelCheckpoint(graph:JSONEncoder().encode(book)))
    let record=StoredSnapshot(key:SnapshotKey(scope:.travel,id:UUID(uuidString:"00000000-0000-0000-0000-000000000004")!),revision:1,payload:bytes)
    #expect(throws:StorageError.corruptRecord) {try BackupPayload(snapshot:BackupSnapshot(records:[record]))}
    let target=try DraftTarget(context:.dayDiary,tripID:UUID(),localDate:LocalDate("2026-11-04"),sourceSignID:nil,targetID:UUID())
    let draft=try DraftCheckpoint(target:target,payload:.dayDiary(Data("{}".utf8)),attachments:[],pendingMedia:nil)
    #expect(throws:(any Error).self) {try BackupPayload(snapshot:BackupSnapshot(records:[StoredSnapshot(key:SnapshotKey(scope:.draft,id:UUID()),revision:1,payload:JSONEncoder().encode(draft))]))}
}
@Test func backupPayloadKeepsPhotosReferencedOnlyByDraftBase() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"Base",start:LocalDate("2026-11-04"),end:LocalDate("2026-11-04"),makeDayID:{UUID()})
    let photo=try MediaReference(relativePath:"media/"+UUID().uuidString,checksum:String(repeating:"a",count:64),byteCount:10,mediaType:"image/jpeg")
    let base=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:"Base",photos:[photo])
    let current=try base.editing(text:"Draft",photos:[])
    let editor=DiaryEditor(id:UUID(),revision:1,record:current,base:base,saved:false,pendingMedia:nil)
    let checkpoint=try editor.checkpoint(saved:false)
    let record=StoredSnapshot(key:SnapshotKey(scope:.draft,id:editor.id),revision:1,payload:try JSONEncoder().encode(checkpoint))
    #expect(try BackupPayload(snapshot:BackupSnapshot(records:[record])).media == [photo])
}
