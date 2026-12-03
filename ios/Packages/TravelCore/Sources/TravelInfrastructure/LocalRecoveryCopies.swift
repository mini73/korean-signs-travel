import Foundation
import TravelCore

/// The caller must hold the restore write barrier for the entire capture/verification.
public actor LocalRecoveryCopies {
    private let root:URL
    private var busy=false
    public init(root:URL) {self.root=root}
    public func preserve(source:any BackupSnapshotSource,media:any MediaFiles,contentReferences:[BackupManifest.ContentReference]) async throws -> ValidatedBackupPackage {
        guard !busy else {throw BackupPackageError.busy}
        busy=true;defer{busy=false}
        let prepared=try await LocalBackupPackages(root:root.appendingPathComponent("preparation")).prepare(source:source,media:media,contentReferences:contentReferences)
        // Only this call's unpublished input is removed; validated recovery copies never expire.
        do {
            let copy=try await LocalBackupValidator(root:root.appendingPathComponent("preserved")).validate(prepared.directory)
            try FileManager.default.removeItem(at:prepared.directory)
            return copy
        } catch {
            if FileManager.default.fileExists(atPath:prepared.directory.path) {try FileManager.default.removeItem(at:prepared.directory)}
            throw error
        }
    }
}
