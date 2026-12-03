import Foundation
import CryptoKit
import TravelCore

public enum BackupPackageError:Error {case busy, invalidRoot, destinationExists, writeFailed, cleanupFailed}
public struct PreparedBackupPackage:Sendable {
    public let directory:URL
    public let manifest:BackupManifest
}

/// App-private preparation only; never a user export or restore-complete receipt.
public actor LocalBackupPackages {
    private let root:URL
    private let beforeWrite:@Sendable (String) throws -> Void
    private var busy=false
    public init(root:URL) {self.root=root.standardizedFileURL;beforeWrite={_ in}}
    init(root:URL,beforeWrite:@escaping @Sendable (String)throws->Void) {self.root=root.standardizedFileURL;self.beforeWrite=beforeWrite}

    public func recoverInterrupted() throws {
        guard !busy else {throw BackupPackageError.busy}
        try prepareRoot()
        for url in try FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:[.isSymbolicLinkKey]) {
            let name=url.lastPathComponent
            if name.hasPrefix(".partial-"),UUID(uuidString:String(name.dropFirst(9))) != nil {
                try FileManager.default.removeItem(at:url)
            }
        }
    }
    public func prepare(source:any BackupSnapshotSource,media:any MediaFiles,contentReferences:[BackupManifest.ContentReference],id:UUID=UUID(),now:@Sendable ()->Date={Date()}) async throws -> PreparedBackupPackage {
        guard !busy else {throw BackupPackageError.busy}
        try Task.checkCancellation()
        try recoverInterrupted()
        busy=true;defer{busy=false}
        let stage=root.appendingPathComponent(".partial-"+id.uuidString,isDirectory:true)
        let destination=root.appendingPathComponent(id.uuidString+".kstbackup",isDirectory:true)
        guard !FileManager.default.fileExists(atPath:destination.path) else {throw BackupPackageError.destinationExists}
        do {
            let snapshot=try BackupSnapshot(records:await source.captureForBackup())
            let capturedAt=now(),payload=try BackupPayload(snapshot:snapshot)
            try makeDirectory(stage)
            try makeDirectory(stage.appendingPathComponent("data"))
            try makeDirectory(stage.appendingPathComponent("media"))
            var inventory:[BackupManifest.DataFile]=[]
            for category in BackupManifest.Category.allCases {
                guard let bytes=payload.files[category] else {throw BackupContractError.invalidManifest}
                let entry=BackupManifest.DataFile(category:category,schemaVersion:1,byteCount:Int64(bytes.count),sha256:hash(bytes))
                try write(bytes,to:stage.appendingPathComponent(entry.path),relativePath:entry.path)
                inventory.append(entry)
            }
            for reference in payload.media {
                try Task.checkCancellation()
                let bytes=try await media.read(reference)
                guard Int64(bytes.count)==reference.byteCount,hash(bytes)==reference.checksum else {throw MediaError.checksumMismatch}
                try write(bytes,to:stage.appendingPathComponent(reference.relativePath),relativePath:reference.relativePath)
            }
            let manifest=try BackupManifest(id:id,createdAt:capturedAt,dataFiles:inventory,media:payload.media,contentReferences:contentReferences)
            try manifest.validateMediaReferences(payload.media)
            let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
            try write(encoder.encode(manifest),to:stage.appendingPathComponent("manifest.json"),relativePath:"manifest.json")
            let saved=try JSONDecoder().decode(BackupManifest.self,from:Data(contentsOf:stage.appendingPathComponent("manifest.json")))
            guard saved==manifest else {throw BackupContractError.invalidManifest}
            for entry in manifest.dataFiles {try verify(stage.appendingPathComponent(entry.path),count:entry.byteCount,digest:entry.sha256)}
            for entry in manifest.media {try verify(stage.appendingPathComponent(entry.relativePath),count:entry.byteCount,digest:entry.checksum)}
            try snapshot.requireUnchanged(await source.captureForBackup())
            try Task.checkCancellation()
            try FileManager.default.moveItem(at:stage,to:destination)
            // Publication is the completion boundary; cancellation after rename cannot undo it.
            return PreparedBackupPackage(directory:destination,manifest:manifest)
        } catch {
            if FileManager.default.fileExists(atPath:stage.path) {
                do {try FileManager.default.removeItem(at:stage)} catch {throw BackupPackageError.cleanupFailed}
            }
            throw error
        }
    }
    private func prepareRoot() throws {
        guard root.isFileURL else {throw BackupPackageError.invalidRoot}
        if FileManager.default.fileExists(atPath:root.path),try root.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink == true {throw BackupPackageError.invalidRoot}
        try makeDirectory(root)
    }
    private func makeDirectory(_ url:URL) throws {
        var attributes:[FileAttributeKey:Any]=[.posixPermissions:0o700]
        #if os(iOS)
        attributes[.protectionKey]=FileProtectionType.complete
        #endif
        try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true,attributes:attributes)
        try FileManager.default.setAttributes(attributes,ofItemAtPath:url.path)
        var target=url,values=URLResourceValues();values.isExcludedFromBackup=true
        try target.setResourceValues(values)
    }
    private func write(_ bytes:Data,to url:URL,relativePath:String) throws {
        try Task.checkCancellation();try beforeWrite(relativePath);try Task.checkCancellation()
        var options:Data.WritingOptions=[.withoutOverwriting]
        #if os(iOS)
        options.insert(.completeFileProtection)
        #endif
        try bytes.write(to:url,options:options)
        try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path)
        guard try Data(contentsOf:url)==bytes else {throw BackupPackageError.writeFailed}
    }
    private func verify(_ url:URL,count:Int64,digest:String) throws {
        let bytes=try Data(contentsOf:url)
        guard Int64(bytes.count)==count,hash(bytes)==digest else {throw BackupContractError.invalidManifest}
    }
    private func hash(_ data:Data)->String {SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()}
}
