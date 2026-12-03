import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

private actor RestoreSource: BackupSnapshotSource {
    let records:[StoredSnapshot]
    init(_ records:[StoredSnapshot]) {self.records=records}
    func captureForBackup() -> [StoredSnapshot] {records}
}
private func restoreRecord(_ name:String) throws -> StoredSnapshot {
    let trip=try Trip.newKorean(id:UUID(),name:name,start:LocalDate("2026-11-05"),end:LocalDate("2026-11-06"),makeDayID:{UUID()})
    return StoredSnapshot(key:SnapshotKey(scope:.travel,id:UUID(uuidString:"00000000-0000-0000-0000-000000000003")!),revision:7,payload:try JSONEncoder().encode(TravelCheckpoint(graph:JSONEncoder().encode(TripCatalog().adding(trip)))))
}
@Test func recoveryCopyIsVerifiedAndEarlierCopiesSurviveRetry() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let records=try [restoreRecord("Original")]
    let media=try LocalMediaFiles(root:root.appendingPathComponent("source"))
    let copies=LocalRecoveryCopies(root:root.appendingPathComponent("copies"))
    let first=try await copies.preserve(source:RestoreSource(records),media:media,contentReferences:[])
    let second=try await copies.preserve(source:RestoreSource(records),media:media,contentReferences:[])
    #expect(first.directory != second.directory)
    #expect(first.snapshot.records==records)
    #expect(FileManager.default.fileExists(atPath:first.directory.path))
    #expect(FileManager.default.fileExists(atPath:second.directory.path))
    let invalid=StoredSnapshot(key:SnapshotKey(scope:.travel,id:UUID()),revision:1,payload:Data())
    await #expect(throws:(any Error).self) {try await copies.preserve(source:RestoreSource([invalid]),media:media,contentReferences:[])}
    #expect(FileManager.default.fileExists(atPath:first.directory.path))
    let cancelled=Task {
        withUnsafeCurrentTask {$0?.cancel()}
        return try await copies.preserve(source:RestoreSource(records),media:media,contentReferences:[])
    }
    await #expect(throws:CancellationError.self) {try await cancelled.value}
    #expect(FileManager.default.fileExists(atPath:second.directory.path))
}

@Test func restoreSwitchesWholeStorePreservesRevisionsAndFencesOldWriters() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let store=try LocalRestoreStore(root:root.appendingPathComponent("app"))
    let old=await store.client(),original=try restoreRecord("Old"),incoming=try restoreRecord("New")
    _ = try await old.commit(operationID:UUID(),changes:[SnapshotMutation(key:original.key,expectedRevision:0,payload:original.payload)])
    let media=try LocalMediaFiles(root:root.appendingPathComponent("input-media"))
    let input=try await LocalBackupPackages(root:root.appendingPathComponent("export")).prepare(source:RestoreSource([incoming]),media:media,contentReferences:[])
    let preview=try await store.preview(input.directory)
    await #expect(throws:RestoreError.confirmationRequired) {try await store.restore(preview,confirmed:false)}
    #expect(try await old.read(original.key)?.payload==original.payload)
    let result=try await store.restore(preview,confirmed:true)
    let current=await store.client()
    #expect(try await current.captureForBackup()==[incoming])
    await #expect(throws:RestoreError.staleGeneration) {try await old.commit(operationID:UUID(),changes:[SnapshotMutation(key:incoming.key,expectedRevision:7,payload:original.payload)])}
    #expect(FileManager.default.fileExists(atPath:result.recoveryDirectory.path))
    try await store.close()
    let reopened=try LocalRestoreStore(root:root.appendingPathComponent("app"))
    #expect(try await reopened.client().captureForBackup()==[incoming])
    try await reopened.close()
}

