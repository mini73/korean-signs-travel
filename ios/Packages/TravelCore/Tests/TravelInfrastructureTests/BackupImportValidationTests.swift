import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

private actor EmptyBackupSource:BackupSnapshotSource {
    func captureForBackup() -> [StoredSnapshot] {[]}
}
@Test func isolatedBackupValidationPreservesSourceAndRejectsTampering() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let media=try LocalMediaFiles(root:root.appendingPathComponent("media-source"))
    let input=try await LocalBackupPackages(root:root.appendingPathComponent("exports")).prepare(source:EmptyBackupSource(),media:media,contentReferences:[])
    let original=try Data(contentsOf:input.directory.appendingPathComponent("manifest.json"))
    let validator=LocalBackupValidator(root:root.appendingPathComponent("isolated"))
    let result=try await validator.validate(input.directory)
    #expect(result.snapshot.records.isEmpty)
    #expect(result.directory != input.directory)
    #expect(try Data(contentsOf:input.directory.appendingPathComponent("manifest.json"))==original)
    let file=input.directory.appendingPathComponent("data/trips.json")
    try Data("corrupt".utf8).write(to:file)
    await #expect(throws:(any Error).self) {try await validator.validate(input.directory)}
    #expect(try Data(contentsOf:file)==Data("corrupt".utf8))
    #expect(try FileManager.default.contentsOfDirectory(atPath:root.appendingPathComponent("isolated").path).count==1)
}
@Test func isolatedBackupValidationRejectsLinksExtrasAndOversizedManifest() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let media=try LocalMediaFiles(root:root.appendingPathComponent("media-source"))
    let input=try await LocalBackupPackages(root:root.appendingPathComponent("exports")).prepare(source:EmptyBackupSource(),media:media,contentReferences:[])
    let validator=LocalBackupValidator(root:root.appendingPathComponent("isolated"))
    let extra=input.directory.appendingPathComponent("unexpected")
    try Data("keep".utf8).write(to:extra)
    await #expect(throws:(any Error).self) {try await validator.validate(input.directory)}
    try FileManager.default.removeItem(at:extra)
    let file=input.directory.appendingPathComponent("data/trips.json"),bytes=try Data(contentsOf:file)
    try FileManager.default.removeItem(at:file)
    try FileManager.default.createSymbolicLink(at:file,withDestinationURL:root.appendingPathComponent("outside"))
    await #expect(throws:(any Error).self) {try await validator.validate(input.directory)}
    try FileManager.default.removeItem(at:file);try bytes.write(to:file)
    try Data(repeating:32,count:Int(BackupValidation.manifestBytes)+1).write(to:input.directory.appendingPathComponent("manifest.json"))
    await #expect(throws:BackupValidationError.limitExceeded) {try await validator.validate(input.directory)}
    #expect(!FileManager.default.fileExists(atPath:root.appendingPathComponent("isolated").path))
}

