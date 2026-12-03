import Foundation

public enum BackupCaptureError: Error, Equatable { case photoProcessing, dataChanged, unsavedChanges }

public struct BackupSnapshot: Sendable, Equatable {
    public let records:[StoredSnapshot]
    public init(records:[StoredSnapshot]) throws {
        guard Set(records.map(\.key)).count == records.count,
              records.allSatisfy({$0.revision > 0}) else {throw StorageError.corruptRecord}
        for record in records where record.key.scope == .draft {
            let draft=try JSONDecoder().decode(DraftCheckpoint.self,from:record.payload)
            try draft.validate()
            guard draft.pendingMedia == nil else {throw BackupCaptureError.photoProcessing}
        }
        self.records=records.sorted{$0.key.storageKey < $1.key.storageKey}
    }
    public func requireUnchanged(_ current:[StoredSnapshot]) throws {
        guard current.sorted(by:{$0.key.storageKey < $1.key.storageKey}) == records else {throw BackupCaptureError.dataChanged}
    }
}
