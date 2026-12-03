import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

@Test func backupCaptureReadsWholeCommittedGenerationIncludingNewKeys() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let store=try CoreDataSnapshotStore(url:url)
    let a=SnapshotKey(scope:.travel,id:UUID()),b=SnapshotKey(scope:.draft,id:UUID())
    _ = try await store.commit(operationID:UUID(),changes:[SnapshotMutation(key:a,expectedRevision:0,payload:Data("0".utf8)),SnapshotMutation(key:b,expectedRevision:0,payload:Data("0".utf8))])
    let secondWriter=try CoreDataSnapshotStore(url:url)
    async let writer:Void = {
        for revision in 1...20 {
            _ = try await secondWriter.commit(operationID:UUID(),changes:[SnapshotMutation(key:a,expectedRevision:Int64(revision),payload:Data("\(revision)".utf8)),SnapshotMutation(key:b,expectedRevision:Int64(revision),payload:Data("\(revision)".utf8))])
        }
    }()
    for _ in 0..<20 {
        let frame=try await store.captureForBackup()
        #expect(frame.count == 2);#expect(frame[0].revision == frame[1].revision);#expect(frame[0].payload == frame[1].payload)
    }
    try await writer
    try await secondWriter.close()
    let before=try await store.captureForBackup()
    _ = try await store.commit(operationID:UUID(),changes:[SnapshotMutation(key:SnapshotKey(scope:.draft,id:UUID()),expectedRevision:0,payload:Data("new".utf8))])
    #expect(try await store.captureForBackup() != before)
    try await store.close()
    await #expect(throws:StorageError.closed) {try await store.captureForBackup()}
}

private enum BackupInjected:Error {case diskFull, denied}
private func diaryBody(_ target:DraftTarget,photos:[MediaReference]) throws -> Data {
    let trip=try Trip.newKorean(id:target.tripID!,name:"Synthetic",start:target.localDate!,end:target.localDate!,makeDayID:{UUID()})
    let record=try DiaryRecord(id:target.targetID!,trip:trip,date:target.localDate!,text:"Draft",photos:photos)
    return try JSONSerialization.data(withJSONObject:["record":JSONSerialization.jsonObject(with:JSONEncoder().encode(record)),"saved":false])
}
private func draftRecord(pending:Bool,attachments:[MediaReference]=[]) throws -> StoredSnapshot {
    let target=try DraftTarget(context:.dayDiary,tripID:UUID(),localDate:LocalDate("2026-11-04"),sourceSignID:nil,targetID:UUID())
    let value=try DraftCheckpoint(target:target,payload:.dayDiary(diaryBody(target,photos:attachments)),attachments:attachments,pendingMedia:pending ? DraftMediaPreparation(token:UUID(),baseRevision:1):nil)
    return StoredSnapshot(key:SnapshotKey(scope:.draft,id:UUID()),revision:1,payload:try JSONEncoder().encode(value))
}
private actor BackupSource:BackupSnapshotSource {
    var values:[StoredSnapshot];var next:[StoredSnapshot]?
    init(_ values:[StoredSnapshot],next:[StoredSnapshot]?=nil) {self.values=values;self.next=next}
    func captureForBackup() -> [StoredSnapshot] {let result=values;if let next {values=next;self.next=nil};return result}
}
@Test func backupPackageWritesAllRequiredFilesAndKeepsPrivateMediaAcrossRetry() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer{try? FileManager.default.removeItem(at:root)}
    let media=try LocalMediaFiles(root:root.appendingPathComponent("source"))
    let source=root.appendingPathComponent("photo");try Data("synthetic photo".utf8).write(to:source)
    let prepared=try await media.prepare(source:source,request:MediaPreparationRequest(tripID:UUID(),draftID:UUID(),revision:1,token:UUID(),mediaType:"image/jpeg"))
    let record=try draftRecord(pending:false,attachments:[prepared.reference])
    let destination=root.appendingPathComponent("private-backups")
    let failing=LocalBackupPackages(root:destination,beforeWrite:{_ in throw BackupInjected.diskFull})
    await #expect(throws:BackupInjected.self) {try await failing.prepare(source:BackupSource([record]),media:media,contentReferences:[])}
    #expect(try FileManager.default.contentsOfDirectory(atPath:destination.path).isEmpty)
    #expect(try await media.read(prepared.reference) == Data("synthetic photo".utf8))
    let good=LocalBackupPackages(root:destination)
    let package=try await good.prepare(source:BackupSource([record]),media:media,contentReferences:[.init(id:"pack",version:1)])
    let manifest=try JSONDecoder().decode(BackupManifest.self,from:Data(contentsOf:package.directory.appendingPathComponent("manifest.json")))
    #expect(manifest == package.manifest);#expect(manifest.dataFiles.count == 9)
    #expect(try Data(contentsOf:package.directory.appendingPathComponent(prepared.reference.relativePath)) == Data("synthetic photo".utf8))
    #expect((try FileManager.default.attributesOfItem(atPath:package.directory.path)[.posixPermissions] as? NSNumber)?.intValue == 0o700)
    #expect((try FileManager.default.attributesOfItem(atPath:package.directory.appendingPathComponent("manifest.json").path)[.posixPermissions] as? NSNumber)?.intValue == 0o600)
    #expect(try package.directory.resourceValues(forKeys:[.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    await #expect(throws:BackupInjected.self) {try await failing.prepare(source:BackupSource([record]),media:media,contentReferences:[])}
    #expect(FileManager.default.fileExists(atPath:package.directory.appendingPathComponent("manifest.json").path))
}
@Test func backupPendingMissingPhotoChangedDataAndCancellationNeverPublish() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer{try? FileManager.default.removeItem(at:root)}
    let destination=root.appendingPathComponent("private-backups"),media=try LocalMediaFiles(root:root.appendingPathComponent("source"))
    let exporter=LocalBackupPackages(root:destination)
    await #expect(throws:BackupCaptureError.photoProcessing) {try await exporter.prepare(source:BackupSource([try draftRecord(pending:true)]),media:media,contentReferences:[])}
    let reference=try MediaReference(relativePath:"media/"+UUID().uuidString,checksum:String(repeating:"a",count:64),byteCount:10,mediaType:"image/jpeg")
    await #expect(throws:MediaError.missingPreparedFile) {try await exporter.prepare(source:BackupSource([try draftRecord(pending:false,attachments:[reference])]),media:media,contentReferences:[])}
    let record=try draftRecord(pending:false)
    await #expect(throws:BackupCaptureError.dataChanged) {try await exporter.prepare(source:BackupSource([],next:[record]),media:media,contentReferences:[])}
    let cancelled=LocalBackupPackages(root:destination,beforeWrite:{_ in withUnsafeCurrentTask{$0?.cancel()}})
    let task=Task {try await cancelled.prepare(source:BackupSource([]),media:media,contentReferences:[])}
    await #expect(throws:CancellationError.self) {try await task.value}
    #expect(try FileManager.default.contentsOfDirectory(atPath:destination.path).isEmpty)
    _ = try await exporter.prepare(source:BackupSource([record]),media:media,contentReferences:[])
}
@Test func backupInterruptedCandidatesAreRemovedWithoutDeletingNormalPackages() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer{try? FileManager.default.removeItem(at:root)}
    let destination=root.appendingPathComponent("private-backups")
    let interrupted=destination.appendingPathComponent(".partial-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:interrupted,withIntermediateDirectories:true)
    try Data("partial private bytes".utf8).write(to:interrupted.appendingPathComponent("photo"))
    let normal=destination.appendingPathComponent("existing.kstbackup");try FileManager.default.createDirectory(at:normal,withIntermediateDirectories:true)
    let sentinel=normal.appendingPathComponent("keep");try Data("keep".utf8).write(to:sentinel)
    let exporter=LocalBackupPackages(root:destination)
    try await exporter.recoverInterrupted()
    #expect(!FileManager.default.fileExists(atPath:interrupted.path))
    #expect(try Data(contentsOf:sentinel) == Data("keep".utf8))
}