private func editManifest(_ directory:URL,_ change:(inout [String:Any])->Void) throws {
    let url=directory.appendingPathComponent("manifest.json")
    var object=try JSONSerialization.jsonObject(with:Data(contentsOf:url)) as! [String:Any]
    change(&object);try JSONSerialization.data(withJSONObject:object).write(to:url)
}
@Test func isolatedBackupRejectsUnsupportedVersionsTraversalDuplicatesAndDeclaredLimits() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let media=try LocalMediaFiles(root:root.appendingPathComponent("source"))
    let package=try await LocalBackupPackages(root:root.appendingPathComponent("export")).prepare(source:EmptyBackupSource(),media:media,contentReferences:[])
    let validator=LocalBackupValidator(root:root.appendingPathComponent("isolation"))
    let manifestURL=package.directory.appendingPathComponent("manifest.json"),original=try Data(contentsOf:manifestURL)
    for version in [0,2] {
        try editManifest(package.directory) {$0["formatVersion"]=version}
        await #expect(throws:BackupContractError.unsupportedVersion) {try await validator.validate(package.directory)}
        try original.write(to:manifestURL)
    }
    for mutation in 0..<5 {
        try editManifest(package.directory) { object in
            var entries=object["dataFiles"] as! [[String:Any]]
            switch mutation {
            case 0:entries[0]["path"]="../outside"
            case 1:entries[1]=entries[0]
            case 2:entries[0]["schemaVersion"]=2
            case 3:entries[0]["byteCount"]=BackupValidation.dataBytes+1
            default:entries[0]["sha256"]=String(repeating:"0",count:64)
            }
            object["dataFiles"]=entries
        }
        await #expect(throws:(any Error).self) {try await validator.validate(package.directory)}
        try original.write(to:manifestURL)
    }
    _ = try await validator.validate(package.directory)
    #expect(try Data(contentsOf:manifestURL)==original)
}
@Test func isolatedBackupRejectsHardLinksAndDirectoriesAndKeepsDatabaseUntouched() async throws {
    let url=try temporaryStoreURL(),root=url.deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let store=try CoreDataSnapshotStore(url:url)
    let key=SnapshotKey(scope:.draft,id:UUID())
    _ = try await store.commit(operationID:UUID(),changes:[SnapshotMutation(key:key,expectedRevision:0,payload:Data("original user sentinel".utf8))])
    let baseline=try await store.captureForBackup()
    let media=try LocalMediaFiles(root:root.appendingPathComponent("source"))
    let package=try await LocalBackupPackages(root:root.appendingPathComponent("export")).prepare(source:EmptyBackupSource(),media:media,contentReferences:[])
    let validator=LocalBackupValidator(root:root.appendingPathComponent("isolation"))
    let file=package.directory.appendingPathComponent("data/trips.json"),original=try Data(contentsOf:file)
    let outside=root.appendingPathComponent("outside");try original.write(to:outside)
    try FileManager.default.removeItem(at:file);try FileManager.default.linkItem(at:outside,to:file)
    await #expect(throws:(any Error).self) {try await validator.validate(package.directory)}
    #expect(try Data(contentsOf:outside)==original)
    try FileManager.default.removeItem(at:file);try FileManager.default.createDirectory(at:file,withIntermediateDirectories:false)
    await #expect(throws:(any Error).self) {try await validator.validate(package.directory)}
    try FileManager.default.removeItem(at:file);try original.write(to:file)
    _ = try await validator.validate(package.directory)
    #expect(try await store.captureForBackup()==baseline)
    try await store.close()
}
@Test func isolatedBackupCancellationAndRecoveryPreserveSuccessfulPackages() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let media=try LocalMediaFiles(root:root.appendingPathComponent("source"))
    let package=try await LocalBackupPackages(root:root.appendingPathComponent("export")).prepare(source:EmptyBackupSource(),media:media,contentReferences:[])
    let isolation=root.appendingPathComponent("isolation"),validator=LocalBackupValidator(root:isolation)
    let valid=try await validator.validate(package.directory)
    let incomplete=isolation.appendingPathComponent(".partial-validation-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:incomplete,withIntermediateDirectories:false)
    try Data("partial".utf8).write(to:incomplete.appendingPathComponent("partial"))
    try await validator.recoverInterrupted()
    #expect(!FileManager.default.fileExists(atPath:incomplete.path))
    #expect(FileManager.default.fileExists(atPath:valid.directory.path))
    let cancelled=Task {
        withUnsafeCurrentTask {$0?.cancel()}
        return try await validator.validate(package.directory)
    }
    await #expect(throws:CancellationError.self) {try await cancelled.value}
    #expect(try FileManager.default.contentsOfDirectory(atPath:isolation.path).count==1)
    await #expect(throws:BackupValidationError.invalidPackage) {try await LocalBackupValidator(root:package.directory).validate(package.directory)}
    #expect(try FileManager.default.contentsOfDirectory(atPath:package.directory.path).count==3)
}

