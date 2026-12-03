import Foundation
import Darwin
import CryptoKit
import TravelCore

public struct PrivateRestorePreview:Sendable {
    public let impact:RestorePreview
    let package:ValidatedBackupPackage
    let epoch:UUID
}
public struct PrivateRestoreReceipt:Sendable {
    public let recoveryDirectory:URL
    public let contentReferences:[BackupManifest.ContentReference]
}

/// Each feature holds a generation-bound client; late results cannot write into a restored store.
public struct RestoreStoreClient:SnapshotStore,BackupSnapshotSource,StorageReadinessChecking,MediaFiles,Sendable {
    let owner:LocalRestoreStore
    let epoch:UUID
    public func read(_ key:SnapshotKey) async throws -> StoredSnapshot? {try await owner.read(key,epoch:epoch)}
    public func commit(operationID:UUID,changes:[SnapshotMutation]) async throws -> CommitReceipt {try await owner.commit(operationID:operationID,changes:changes,epoch:epoch)}
    public func captureForBackup() async throws -> [StoredSnapshot] {try await owner.capture(epoch:epoch)}
    public func checkReadiness() async throws -> StorageReadiness {try await owner.readiness(epoch:epoch)}
    public func prepare(source:URL,request:MediaPreparationRequest) async throws -> PreparedMedia {try await owner.prepare(source:source,request:request,epoch:epoch)}
    public func read(_ reference:MediaReference) async throws -> Data {try await owner.photo(reference,epoch:epoch)}
    public func validate(_ reference:MediaReference) async throws {_ = try await read(reference)}
    public func preparePlanPhoto(source:URL,request:MediaPreparationRequest) async throws -> PreparedMedia {try await owner.preparePlanPhoto(source:source,request:request,epoch:epoch)}
    public func removeUnreferencedPlanPhotos() async throws {try await owner.removePlanPhotos(epoch:epoch)}
    public func recoverPending() async throws -> MediaRecovery {try await owner.recoverMedia(epoch:epoch)}
}
private struct RestoreCapturedSource:BackupSnapshotSource {
    let records:[StoredSnapshot]
    func captureForBackup() -> [StoredSnapshot] {records}
}