@Test func restoreRejectsChangedPreviewAndKeepsCurrentData() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let store=try LocalRestoreStore(root:root.appendingPathComponent("app")),old=try restoreRecord("Old"),new=try restoreRecord("New")
    let client=await store.client()
    _ = try await client.commit(operationID:UUID(),changes:[SnapshotMutation(key:old.key,expectedRevision:0,payload:old.payload)])
    let media=try LocalMediaFiles(root:root.appendingPathComponent("source"))
    let input=try await LocalBackupPackages(root:root.appendingPathComponent("export")).prepare(source:RestoreSource([new]),media:media,contentReferences:[])
    let preview=try await store.preview(input.directory)
    let edited=try restoreRecord("Edited after preview")
    _ = try await client.commit(operationID:UUID(),changes:[SnapshotMutation(key:old.key,expectedRevision:1,payload:edited.payload)])
    await #expect(throws:BackupCaptureError.dataChanged) {try await store.restore(preview,confirmed:true)}
    #expect(try await client.read(old.key)?.payload==edited.payload)
    #expect(!FileManager.default.fileExists(atPath:root.appendingPathComponent("app/restore-active.json").path))
    try await store.close()
}

private enum RestoreInjected:Error {case interrupted}
@Test func restoreInterruptionBeforeAndAfterPublicationRecoversOneWholeGeneration() async throws {
    for phase in [RestorePhase.generationReady,RestorePhase.willPublish,RestorePhase.didPublish] {
        let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
        let app=root.appendingPathComponent("app")
        let store=try LocalRestoreStore(root:app,checkpoint:{if $0==phase {throw RestoreInjected.interrupted}})
        let old=try restoreRecord("Old"),new=try restoreRecord("New"),client=await store.client()
        _ = try await client.commit(operationID:UUID(),changes:[SnapshotMutation(key:old.key,expectedRevision:0,payload:old.payload)])
        let media=try LocalMediaFiles(root:root.appendingPathComponent("source"))
        let input=try await LocalBackupPackages(root:root.appendingPathComponent("export")).prepare(source:RestoreSource([new]),media:media,contentReferences:[])
        let preview=try await store.preview(input.directory)
        await #expect(throws:RestoreInjected.self) {try await store.restore(preview,confirmed:true)}
        try await store.close()
        let reopened=try LocalRestoreStore(root:app)
        try await reopened.recoverInterrupted()
        let result=try await reopened.client().captureForBackup()
        #expect(result.count==1)
        #expect(result[0].payload==(phase == .didPublish ? new.payload:old.payload))
        try await reopened.recoverInterrupted()
        #expect(try await reopened.client().captureForBackup()==result)
        try await reopened.close()
    }
}

@Test func interruptedInvalidNewGenerationFallsBackAndRecoveryCopyCanBeRestored() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let app=root.appendingPathComponent("app"),old=try restoreRecord("Old"),new=try restoreRecord("New")
    let store=try LocalRestoreStore(root:app,checkpoint:{if $0 == .didPublish {throw RestoreInjected.interrupted}})
    let client=await store.client()
    let original=try await client.commit(operationID:UUID(),changes:[SnapshotMutation(key:old.key,expectedRevision:0,payload:old.payload)]).snapshots
    let media=try LocalMediaFiles(root:root.appendingPathComponent("source"))
    let input=try await LocalBackupPackages(root:root.appendingPathComponent("export")).prepare(source:RestoreSource([new]),media:media,contentReferences:[])
    let preview=try await store.preview(input.directory)
    await #expect(throws:RestoreInjected.self) {try await store.restore(preview,confirmed:true)}
    try await store.close()
    struct Pointer:Decodable {let generation:UUID}
    let pointer=try JSONDecoder().decode(Pointer.self,from:Data(contentsOf:app.appendingPathComponent("restore-active.json")))
    let corrupt=try CoreDataSnapshotStore(url:app.appendingPathComponent("RestoreGenerations/"+pointer.generation.uuidString+"/native-v1.sqlite"))
    _ = try await corrupt.commit(operationID:UUID(),changes:[SnapshotMutation(key:new.key,expectedRevision:7,payload:old.payload)])
    try await corrupt.close()
    let reopened=try LocalRestoreStore(root:app);try await reopened.recoverInterrupted()
    #expect(try await reopened.client().captureForBackup()==original)
    let next=try await reopened.preview(input.directory)
    let receipt=try await reopened.restore(next,confirmed:true)
    let back=try await reopened.preview(receipt.recoveryDirectory)
    _ = try await reopened.restore(back,confirmed:true)
    #expect(try await reopened.client().captureForBackup()==original)
    #expect(FileManager.default.fileExists(atPath:receipt.recoveryDirectory.path))
    try await reopened.close()
}

