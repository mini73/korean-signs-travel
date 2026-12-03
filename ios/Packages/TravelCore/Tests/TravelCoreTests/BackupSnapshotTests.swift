import Foundation
import Testing
@testable import TravelCore

@Test func backupSnapshotRejectsPendingPhotoWithoutChangingDraftAndAllowsResolvedRetry() throws {
    let id=UUID(),token=UUID()
    let target=try DraftTarget(context:.dayDiary,tripID:UUID(),localDate:LocalDate("2026-11-04"),sourceSignID:nil,targetID:UUID())
    let pending=try DraftCheckpoint(target:target,payload:.dayDiary(Data("{}".utf8)),attachments:[],pendingMedia:DraftMediaPreparation(token:token,baseRevision:1))
    let bytes=try JSONEncoder().encode(pending)
    let original=StoredSnapshot(key:SnapshotKey(scope:.draft,id:id),revision:1,payload:bytes)
    #expect(throws:BackupCaptureError.photoProcessing) {try BackupSnapshot(records:[original])}
    #expect(try JSONDecoder().decode(DraftCheckpoint.self,from:original.payload) == pending)
    let resolved=try DraftCheckpoint(target:target,payload:pending.payload,attachments:[],pendingMedia:nil)
    let retry=StoredSnapshot(key:original.key,revision:2,payload:try JSONEncoder().encode(resolved))
    let captured=try BackupSnapshot(records:[retry])
    try captured.requireUnchanged([retry])
    #expect(throws:BackupCaptureError.dataChanged) {try captured.requireUnchanged([original])}
    #expect(throws:BackupCaptureError.dataChanged) {try captured.requireUnchanged([])}
    #expect(throws:BackupCaptureError.dataChanged) {try captured.requireUnchanged([retry,StoredSnapshot(key:SnapshotKey(scope:.travel,id:UUID()),revision:1,payload:Data("{}".utf8))])}
}
@Test func backupSnapshotRejectsDuplicateKeysAndMalformedDrafts() throws {
    let record=StoredSnapshot(key:SnapshotKey(scope:.travel,id:UUID()),revision:1,payload:Data("{}".utf8))
    #expect(throws:StorageError.corruptRecord) {try BackupSnapshot(records:[record,record])}
    #expect(throws:(any Error).self) {try BackupSnapshot(records:[StoredSnapshot(key:SnapshotKey(scope:.draft,id:UUID()),revision:1,payload:Data("bad".utf8))])}
    #expect(throws:StorageError.corruptRecord) {try BackupSnapshot(records:[StoredSnapshot(key:record.key,revision:0,payload:record.payload)])}
}
