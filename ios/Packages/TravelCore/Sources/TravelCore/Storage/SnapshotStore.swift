import Foundation

public enum StorageScope: String, Codable, Sendable { case learning, travel, quiz, draft }
public enum StorageError: Error, Equatable { case invalidRequest, revisionConflict, operationMismatch, unsupportedSchema, corruptRecord, closed, staleDraftOperation }

public struct SnapshotKey: Hashable, Codable, Sendable {
    public let scope: StorageScope
    public let id: UUID
    public init(scope: StorageScope, id: UUID) { self.scope = scope; self.id = id }
    public var storageKey: String { scope.rawValue + ":" + id.uuidString }
}
public struct StoredSnapshot: Equatable, Codable, Sendable {
    public let key: SnapshotKey
    public let revision: Int64
    public let payload: Data
    public init(key: SnapshotKey, revision: Int64, payload: Data) { self.key = key; self.revision = revision; self.payload = payload }
}
public struct SnapshotMutation: Codable, Sendable {
    public let key: SnapshotKey
    public let expectedRevision: Int64
    public let payload: Data
    public init(key: SnapshotKey, expectedRevision: Int64, payload: Data) {
        self.key = key; self.expectedRevision = expectedRevision; self.payload = payload
    }
}
public struct CommitReceipt: Equatable, Codable, Sendable {
    public let operationID: UUID
    public let snapshots: [StoredSnapshot]
    public init(operationID: UUID, snapshots: [StoredSnapshot]) { self.operationID = operationID; self.snapshots = snapshots }
}

// Infrastructure transaction boundary; feature code receives the narrower D07 ports.
public protocol SnapshotStore: Sendable {
    func read(_ key: SnapshotKey) async throws -> StoredSnapshot?
    func commit(operationID: UUID, changes: [SnapshotMutation]) async throws -> CommitReceipt
}