@Test func interruptedRestoreNeverCreatesMissingOriginalDatabase() throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    try Data("{\"next\":\"\(UUID().uuidString)\",\"expectedHash\":\"unused\"}".utf8).write(to:root.appendingPathComponent("restore-journal.json"))
    #expect(throws:(any Error).self) {try LocalRestoreStore(root:root)}
    #expect(!FileManager.default.fileExists(atPath:root.appendingPathComponent("native-v1.sqlite").path))
}

@Test func restoreRoundtripPreservesEveryStoredBytePhotosAndDeletedRelationships() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let source=try CoreDataSnapshotStore(url:root.appendingPathComponent("source.sqlite"))
    let media=try LocalMediaFiles(root:root.appendingPathComponent("source-media"))
    let trip=try Trip.newKorean(id:UUID(),name:"多言語 여행",start:LocalDate("2026-11-05"),end:LocalDate("2026-11-06"),makeDayID:{UUID()})
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:7,input:PlanInput(kindID:"cafe",date:trip.startDate,time:nil,storeName:"가게",address:"private",activity:"visit",memo:"memo"),trip:trip)
    let file=root.appendingPathComponent("photo"),bytes=Data("synthetic private photograph".utf8);try bytes.write(to:file)
    let photo=try await media.prepare(source:file,request:MediaPreparationRequest(tripID:trip.id,draftID:UUID(),revision:0,token:UUID(),mediaType:"image/jpeg")).reference
    let day=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:"独立 하루",photos:[photo]).rotatingPhoto(at:0)
    let visit=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,plan:plan,text:"삭제 후 보존",photos:[photo])
    func row(_ n:Int,_ object:some Encodable)throws->StoredSnapshot {
        StoredSnapshot(key:SnapshotKey(scope:.travel,id:UUID(uuidString:String(format:"00000000-0000-0000-0000-%012d",n))!),revision:3,payload:try JSONEncoder().encode(TravelCheckpoint(graph:JSONEncoder().encode(object))))
    }
    try await source.installValidatedSnapshot(BackupSnapshot(records:[row(3,TripCatalog().adding(trip)),row(4,PlanBook()),row(5,DiaryBook(records:[visit,day],deletedPlans:[DeletedPlanSource(plan:plan,kindLabel:"Cafe",locale:"en")])),row(6,NotificationSettings(visitsEnabled:true))]))
    let engine=LearningEngine(store:LearningRepository(storage:source),id:UUID(uuidString:"00000000-0000-0000-0000-000000000001")!,now:{try Instant(Date(timeIntervalSince1970:1793800000))},makeID:{UUID()})
    _ = try await engine.restore()
    let started=try await engine.start(eligibleIDs:["a","b"],locale:"ja")
    let revealed=try await engine.reveal(token:#require(started.token))
    _ = try await engine.rate(.know,token:#require(revealed.token))
    let history=QuizHistory(store:QuizRepository(storage:source),id:UUID(uuidString:"00000000-0000-0000-0000-000000000002")!)
    _ = try await history.restore()
    var run=try QuizRun(id:UUID(),locale:"ja",items:[QuizItem(id:"q",prompt:"Question",hint:"Hint",explanation:"Answer",answer:"a",options:["a","b"])],choiceCount:2)
    try run.pick("a",questionID:"q");_ = try await history.save(run,at:Instant(Date(timeIntervalSince1970:1793800000)))
    let diaryEngine=DiaryEngine(store:DiaryRepository(storage:source,id:UUID(uuidString:"00000000-0000-0000-0000-000000000005")!),makeID:{UUID()})
    try await diaryEngine.restore()
    let editor=try await diaryEngine.openSaved(id:day.id)
    _ = try await diaryEngine.checkpoint(editor)
    let before=try await source.captureForBackup()
    let refs=[BackupManifest.ContentReference(id:"not-installed",version:4)]
    let package=try await LocalBackupPackages(root:root.appendingPathComponent("export")).prepare(source:source,media:media,contentReferences:refs)
    try await source.close()
    let app=root.appendingPathComponent("destination"),store=try LocalRestoreStore(root:app)
    let preview=try await store.preview(package.directory)
    #expect(preview.impact.incoming.draftCount==1 && !preview.impact.contentAssetsIncluded)
    _ = try await store.restore(preview,confirmed:true)
    try await store.close()
    let reopened=try LocalRestoreStore(root:app),client=await reopened.client()
    #expect(try await client.captureForBackup()==before)
    #expect(try await client.read(photo)==bytes)
    #expect(try await media.read(photo)==bytes)
    let again=try await LocalBackupPackages(root:root.appendingPathComponent("roundtrip")).prepare(source:client,media:client,contentReferences:refs)
    let validated=try await LocalBackupValidator(root:root.appendingPathComponent("verify")).validate(again.directory)
    #expect(validated.snapshot.records==before)
    #expect(validated.manifest.contentReferences==refs)
    #expect(validated.manifest.media==package.manifest.media)
    try await reopened.close()
}

private actor RestoreNotifications:NotificationService {
    var permission:NotificationAuthorization = .authorized
    var values:[String:ScheduledTripNotification]=[:]
    var adds=0,failAt=2,permissionRequests=0
    func authorization() -> NotificationAuthorization {permission}
    func requestAuthorization() -> NotificationAuthorization {permissionRequests+=1;return permission}
    func pending() -> NotificationInventory {NotificationInventory(ids:Array(values.keys),requests:Array(values.values),foreignCount:0)}
    func add(_ request:ScheduledTripNotification,locale:String) throws {adds+=1;if adds==failAt {throw StorageError.closed};values[request.intent.requestID]=request}
    func remove(_ ids:[String]) {for id in ids {values.removeValue(forKey:id)}}
    func deny() {permission = .denied}
    func allow() {permission = .authorized}
}
@Test func restoredNotificationsRetryAfterRestartWithoutRestoringPermissionOrPastRequests() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let trip=try restoreRecord("Future"),settings=try NotificationSettings(eveningEnabled:true,eveningTime:LocalTime("20:00"))
    let row=StoredSnapshot(key:SnapshotKey(scope:.travel,id:NotificationSettingsRepository.id),revision:4,payload:try JSONEncoder().encode(TravelCheckpoint(graph:JSONEncoder().encode(settings))))
    let records=[trip,row],refs=[BackupManifest.ContentReference(id:"missing",version:3)]
    let media=try LocalMediaFiles(root:root.appendingPathComponent("media"))
    let input=try await LocalBackupPackages(root:root.appendingPathComponent("export")).prepare(source:RestoreSource(records),media:media,contentReferences:refs)
    let app=root.appendingPathComponent("app"),store=try LocalRestoreStore(root:app)
    _ = try await store.restore(store.preview(input.directory),confirmed:true)
    let service=RestoreNotifications(),before=try Instant(ISO8601DateFormatter().date(from:"2026-11-05T00:00:00Z")!)
    await #expect(throws:StorageError.closed) {try await store.reconcileRestoredNotifications(service:service,now:before,locale:"en")}
    #expect(await store.notificationReconciliationPending())
    #expect(try await store.client().captureForBackup()==records.sorted{$0.key.storageKey<$1.key.storageKey})
    try await store.close()
    let restarted=try LocalRestoreStore(root:app)
    #expect(try await restarted.restoredContentReferences()==refs)
    let result=try await restarted.reconcileRestoredNotifications(service:service,now:before,locale:"en")
    #expect(result?.scheduled==2)
    #expect(!(await restarted.notificationReconciliationPending()))
    #expect(await service.permissionRequests==0)
    let again=try await restarted.preview(input.directory)
    _ = try await restarted.restore(again,confirmed:true)
    await service.deny()
    #expect(try await restarted.reconcileRestoredNotifications(service:service,now:before,locale:"ja")?.scheduled==0)
    #expect(await service.pending().requests.isEmpty)
    #expect(await service.permissionRequests==0)
    let past=try await restarted.preview(input.directory)
    _ = try await restarted.restore(past,confirmed:true)
    await service.allow()
    let after=try Instant(ISO8601DateFormatter().date(from:"2026-11-07T00:00:00Z")!)
    #expect(try await restarted.reconcileRestoredNotifications(service:service,now:after,locale:"en")?.scheduled==0)
    #expect(await service.pending().requests.isEmpty)
    try await restarted.close()
}