@Test func backupPhotoPreparationAndSaveFailuresPreservePendingUntilSuccessfulRetry() async throws {
    let url=try temporaryStoreURL(),root=url.deletingLastPathComponent();defer{try? FileManager.default.removeItem(at:root)}
    let store=try CoreDataSnapshotStore(url:url),trip=UUID(),draft=UUID(),token=UUID()
    let target=try DraftTarget(context:.dayDiary,tripID:trip,localDate:LocalDate("2026-11-04"),sourceSignID:nil,targetID:UUID())
    let checkpoint=try DraftCheckpoint(target:target,payload:.dayDiary(diaryBody(target,photos:[])),attachments:[],pendingMedia:DraftMediaPreparation(token:token,baseRevision:1))
    let repo=DraftRepository(storage:store)
    _ = try await repo.commit(id:draft,expectedRevision:0,operationID:UUID(),checkpoint:checkpoint)
    let source=root.appendingPathComponent("original");try Data("photo bytes".utf8).write(to:source)
    let mediaRoot=root.appendingPathComponent("files")
    let failing=try LocalMediaFiles(root:mediaRoot,beforePromote:{throw BackupInjected.diskFull})
    let request=MediaPreparationRequest(tripID:trip,draftID:draft,revision:1,token:token,mediaType:"image/jpeg")
    await #expect(throws:BackupInjected.self) {try await failing.prepare(source:source,request:request)}
    let exporter=LocalBackupPackages(root:root.appendingPathComponent("backups"))
    await #expect(throws:BackupCaptureError.photoProcessing) {try await exporter.prepare(source:store,media:failing,contentReferences:[])}
    #expect(try await repo.load(id:draft)?.checkpoint == checkpoint)
    let good=try LocalMediaFiles(root:mediaRoot);_ = try await good.recoverPending()
    let prepared=try await good.prepare(source:source,request:request)
    let badStore=try CoreDataSnapshotStore(url:url,beforeSave:{throw BackupInjected.diskFull})
    let completed=try DraftCheckpoint(target:target,payload:.dayDiary(diaryBody(target,photos:[prepared.reference])),attachments:[prepared.reference],pendingMedia:nil)
    let operation=UUID()
    await #expect(throws:BackupInjected.self) {try await DraftRepository(storage:badStore).commit(id:draft,expectedRevision:1,operationID:operation,checkpoint:completed)}
    try await badStore.close()
    await #expect(throws:BackupCaptureError.photoProcessing) {try await exporter.prepare(source:store,media:good,contentReferences:[])}
    #expect(try await good.read(prepared.reference) == Data("photo bytes".utf8))
    _ = try await repo.commit(id:draft,expectedRevision:1,operationID:operation,checkpoint:completed)
    let package=try await exporter.prepare(source:store,media:good,contentReferences:[])
    #expect(package.manifest.media == [prepared.reference])
    #expect(try Data(contentsOf:source) == Data("photo bytes".utf8))
    try await store.close()
}
@Test func backupDetectsWrittenFileCorruptionAndNeverOverwritesPublishedPackage() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer{try? FileManager.default.removeItem(at:root)}
    let id=UUID(),destination=root.appendingPathComponent("backups"),media=try LocalMediaFiles(root:root.appendingPathComponent("media-source"))
    let corrupting=LocalBackupPackages(root:destination,beforeWrite:{path in
        if path == "manifest.json" {try Data("corrupt".utf8).write(to:destination.appendingPathComponent(".partial-"+id.uuidString+"/data/trips.json"))}
    })
    await #expect(throws:BackupContractError.invalidManifest) {try await corrupting.prepare(source:BackupSource([]),media:media,contentReferences:[],id:id)}
    #expect(try FileManager.default.contentsOfDirectory(atPath:destination.path).isEmpty)
    let exporter=LocalBackupPackages(root:destination)
    let package=try await exporter.prepare(source:BackupSource([]),media:media,contentReferences:[],id:id)
    let before=try Data(contentsOf:package.directory.appendingPathComponent("manifest.json"))
    await #expect(throws:BackupPackageError.self) {try await exporter.prepare(source:BackupSource([]),media:media,contentReferences:[],id:id)}
    #expect(try Data(contentsOf:package.directory.appendingPathComponent("manifest.json")) == before)
    let denied=LocalBackupPackages(root:destination,beforeWrite:{_ in throw CocoaError(.fileWriteNoPermission)})
    await #expect(throws:CocoaError.self) {try await denied.prepare(source:BackupSource([]),media:media,contentReferences:[])}
    #expect(try FileManager.default.contentsOfDirectory(atPath:destination.path) == [id.uuidString+".kstbackup"])
}

