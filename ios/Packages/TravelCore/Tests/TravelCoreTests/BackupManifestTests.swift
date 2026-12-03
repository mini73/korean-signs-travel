import Foundation
import Testing
@testable import TravelCore

private func backupFiles() -> [BackupManifest.DataFile] {
    BackupManifest.Category.allCases.map { .init(category:$0, schemaVersion:1, byteCount:2, sha256:String(repeating:"a",count:64)) }
}
private func backup(_ files:[BackupManifest.DataFile]?=nil, media:[MediaReference]=[]) throws -> BackupManifest {
    try BackupManifest(id:UUID(),createdAt:Date(timeIntervalSince1970:1793700000),dataFiles:files ?? backupFiles(),media:media,contentReferences:[.init(id:"reviewed-pack",version:3)])
}
@Test func backupContractRoundTripsRequiredScopeAndReferencesWithoutOfflineClaim() throws {
    let reference=try MediaReference(relativePath:"media/"+UUID().uuidString,checksum:String(repeating:"b",count:64),byteCount:100,mediaType:"image/jpeg")
    let value=try backup(media:[reference])
    let decoded=try JSONDecoder().decode(BackupManifest.self,from:JSONEncoder().encode(value))
    #expect(decoded == value)
    #expect(decoded.contentAvailability == .requiresAssetVerification)
    #expect(decoded.contentReferences.first?.version == 3)
    #expect(decoded.media == [reference])
    #expect(Set(decoded.dataFiles.map(\.category)) == Set(BackupManifest.Category.allCases))
}
@Test func backupRejectsEachMissingCategoryAndDuplicateInventories() throws {
    for category in BackupManifest.Category.allCases {
        #expect(throws:BackupContractError.invalidManifest) {try backup(backupFiles().filter{$0.category != category})}
    }
    #expect(throws:BackupContractError.invalidManifest) {try backup(backupFiles()+[backupFiles()[0]])}
    let photo=try MediaReference(relativePath:"media/"+UUID().uuidString,checksum:String(repeating:"b",count:64),byteCount:100,mediaType:"image/jpeg")
    #expect(throws:BackupContractError.invalidManifest) {try backup(media:[photo,photo])}
}
@Test func backupDecodeRejectsUnsupportedVersionExcludedScopeAndUnsafePaths() throws {
    let bytes=try JSONEncoder().encode(backup())
    let original=try #require(JSONSerialization.jsonObject(with:bytes) as? [String:Any])
    for category in ["osPermissions","authenticationSecrets","unfinishedQuiz","bookExports","contentAssets"] {
        var json=original;var files=try #require(json["dataFiles"] as? [[String:Any]])
        files[0]["category"]=category;json["dataFiles"]=files
        #expect(throws:(any Error).self) {try JSONDecoder().decode(BackupManifest.self,from:JSONSerialization.data(withJSONObject:json))}
    }
    var newer=original;newer["formatVersion"]=2
    #expect(throws:BackupContractError.unsupportedVersion) {try JSONDecoder().decode(BackupManifest.self,from:JSONSerialization.data(withJSONObject:newer))}
    for path in ["../secret","/absolute","data/trips.json/../../secret","data/TRIPS.json"] {
        var json=original;var files=try #require(json["dataFiles"] as? [[String:Any]])
        files[0]["path"]=path;json["dataFiles"]=files
        #expect(throws:(any Error).self) {try JSONDecoder().decode(BackupManifest.self,from:JSONSerialization.data(withJSONObject:json))}
    }
}
@Test func backupRejectsInvalidFileMetadataAndConflictingContentReferences() throws {
    var files=backupFiles();files[0] = .init(category:files[0].category,schemaVersion:0,byteCount:0,sha256:"bad")
    #expect(throws:BackupContractError.invalidManifest) {try backup(files)}
    #expect(throws:BackupContractError.invalidManifest) {
        try BackupManifest(id:UUID(),createdAt:Date(),dataFiles:backupFiles(),media:[],contentReferences:[.init(id:"pack",version:1),.init(id:"pack",version:2)])
    }
}

@Test func backupInventoryRequiresEveryReferencedPhotoWithMatchingMetadata() throws {
    let photo=try MediaReference(relativePath:"media/"+UUID().uuidString,checksum:String(repeating:"c",count:64),byteCount:12,mediaType:"image/jpeg")
    #expect(throws:BackupContractError.invalidManifest) {try backup().validateMediaReferences([photo])}
    let archive=try backup(media:[photo])
    try archive.validateMediaReferences([photo,photo])
    let changed=try MediaReference(relativePath:photo.relativePath,checksum:String(repeating:"d",count:64),byteCount:12,mediaType:"image/jpeg")
    #expect(throws:BackupContractError.invalidManifest) {try archive.validateMediaReferences([changed])}
}

@Test func backupSourceEncodingPreservesDiaryOrderAndDeletedPlanCreationSequence() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"Backup",start:LocalDate("2026-11-04"),end:LocalDate("2026-11-05"),makeDayID:{UUID()})
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:9,input:PlanInput(kindID:"cafe",date:trip.startDate,time:nil,storeName:"Cafe",address:"",activity:"",memo:""),trip:trip)
    let known=DeletedPlanSource(plan:plan,kindLabel:"Cafe",locale:"en")
    var raw=try #require(JSONSerialization.jsonObject(with:JSONEncoder().encode(known)) as? [String:Any]);raw.removeValue(forKey:"creationSequence")
    let unknown=try JSONDecoder().decode(DeletedPlanSource.self,from:JSONSerialization.data(withJSONObject:raw))
    let visit=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,plan:plan,text:"Visit")
    let day=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:"Day")
    for source in [known,unknown] {
        let original=try DiaryBook(records:[visit,day],deletedPlans:[source])
        let restored=try JSONDecoder().decode(DiaryBook.self,from:JSONEncoder().encode(original))
        #expect(restored == original)
        #expect(restored.records.map(\.id) == [visit.id,day.id])
        #expect(restored.deletedPlans.first?.creationSequence == source.creationSequence)
    }
}