@Test func recoveryCopyWriteFailureCannotPublishAndRetryPreservesOriginal() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let app=root.appendingPathComponent("app"),store=try LocalRestoreStore(root:app),original=try restoreRecord("Original")
    let client=await store.client()
    _ = try await client.commit(operationID:UUID(),changes:[SnapshotMutation(key:original.key,expectedRevision:0,payload:original.payload)])
    let input=try await LocalBackupPackages(root:root.appendingPathComponent("input")).prepare(source:RestoreSource([]),media:client,contentReferences:[])
    let preview=try await store.preview(input.directory)
    let blocked=app.appendingPathComponent("RecoveryCopies");try Data("test-only write obstruction".utf8).write(to:blocked)
    await #expect(throws:(any Error).self) {try await store.restore(preview,confirmed:true)}
    #expect(try await client.read(original.key)?.payload==original.payload)
    #expect(!FileManager.default.fileExists(atPath:app.appendingPathComponent("restore-active.json").path))
    try FileManager.default.removeItem(at:blocked)
    let receipt=try await store.restore(preview,confirmed:true)
    #expect(try await store.client().captureForBackup().isEmpty)
    let preserved=try await LocalBackupValidator(root:root.appendingPathComponent("verify")).validate(receipt.recoveryDirectory)
    #expect(preserved.snapshot.records.first?.payload==original.payload)
    try await store.close()
}