public enum RestorePhase:Sendable {case generationReady,willPublish,didPublish}
public actor LocalRestoreStore {
    private struct Pointer:Codable {let generation:UUID?}
    private struct Journal:Codable {
        let previous:UUID?
        let next:UUID
        let expectedHash:String
    }
    private let checkpoint:@Sendable (RestorePhase) async throws -> Void
    private var needsRecovery=false
    private let root:URL
    private var generation:UUID?
    private var epoch=UUID()
    private var storage:CoreDataSnapshotStore
    private var media:LocalMediaFiles
    private var exclusive=false
    private var operations=0
    private var closed=false
    public init(root:URL,checkpoint:@escaping @Sendable (RestorePhase) async throws -> Void={_ in}) throws {
        guard root.isFileURL else {throw RestoreError.invalidGeneration}
        self.checkpoint=checkpoint
        self.root=root.standardizedFileURL
        try Self.privateDirectory(self.root)
        let pointer=self.root.appendingPathComponent("restore-active.json")
        if FileManager.default.fileExists(atPath:pointer.path) {
            try Self.regular(pointer)
            generation=try JSONDecoder().decode(Pointer.self,from:Data(contentsOf:pointer)).generation
        }
        let journal=self.root.appendingPathComponent("restore-journal.json")
        if FileManager.default.fileExists(atPath:journal.path) {
            try Self.regular(journal)
            generation=try JSONDecoder().decode(Journal.self,from:Data(contentsOf:journal)).previous
            needsRecovery=true
        }
        let active=Self.directory(self.root,generation)
        let recovering=needsRecovery
        if generation != nil || recovering || FileManager.default.fileExists(atPath:pointer.path) {
            try Self.safeDirectory(active)
            guard FileManager.default.fileExists(atPath:active.appendingPathComponent("native-v1.sqlite").path) else {throw RestoreError.invalidGeneration}
        }
        storage=try CoreDataSnapshotStore(url:active.appendingPathComponent("native-v1.sqlite"),readOnly:false,completeProtection:generation != nil)
        media=try LocalMediaFiles(root:active)
    }
    public func client() -> RestoreStoreClient {RestoreStoreClient(owner:self,epoch:epoch)}
    private func begin(_ token:UUID) throws {
        try Task.checkCancellation()
        guard !closed else {throw StorageError.closed}
        guard !needsRecovery else {throw RestoreError.recoveryRequired}
        guard token==epoch else {throw RestoreError.staleGeneration}
        guard !exclusive else {throw RestoreError.busy}
        operations+=1
    }
    fileprivate func read(_ key:SnapshotKey,epoch:UUID) async throws -> StoredSnapshot? {try begin(epoch);defer{operations-=1};return try await storage.read(key)}
    fileprivate func commit(operationID:UUID,changes:[SnapshotMutation],epoch:UUID) async throws -> CommitReceipt {try begin(epoch);defer{operations-=1};return try await storage.commit(operationID:operationID,changes:changes)}
    fileprivate func capture(epoch:UUID) async throws -> [StoredSnapshot] {try begin(epoch);defer{operations-=1};return try await storage.captureForBackup()}
    fileprivate func readiness(epoch:UUID) async throws -> StorageReadiness {try begin(epoch);defer{operations-=1};return try await storage.checkReadiness()}
    fileprivate func prepare(source:URL,request:MediaPreparationRequest,epoch:UUID) async throws -> PreparedMedia {try begin(epoch);defer{operations-=1};return try await media.prepare(source:source,request:request)}
    fileprivate func photo(_ reference:MediaReference,epoch:UUID) async throws -> Data {try begin(epoch);defer{operations-=1};return try await media.read(reference)}
    fileprivate func recoverMedia(epoch:UUID) async throws -> MediaRecovery {try begin(epoch);defer{operations-=1};return try await media.recoverPending()}

    fileprivate func preparePlanPhoto(source:URL,request:MediaPreparationRequest,epoch:UUID) async throws -> PreparedMedia {
        try begin(epoch);defer {operations-=1}
        return try await media.preparePlanPhoto(source:source,request:request)
    }
    fileprivate func removePlanPhotos(epoch:UUID) async throws {
        try begin(epoch);operations-=1
        guard operations == 0 else {throw RestoreError.busy}
        exclusive=true;defer {exclusive=false}
        let snapshot:BackupSnapshot
        do {snapshot=try BackupSnapshot(records:await storage.captureForBackup())}
        catch BackupCaptureError.photoProcessing {return} // A pending diary import may still claim a file; defer cleanup.
        let references=Set(try BackupPayload(snapshot:snapshot).media.map(\.relativePath))
        try await media.recoverPlanCandidates(referenced:references)
        let id=UUID(uuidString:"00000000-0000-0000-0000-000000000004")!
        let repository=PlanningRepository(storage:storage,id:id)
        guard let saved=try await repository.load(),!saved.checkpoint.pendingPhotoRemoval.isEmpty else {return}
        for reference in saved.checkpoint.pendingPhotoRemoval where !references.contains(reference.relativePath) {
            try Task.checkCancellation()
            try await media.removeOwnedFile(reference)
        }
        let book=saved.checkpoint
        let cleaned=try PlanBook(plans:book.plans,draftIDs:book.draftIDs,trashedPlans:book.trashedPlans,representativePhotos:book.representativePhotos,lastSequence:book.lastSequence)
        _ = try await repository.commit(book:cleaned,revision:saved.revision,operationID:UUID(),draft:nil)
    }

    public func preview(_ input:URL) async throws -> PrivateRestorePreview {
        try begin(epoch);defer{operations-=1}
        let package=try await LocalBackupValidator(root:root.appendingPathComponent("RestoreInputs")).validate(input)
        let current=try BackupSnapshot(records:await storage.captureForBackup())
        return PrivateRestorePreview(impact:try RestorePreview(current:current,incoming:package.snapshot,contentReferences:package.manifest.contentReferences),package:package,epoch:epoch)
    }
    public func restore(_ preview:PrivateRestorePreview,confirmed:Bool,contentReferences:[BackupManifest.ContentReference]=[]) async throws -> PrivateRestoreReceipt {
        guard confirmed else {throw RestoreError.confirmationRequired}
        guard !closed else {throw StorageError.closed}
        guard !needsRecovery else {throw RestoreError.recoveryRequired}
        guard preview.epoch==epoch else {throw RestoreError.staleGeneration}
        guard !exclusive,operations==0 else {throw RestoreError.busy}
        exclusive=true;defer{exclusive=false}
        let oldDirectory=Self.directory(root,generation)
        var oldClosed=false,published=false
        var candidate:CoreDataSnapshotStore?
        do {
            let incoming=try await LocalBackupValidator(root:root.appendingPathComponent("RestoreChecks")).validate(preview.package.directory)
            defer {try? FileManager.default.removeItem(at:incoming.directory)}
            guard incoming.manifest==preview.package.manifest else {throw BackupCaptureError.dataChanged}
            let current=try BackupSnapshot(records:await storage.captureForBackup())
            try preview.impact.authorize(current:current,incoming:incoming.snapshot,confirmed:confirmed)
            let recovery=try await LocalRecoveryCopies(root:root.appendingPathComponent("RecoveryCopies")).preserve(source:RestoreCapturedSource(records:current.records),media:media,contentReferences:try restoredContentReferences() ?? contentReferences)
            let id=UUID(),directory=Self.directory(root,id)
            let journal=Journal(previous:generation,next:id,expectedHash:try Self.digest(incoming.snapshot))
            try Self.write(JSONEncoder().encode(journal),to:root.appendingPathComponent("restore-journal.json"))
            needsRecovery=true
            try Self.privateDirectory(directory)
            try Self.privateDirectory(directory.appendingPathComponent("media"))
            try Self.write(JSONEncoder().encode(incoming.manifest.contentReferences),to:directory.appendingPathComponent("content-references.json"))
            try Self.write(Data("pending".utf8),to:directory.appendingPathComponent("notifications-pending"))
            for reference in incoming.manifest.media {
                try Task.checkCancellation()
                let bytes=try Data(contentsOf:incoming.directory.appendingPathComponent(reference.relativePath))
                try Self.write(bytes,to:directory.appendingPathComponent(reference.relativePath))
            }
            let next=try CoreDataSnapshotStore(url:directory.appendingPathComponent("native-v1.sqlite"),readOnly:false,completeProtection:true);candidate=next
            try await next.installValidatedSnapshot(incoming.snapshot)
            try incoming.snapshot.requireUnchanged(await next.captureForBackup())
            let nextMedia=try LocalMediaFiles(root:directory)
            for reference in incoming.manifest.media {try await nextMedia.validate(reference)}
            try Self.protectTree(directory)
            try await checkpoint(.generationReady)
            try Task.checkCancellation()
            try await checkpoint(.willPublish)
            try Task.checkCancellation()
            try await storage.close();oldClosed=true
            try Self.publish(JSONEncoder().encode(Pointer(generation:id)),to:root.appendingPathComponent("restore-active.json"))
            published=true
            // Atomic pointer publication is the commit point. Do not treat later cancellation as rollback.
            storage=next;media=nextMedia;generation=id;epoch=UUID();candidate=nil
            try await checkpoint(.didPublish)
            try FileManager.default.removeItem(at:root.appendingPathComponent("restore-journal.json"))
            needsRecovery=false
            return PrivateRestoreReceipt(recoveryDirectory:recovery.directory,contentReferences:incoming.manifest.contentReferences)
        } catch {
            if let candidate {try? await candidate.close()}
            if oldClosed && !published {storage=try CoreDataSnapshotStore(url:oldDirectory.appendingPathComponent("native-v1.sqlite"),readOnly:false,completeProtection:generation != nil)}
            throw error
        }
    }
    public func recoverInterrupted() async throws {
        guard !exclusive,operations==0 else {throw RestoreError.busy}
        guard needsRecovery else {return}
        exclusive=true;defer{exclusive=false}
        let journalURL=root.appendingPathComponent("restore-journal.json")
        try Self.regular(journalURL)
        let journal=try JSONDecoder().decode(Journal.self,from:Data(contentsOf:journalURL))
        let pointerURL=root.appendingPathComponent("restore-active.json")
        let pointed:UUID?
        if FileManager.default.fileExists(atPath:pointerURL.path) {
            try Self.regular(pointerURL)
            pointed=try JSONDecoder().decode(Pointer.self,from:Data(contentsOf:pointerURL)).generation
        } else {pointed=nil}
        guard pointed==journal.next || pointed==journal.previous else {throw RestoreError.invalidGeneration}
        var chosen=journal.previous
        if pointed==journal.next {
            let directory=Self.directory(root,journal.next)
            var next:CoreDataSnapshotStore?
            do {
                try Self.safeDirectory(directory)
                guard FileManager.default.fileExists(atPath:directory.appendingPathComponent("native-v1.sqlite").path) else {throw RestoreError.invalidGeneration}
                let opened=try CoreDataSnapshotStore(url:directory.appendingPathComponent("native-v1.sqlite"),readOnly:false,completeProtection:true);next=opened
                let snapshot=try BackupSnapshot(records:await opened.captureForBackup())
                let payload=try BackupPayload(snapshot:snapshot)
                _ = try BackupValidation.validate(files:payload.files,media:payload.media)
                guard try Self.digest(snapshot)==journal.expectedHash else {throw RestoreError.invalidGeneration}
                let photos=try LocalMediaFiles(root:directory)
                for reference in payload.media {try await photos.validate(reference)}
                try await opened.close();next=nil
                chosen=journal.next
            } catch {
                if let next {try? await next.close()}
                // Locked/protected files cannot be interpreted as corruption or trigger a rollback.
                if error is CancellationError || Self.accessDenied(error) {throw RestoreError.recoveryRequired}
            }
        }
        let selected=Self.directory(root,chosen)
        guard FileManager.default.fileExists(atPath:selected.appendingPathComponent("native-v1.sqlite").path) else {throw RestoreError.recoveryRequired}
        let opened=try CoreDataSnapshotStore(url:selected.appendingPathComponent("native-v1.sqlite"),readOnly:false,completeProtection:chosen != nil)
        do {
            let snapshot=try BackupSnapshot(records:await opened.captureForBackup()),payload=try BackupPayload(snapshot:snapshot)
            _ = try BackupValidation.validate(files:payload.files,media:payload.media)
            let photos=try LocalMediaFiles(root:selected)
            for reference in payload.media {try await photos.validate(reference)}
            try await storage.close()
            try Self.publish(JSONEncoder().encode(Pointer(generation:chosen)),to:pointerURL)
            storage=opened;media=photos;generation=chosen;epoch=UUID();closed=false
            try FileManager.default.removeItem(at:journalURL)
            needsRecovery=false
        } catch {try? await opened.close();throw error}
    }
    // Startup only, before feature clients are handed out. Recovery copies and generations are never cleaned here.
    public func cleanInterruptedStaging() throws {
        guard !exclusive,operations==0,!needsRecovery else {throw RestoreError.busy}
        epoch=UUID()
        for relative in ["RestoreInputs","RestoreChecks","RecoveryCopies/preparation"] {
            let directory=root.appendingPathComponent(relative)
            guard FileManager.default.fileExists(atPath:directory.path) else {continue}
            try Self.safeDirectory(directory)
            for file in try FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:nil) {
                let name=file.lastPathComponent
                let disposable=["validated-",".partial-validation-",".partial-"].contains {prefix in
                    name.hasPrefix(prefix) && UUID(uuidString:String(name.dropFirst(prefix.count))) != nil
                } || (relative=="RecoveryCopies/preparation" && name.hasSuffix(".kstbackup") && UUID(uuidString:String(name.dropLast(10))) != nil)
                if disposable {try FileManager.default.removeItem(at:file)}
            }
        }
    }
    public func restoredContentReferences() throws -> [BackupManifest.ContentReference]? {
        guard !needsRecovery else {throw RestoreError.recoveryRequired}
        guard generation != nil else {return nil}
        let file=Self.directory(root,generation).appendingPathComponent("content-references.json")
        let values=try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard values.isRegularFile==true,values.isSymbolicLink != true,(values.fileSize ?? Int.max)<=2*1024*1024 else {throw RestoreError.invalidGeneration}
        return try JSONDecoder().decode([BackupManifest.ContentReference].self,from:Data(contentsOf:file))
    }
    public func notificationReconciliationPending() -> Bool {
        FileManager.default.fileExists(atPath:Self.directory(root,generation).appendingPathComponent("notifications-pending").path)
    }
    // Marker belongs to the selected generation. Failure preserves the restored records and retries on startup.
    public func reconcileRestoredNotifications(service:any NotificationService,now:Instant,locale:String) async throws -> NotificationReconciliation? {
        guard !closed,!needsRecovery else {throw RestoreError.recoveryRequired}
        guard !exclusive,operations==0 else {throw RestoreError.busy}
        guard notificationReconciliationPending() else {return nil}
        exclusive=true;defer{exclusive=false}
        let catalog=try await TripCatalogRepository(travel:TravelRepository(storage:storage)).load(id:UUID(uuidString:"00000000-0000-0000-0000-000000000003")!)
        let plans=try await PlanningRepository(storage:storage,id:UUID(uuidString:"00000000-0000-0000-0000-000000000004")!).load()
        let settings=try await NotificationSettingsRepository(storage:storage).load()
        let schedule=try NotificationSchedule.build(catalog:catalog?.checkpoint ?? TripCatalog(),plans:plans?.checkpoint ?? PlanBook(),settings:settings?.checkpoint ?? NotificationSettings(),now:now,revision:max(1,max(catalog?.revision ?? 0,plans?.revision ?? 0)))
        let result=try await NotificationReconciler(service:service).apply(schedule,locale:locale)
        try FileManager.default.removeItem(at:Self.directory(root,generation).appendingPathComponent("notifications-pending"))
        return result
    }
    private static func accessDenied(_ error:any Error) -> Bool {
        let value=error as NSError
        if value.domain==NSPOSIXErrorDomain && [Int(EACCES),Int(EPERM)].contains(value.code) {return true}
        if value.domain==NSCocoaErrorDomain && [257,513].contains(value.code) {return true}
        if let underlying=value.userInfo[NSUnderlyingErrorKey] as? NSError {return accessDenied(underlying)}
        return false
    }
    private static func digest(_ snapshot:BackupSnapshot) throws -> String {
        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        return SHA256.hash(data:try encoder.encode(snapshot.records)).map{String(format:"%02x",$0)}.joined()
    }
    public func close() async throws {
        guard !exclusive,operations==0 else {throw RestoreError.busy}
        exclusive=true;defer{exclusive=false}
        try await storage.close();closed=true
    }
    private static func directory(_ root:URL,_ generation:UUID?) -> URL {
        guard let generation else {return root}
        return root.appendingPathComponent("RestoreGenerations").appendingPathComponent(generation.uuidString)
    }
    private static func regular(_ url:URL) throws {
        let value=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard value.isRegularFile==true,value.isSymbolicLink != true,(value.fileSize ?? Int.max)<4096 else {throw RestoreError.invalidGeneration}
    }
    private static func safeDirectory(_ url:URL) throws {
        let value=try url.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])
        guard value.isDirectory==true,value.isSymbolicLink != true else {throw RestoreError.invalidGeneration}
    }
    private static func privateDirectory(_ url:URL) throws {
        if FileManager.default.fileExists(atPath:url.path) {try safeDirectory(url)}
        var attrs:[FileAttributeKey:Any]=[.posixPermissions:0o700]
        #if os(iOS)
        attrs[.protectionKey]=FileProtectionType.complete
        #endif
        try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true,attributes:attrs)
        try FileManager.default.setAttributes(attrs,ofItemAtPath:url.path)
        var target=url,values=URLResourceValues();values.isExcludedFromBackup=true;try target.setResourceValues(values)
    }
    private static func write(_ bytes:Data,to url:URL) throws {
        var options:Data.WritingOptions=[.atomic]
        #if os(iOS)
        options.insert(.completeFileProtection)
        #endif
        try bytes.write(to:url,options:options)
        try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path)
        let handle=try FileHandle(forWritingTo:url);defer{try? handle.close()};try handle.synchronize()
    }
    // All fallible file preparation precedes rename, so a published pointer is never reported as pre-commit failure.
    private static func publish(_ bytes:Data,to url:URL) throws {
        let temp=url.deletingLastPathComponent().appendingPathComponent(".restore-pointer-"+UUID().uuidString)
        defer {if FileManager.default.fileExists(atPath:temp.path) {try? FileManager.default.removeItem(at:temp)}}
        try write(bytes,to:temp)
        guard rename(temp.path,url.path)==0 else {throw RestoreError.invalidGeneration}
    }
    private static func protectTree(_ root:URL) throws {
        for url in try FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:[.isDirectoryKey]) {
            if try url.resourceValues(forKeys:[.isDirectoryKey]).isDirectory==true {try privateDirectory(url);try protectTree(url)}
            else {
                var attrs:[FileAttributeKey:Any]=[.posixPermissions:0o600]
                #if os(iOS)
                attrs[.protectionKey]=FileProtectionType.complete
                #endif
                try FileManager.default.setAttributes(attrs,ofItemAtPath:url.path)
            }
        }
    }
}