@Test func isolatedBackupChecksPhotoCountPerFileAndTotalDeclaredBytesBeforeReading() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let media=try LocalMediaFiles(root:root.appendingPathComponent("source"))
    let package=try await LocalBackupPackages(root:root.appendingPathComponent("export")).prepare(source:EmptyBackupSource(),media:media,contentReferences:[])
    let validator=LocalBackupValidator(root:root.appendingPathComponent("isolation"))
    for (count,bytes) in [(1,BackupValidation.photoBytes+1),(17,BackupValidation.photoBytes),(10_001,Int64(1))] {
        let names=(0..<count).map {_ in UUID().uuidString}
        try editManifest(package.directory) { object in
            object["media"]=names.map {["relativePath":"media/"+$0,"checksum":String(repeating:"a",count:64),"byteCount":bytes,"mediaType":"image/jpeg"] as [String:Any]}
        }
        if count<100 {for name in names {try Data().write(to:package.directory.appendingPathComponent("media/"+name))}}
        await #expect(throws:BackupValidationError.limitExceeded) {try await validator.validate(package.directory)}
        if count<100 {for name in names {try FileManager.default.removeItem(at:package.directory.appendingPathComponent("media/"+name))}}
    }
    #expect(!FileManager.default.fileExists(atPath:root.appendingPathComponent("isolation").path))
}

private actor RecordBackupSource:BackupSnapshotSource {
    let records:[StoredSnapshot]
    init(_ records:[StoredSnapshot]) {self.records=records}
    func captureForBackup() -> [StoredSnapshot] {records}
}
@Test func isolatedBackupChecksRealPhotoHashAndMissingPhotoWithoutAlteringOriginal() async throws {
    let root=try temporaryStoreURL().deletingLastPathComponent();defer {try? FileManager.default.removeItem(at:root)}
    let media=try LocalMediaFiles(root:root.appendingPathComponent("source"))
    let original=root.appendingPathComponent("original-photo"),bytes=Data("synthetic photo".utf8)
    try bytes.write(to:original)
    let prepared=try await media.prepare(source:original,request:MediaPreparationRequest(tripID:UUID(),draftID:UUID(),revision:1,token:UUID(),mediaType:"image/jpeg"))
    let trip=try Trip.newKorean(id:UUID(),name:"Synthetic",start:LocalDate("2026-11-04"),end:LocalDate("2026-11-04"),makeDayID:{UUID()})
    let diary=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:"",photos:[prepared.reference])
    func row(_ n:Int,_ object:some Encodable)throws->StoredSnapshot {
        StoredSnapshot(key:SnapshotKey(scope:.travel,id:UUID(uuidString:String(format:"00000000-0000-0000-0000-%012d",n))!),revision:1,payload:try JSONEncoder().encode(TravelCheckpoint(graph:JSONEncoder().encode(object))))
    }
    let records=try [row(3,TripCatalog().adding(trip)),row(5,DiaryBook(records:[diary]))]
    let package=try await LocalBackupPackages(root:root.appendingPathComponent("export")).prepare(source:RecordBackupSource(records),media:media,contentReferences:[])
    let validator=LocalBackupValidator(root:root.appendingPathComponent("isolation"))
    let result=try await validator.validate(package.directory)
    #expect(result.snapshot.records==records)
    #expect(try Data(contentsOf:result.directory.appendingPathComponent(prepared.reference.relativePath))==bytes)
    let copy=package.directory.appendingPathComponent(prepared.reference.relativePath)
    try Data(repeating:0,count:bytes.count).write(to:copy)
    await #expect(throws:BackupValidationError.invalidPackage) {try await validator.validate(package.directory)}
    try FileManager.default.removeItem(at:copy)
    await #expect(throws:(any Error).self) {try await validator.validate(package.directory)}
    #expect(try await media.read(prepared.reference)==bytes)
    #expect(try FileManager.default.contentsOfDirectory(atPath:root.appendingPathComponent("isolation").path).count==1)
    try bytes.write(to:copy)
    _ = try await validator.validate(package.directory)
}