@Test func startupDiscardsOnlyDisposableRestoreStagingAndKeepsRecoveryCopies() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let store=try LocalRestoreStore(root:root)
    let input=try await LocalBackupPackages(root:root.appendingPathComponent("input")).prepare(source:RestoreSource([]),media:store.client(),contentReferences:[])
    let preview=try await store.preview(input.directory)
    let receipt=try await store.restore(preview,confirmed:true)
    try await store.close()
    let reopened=try LocalRestoreStore(root:root)
    try await reopened.cleanInterruptedStaging()
    #expect(try FileManager.default.contentsOfDirectory(atPath:root.appendingPathComponent("RestoreInputs").path).isEmpty)
    #expect(FileManager.default.fileExists(atPath:receipt.recoveryDirectory.path))
    #expect(FileManager.default.fileExists(atPath:input.directory.path))
    try await reopened.close()
}

@Test func protectedGenerationReopensWithoutChangingStoredSnapshots() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let record=try restoreRecord("Protected")
    let store=try CoreDataSnapshotStore(url:url,readOnly:false,completeProtection:true)
    try await store.installValidatedSnapshot(BackupSnapshot(records:[record]))
    try await store.close()
    let reopened=try CoreDataSnapshotStore(url:url,readOnly:false,completeProtection:true)
    #expect(try await reopened.captureForBackup()==[record])
    try await reopened.close()
}