private actor UnreadyBackupSource:BackupSnapshotSource {
    var calls=0
    let failAt:Int
    init(failAt:Int) {self.failAt=failAt}
    func captureForBackup() throws -> [StoredSnapshot] {calls+=1;if calls==failAt {throw BackupCaptureError.unsavedChanges};return []}
}
@Test func backupReadinessFailureBeforeOrDuringExportLeavesNoCompletion() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer{try? FileManager.default.removeItem(at:root)}
    let destination=root.appendingPathComponent("backups"),media=try LocalMediaFiles(root:root.appendingPathComponent("media-source"))
    let exporter=LocalBackupPackages(root:destination)
    for phase in [1,2] {
        await #expect(throws:BackupCaptureError.unsavedChanges) {try await exporter.prepare(source:UnreadyBackupSource(failAt:phase),media:media,contentReferences:[])}
        #expect(try FileManager.default.contentsOfDirectory(atPath:destination.path).isEmpty)
    }
}

private actor HoldingBackupSource:BackupSnapshotSource {
    private var continuation:CheckedContinuation<Void,Never>?
    private(set) var entered=false
    func captureForBackup() async -> [StoredSnapshot] {
        if !entered {await withCheckedContinuation {continuation=$0;entered=true}}
        return []
    }
    func release() {continuation?.resume();continuation=nil}
}
@Test func backupConcurrentPrepareCannotCleanActiveWork() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer{try? FileManager.default.removeItem(at:root)}
    let exporter=LocalBackupPackages(root:root.appendingPathComponent("backups")),source=HoldingBackupSource(),media=try LocalMediaFiles(root:root.appendingPathComponent("media-source"))
    let first=Task {try await exporter.prepare(source:source,media:media,contentReferences:[])}
    while !(await source.entered) {await Task.yield()}
    await #expect(throws:BackupPackageError.self) {try await exporter.prepare(source:BackupSource([]),media:media,contentReferences:[])}
    await #expect(throws:BackupPackageError.self) {try await exporter.recoverInterrupted()}
    await source.release()
    let result=try await first.value
    #expect(FileManager.default.fileExists(atPath:result.directory.appendingPathComponent("manifest.json").path))
}
