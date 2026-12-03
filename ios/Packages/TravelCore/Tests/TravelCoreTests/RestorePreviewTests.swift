import Foundation
import Testing
@testable import TravelCore

@Test func restorePreviewRequiresSameCurrentSnapshotAndExplicitConfirmation() throws {
    let old=try BackupSnapshot(records:[])
    let preview=try RestorePreview(current:old,incoming:old,contentReferences:[])
    #expect(preview.current.recordCount == 0)
    #expect(preview.incoming.photoCount == 0)
    #expect(preview.contentAssetsIncluded == false)
    #expect(throws:RestoreError.confirmationRequired) {try preview.authorize(current:old,incoming:old,confirmed:false)}
    try preview.authorize(current:old,incoming:old,confirmed:true)
    let changed=try BackupSnapshot(records:[StoredSnapshot(key:SnapshotKey(scope:.travel,id:UUID()),revision:1,payload:Data())])
    #expect(throws:BackupCaptureError.dataChanged) {try preview.authorize(current:changed,incoming:old,confirmed:true)}
    #expect(throws:BackupCaptureError.dataChanged) {try preview.authorize(current:old,incoming:changed,confirmed:true)}
}
@Test func restorePreviewRejectsUnknownRecordsRatherThanUnderstatingImpact() throws {
    let invalid=try BackupSnapshot(records:[StoredSnapshot(key:SnapshotKey(scope:.travel,id:UUID()),revision:1,payload:Data())])
    #expect(throws:(any Error).self) {try RestorePreview(current:invalid,incoming:BackupSnapshot(records:[]),contentReferences:[])}
}

@Test func restorePreviewCountsBothDiariesDeletedSourcesAndUniquePhotosWithoutReordering() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"Preview",start:LocalDate("2026-11-05"),end:LocalDate("2026-11-06"),makeDayID:{UUID()})
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:7,input:PlanInput(kindID:"cafe",date:trip.startDate,time:nil,storeName:"Cafe",address:"",activity:"",memo:""),trip:trip)
    let photo=try MediaReference(relativePath:"media/"+UUID().uuidString,checksum:String(repeating:"a",count:64),byteCount:10,mediaType:"image/jpeg")
    let visit=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,plan:plan,text:"Visit",photos:[photo])
    let day=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:"Day",photos:[photo])
    let diaries=try DiaryBook(records:[visit,day],deletedPlans:[DeletedPlanSource(plan:plan,kindLabel:"Cafe",locale:"en")])
    let encoder=JSONEncoder()
    func stored(_ n:Int,_ value:some Encodable)throws->StoredSnapshot {
        StoredSnapshot(key:SnapshotKey(scope:.travel,id:UUID(uuidString:String(format:"00000000-0000-0000-0000-%012d",n))!),revision:3,payload:try encoder.encode(TravelCheckpoint(graph:encoder.encode(value))))
    }
    let records=try [stored(3,TripCatalog().adding(trip)),stored(4,PlanBook()),stored(5,diaries),stored(6,NotificationSettings())]
    let incoming=try BackupSnapshot(records:records)
    let reference=BackupManifest.ContentReference(id:"missing-pack",version:1)
    let preview=try RestorePreview(current:BackupSnapshot(records:[]),incoming:incoming,contentReferences:[reference])
    #expect(preview.current.tripCount==0)
    #expect(preview.incoming.tripCount==1)
    #expect(preview.incoming.planCount==0)
    #expect(preview.incoming.dayDiaryCount==1)
    #expect(preview.incoming.visitDiaryCount==1)
    #expect(preview.incoming.deletedPlanCount==1)
    #expect(preview.incoming.photoCount==1)
    #expect(preview.incoming.photoBytes==10)
    #expect(preview.incoming.settingsIncluded)
    #expect(preview.contentReferences==[reference])
    #expect(!preview.contentAssetsIncluded)
    #expect(incoming.records==records.sorted{$0.key.storageKey<$1.key.storageKey})
}
