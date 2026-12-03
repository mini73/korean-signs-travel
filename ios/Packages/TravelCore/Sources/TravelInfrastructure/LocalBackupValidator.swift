import Foundation
import CryptoKit
import Darwin
import TravelCore

/// Validated private staging only: neither a restore nor permission to replace live data.
public struct ValidatedBackupPackage:Sendable {
    public let directory:URL
    public let manifest:BackupManifest
    public let snapshot:BackupSnapshot
}

public actor LocalBackupValidator {
    private let root:URL
    public init(root:URL) {self.root=root}

    public func validate(_ input:URL) throws -> ValidatedBackupPackage {
        guard input.isFileURL,root.isFileURL else {throw BackupValidationError.invalidPackage}
        try Task.checkCancellation()
        let inputPath=input.resolvingSymlinksInPath().standardizedFileURL.path
        let rootPath=root.resolvingSymlinksInPath().standardizedFileURL.path
        guard inputPath != rootPath,!rootPath.hasPrefix(inputPath+"/"),!inputPath.hasPrefix(rootPath+"/") else {throw BackupValidationError.invalidPackage}
        let source=open(input.path,O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC)
        guard source>=0 else {throw BackupValidationError.invalidPackage}
        defer {close(source)}
        guard try names(source,maximum:3)==Set(["manifest.json","data","media"]) else {throw BackupValidationError.invalidPackage}
        let dataDir=try directory(source,"data")
        defer {close(dataDir)}
        let mediaDir=try directory(source,"media")
        defer {close(mediaDir)}
        let manifestData=try read(source,"manifest.json",limit:BackupValidation.manifestBytes)
        _ = try BackupValidation.checkJSON(manifestData)
        let manifest=try JSONDecoder().decode(BackupManifest.self,from:manifestData)
        guard manifest.media.count<=BackupValidation.photoCount else {throw BackupValidationError.limitExceeded}
        let dataNames=Set(manifest.dataFiles.map{URL(fileURLWithPath:$0.path).lastPathComponent})
        let mediaNames=Set(manifest.media.map{URL(fileURLWithPath:$0.relativePath).lastPathComponent})
        guard try names(dataDir,maximum:9)==dataNames,
              try names(mediaDir,maximum:BackupValidation.photoCount)==mediaNames else {throw BackupValidationError.invalidPackage}
        var total=Int64(manifestData.count)
        for file in manifest.dataFiles {
            guard file.schemaVersion==1 else {throw BackupContractError.unsupportedVersion}
            guard file.byteCount<=BackupValidation.dataBytes else {throw BackupValidationError.limitExceeded}
            try add(file.byteCount,to:&total)
        }
        for file in manifest.media {
            guard file.byteCount<=BackupValidation.photoBytes else {throw BackupValidationError.limitExceeded}
            try add(file.byteCount,to:&total)
        }
        // All declared sizes and actual metadata are checked before copying large files.
        for file in manifest.dataFiles {try size(dataDir,URL(fileURLWithPath:file.path).lastPathComponent,expected:file.byteCount)}
        for file in manifest.media {try size(mediaDir,URL(fileURLWithPath:file.relativePath).lastPathComponent,expected:file.byteCount)}
        try privateDirectory(root)
        let stage=root.appendingPathComponent(".partial-validation-"+UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:stage,withIntermediateDirectories:false,attributes:attributes(directory:true))
        do {
            try privateDirectory(stage)
            try privateDirectory(stage.appendingPathComponent("data"))
            try privateDirectory(stage.appendingPathComponent("media"))
            try write(manifestData,to:stage.appendingPathComponent("manifest.json"))
            var files:[BackupManifest.Category:Data]=[:]
            for entry in manifest.dataFiles {
                let bytes=try read(dataDir,URL(fileURLWithPath:entry.path).lastPathComponent,limit:entry.byteCount)
                try verify(bytes,count:entry.byteCount,hash:entry.sha256)
                try write(bytes,to:stage.appendingPathComponent(entry.path));files[entry.category]=bytes
            }
            let snapshot=try BackupValidation.validate(files:files,media:manifest.media)
            for entry in manifest.media {
                let bytes=try read(mediaDir,URL(fileURLWithPath:entry.relativePath).lastPathComponent,limit:entry.byteCount)
                try verify(bytes,count:entry.byteCount,hash:entry.checksum)
                try write(bytes,to:stage.appendingPathComponent(entry.relativePath))
            }
            try Task.checkCancellation()
            let validated=root.appendingPathComponent("validated-"+UUID().uuidString,isDirectory:true)
            try FileManager.default.moveItem(at:stage,to:validated)
            return ValidatedBackupPackage(directory:validated,manifest:manifest,snapshot:snapshot)
        } catch {
            do {try FileManager.default.removeItem(at:stage)} catch {throw BackupPackageError.cleanupFailed}
            throw error
        }
    }
    public func recoverInterrupted() throws {
        guard root.isFileURL else {throw BackupValidationError.invalidPackage}
        guard FileManager.default.fileExists(atPath:root.path) else {return}
        guard try root.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink != true else {throw BackupValidationError.invalidPackage}
        for url in try FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:nil) {
            let prefix=".partial-validation-"
            if url.lastPathComponent.hasPrefix(prefix),UUID(uuidString:String(url.lastPathComponent.dropFirst(prefix.count))) != nil {
                try FileManager.default.removeItem(at:url)
            }
        }
    }
    private func add(_ size:Int64,to total:inout Int64) throws {
        guard size>0,size<=BackupValidation.packageBytes-total else {throw BackupValidationError.limitExceeded}
        total+=size
    }
    private func directory(_ parent:Int32,_ name:String) throws -> Int32 {
        let fd=openat(parent,name,O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC)
        guard fd>=0 else {throw BackupValidationError.invalidPackage};return fd
    }
    private func names(_ fd:Int32,maximum:Int) throws -> Set<String> {
        let copy=dup(fd)
        guard copy>=0 else {throw BackupValidationError.invalidPackage}
        guard let stream=fdopendir(copy) else {close(copy);throw BackupValidationError.invalidPackage}
        defer {closedir(stream)}
        var result=Set<String>()
        while true {
            errno=0
            guard let entry=readdir(stream) else {
                guard errno==0 else {throw BackupValidationError.invalidPackage};break
            }
            let name=withUnsafePointer(to:&entry.pointee.d_name) {pointer in pointer.withMemoryRebound(to:CChar.self,capacity:Int(entry.pointee.d_namlen)+1) {String(cString:$0)}}
            if name=="." || name==".." {continue}
            result.insert(name)
            guard result.count<=maximum else {throw BackupValidationError.limitExceeded}
        }
        return result
    }
    private func file(_ parent:Int32,_ name:String) throws -> (Int32,Int64) {
        guard !name.contains("/"),name != ".",name != ".." else {throw BackupValidationError.invalidPackage}
        let fd=openat(parent,name,O_RDONLY|O_NOFOLLOW|O_NONBLOCK|O_CLOEXEC)
        guard fd>=0 else {throw BackupValidationError.invalidPackage}
        var info=stat()
        guard fstat(fd,&info)==0,info.st_mode & S_IFMT == S_IFREG,info.st_nlink==1,info.st_size>=0 else {close(fd);throw BackupValidationError.invalidPackage}
        return (fd,info.st_size)
    }
    private func size(_ parent:Int32,_ name:String,expected:Int64) throws {
        let (fd,actual)=try file(parent,name);defer {close(fd)}
        guard actual==expected else {throw BackupValidationError.invalidPackage}
    }
    private func read(_ parent:Int32,_ name:String,limit:Int64) throws -> Data {
        let (fd,size)=try file(parent,name);defer {close(fd)}
        guard size<=limit else {throw BackupValidationError.limitExceeded}
        var result=Data(),buffer=[UInt8](repeating:0,count:65_536)
        while true {
            try Task.checkCancellation()
            let count=Darwin.read(fd,&buffer,buffer.count)
            if count<0 {if errno==EINTR {continue};throw BackupValidationError.invalidPackage}
            if count==0 {break}
            guard Int64(result.count)+Int64(count)<=limit else {throw BackupValidationError.limitExceeded}
            result.append(contentsOf:buffer.prefix(count))
        }
        guard result.count==size else {throw BackupValidationError.invalidPackage}
        return result
    }
    private func verify(_ data:Data,count:Int64,hash:String) throws {
        guard data.count==count,SHA256.hash(data:data).map({String(format:"%02x",$0)}).joined()==hash else {throw BackupValidationError.invalidPackage}
    }
    private func attributes(directory:Bool)->[FileAttributeKey:Any] {
        var result:[FileAttributeKey:Any]=[.posixPermissions:directory ? 0o700:0o600]
        #if os(iOS)
        result[.protectionKey]=FileProtectionType.complete
        #endif
        return result
    }
    private func privateDirectory(_ url:URL) throws {
        if FileManager.default.fileExists(atPath:url.path),try url.resourceValues(forKeys:[.isSymbolicLinkKey,.isDirectoryKey]).isSymbolicLink==true {throw BackupValidationError.invalidPackage}
        try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true,attributes:attributes(directory:true))
        try FileManager.default.setAttributes(attributes(directory:true),ofItemAtPath:url.path)
        var url=url,values=URLResourceValues();values.isExcludedFromBackup=true;try url.setResourceValues(values)
    }
    private func write(_ data:Data,to url:URL) throws {
        var options:Data.WritingOptions=[.withoutOverwriting]
        #if os(iOS)
        options.insert(.completeFileProtection)
        #endif
        try data.write(to:url,options:options)
        try FileManager.default.setAttributes(attributes(directory:false),ofItemAtPath:url.path)
        guard try Data(contentsOf:url)==data else {throw BackupValidationError.invalidPackage}
    }
}
