import Foundation

public protocol BackupSnapshotSource: Sendable {
    /// One committed generation, including all draft keys; never a sequence of feature reads.
    func captureForBackup() async throws -> [StoredSnapshot]
}
