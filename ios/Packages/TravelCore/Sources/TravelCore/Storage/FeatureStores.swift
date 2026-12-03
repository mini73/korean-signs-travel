import Foundation

protocol Checkpoint: Codable, Sendable, Equatable { func validate() throws }

// Versioned serialization boundaries. Feature rules/DTOs are added in their own D tasks.
public struct LearningCheckpoint: Codable, Sendable, Equatable, Checkpoint {
    public let schemaVersion: Int
    public let events: Data
    public let progress: Data
    public let queue: Data
    public let session: Data
    public let undo: Data?
    public let studiedSignIDs: [String]
    public init(events: Data, progress: Data, queue: Data, session: Data, undo: Data?, studiedSignIDs: [String]) {
        schemaVersion = 1; self.events = events; self.progress = progress; self.queue = queue
        self.session = session; self.undo = undo; self.studiedSignIDs = studiedSignIDs.sorted()
    }
    func validate() throws {
        guard schemaVersion == 1 else { throw StorageError.unsupportedSchema }
        guard Set(studiedSignIDs).count == studiedSignIDs.count, studiedSignIDs.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { throw StorageError.invalidRequest }
        try [events, progress, queue, session].forEach(validateDocument)
        if let undo { try validateDocument(undo) }
    }
}
public struct TravelCheckpoint: Codable, Sendable, Equatable, Checkpoint {
    public let schemaVersion: Int
    public let graph: Data
    public init(graph: Data) { schemaVersion = 1; self.graph = graph }
    func validate() throws {
        guard schemaVersion == 1 else { throw StorageError.unsupportedSchema }
        try validateDocument(graph)
    }
}
public struct QuizCheckpoint: Codable, Sendable, Equatable, Checkpoint {
    public let schemaVersion: Int
    public let completedResults: Data
    public init(completedResults: Data) { schemaVersion = 1; self.completedResults = completedResults }
    func validate() throws {
        guard schemaVersion == 1 else { throw StorageError.unsupportedSchema }
        try validateDocument(completedResults)
    }
}

public struct VersionedCheckpoint<Value: Codable & Sendable & Equatable>: Sendable, Equatable {
    public let revision: Int64
    public let checkpoint: Value
}

func validateDocument(_ data: Data) throws {
    guard let value = try? JSONSerialization.jsonObject(with: data), value is [String: Any] || value is [Any] else { throw StorageError.invalidRequest }
}

struct CheckpointStorage<Value: Checkpoint>: Sendable {
    let storage: any SnapshotStore
    let scope: StorageScope
    func load(id: UUID) async throws -> VersionedCheckpoint<Value>? {
        let key = SnapshotKey(scope: scope, id: id)
        guard let stored = try await storage.read(key) else { return nil }
        return try decode(stored, expected: key)
    }
    func commit(id: UUID, expectedRevision: Int64, operationID: UUID, checkpoint: Value) async throws -> VersionedCheckpoint<Value> {
        try checkpoint.validate()
        let key = SnapshotKey(scope: scope, id: id)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let receipt = try await storage.commit(operationID: operationID, changes: [SnapshotMutation(key: key, expectedRevision: expectedRevision, payload: encoder.encode(checkpoint))])
        guard receipt.operationID == operationID, receipt.snapshots.count == 1, let stored = receipt.snapshots.first else { throw StorageError.corruptRecord }
        return try decode(stored, expected: key)
    }
    private func decode(_ stored: StoredSnapshot, expected: SnapshotKey) throws -> VersionedCheckpoint<Value> {
        guard stored.key == expected, stored.revision > 0 else { throw StorageError.corruptRecord }
        let value = try JSONDecoder().decode(Value.self, from: stored.payload)
        try value.validate()
        return VersionedCheckpoint(revision: stored.revision, checkpoint: value)
    }
}

public protocol StudiedSignQuery: Sendable {
    func studiedSignIDs(learningID: UUID) async throws -> [String]
}
public struct LearningHistoryQuery: StudiedSignQuery {
    private let storage: any SnapshotStore
    public init(storage: any SnapshotStore) { self.storage = storage }
    public func studiedSignIDs(learningID: UUID) async throws -> [String] {
        guard let saved = try await LearningRepository(storage: storage).load(id: learningID) else { return [] }
        _ = try LearningDocument.decode(saved.checkpoint)
        return saved.checkpoint.studiedSignIDs
    }
}

public protocol LearningStore: Sendable {
    func load(id: UUID) async throws -> VersionedCheckpoint<LearningCheckpoint>?
    func commit(id: UUID, expectedRevision: Int64, operationID: UUID, checkpoint: LearningCheckpoint) async throws -> VersionedCheckpoint<LearningCheckpoint>
}
public struct LearningRepository: LearningStore {
    private let boundary: CheckpointStorage<LearningCheckpoint>
    public init(storage: any SnapshotStore) { boundary = CheckpointStorage(storage: storage, scope: .learning) }
    public func load(id: UUID) async throws -> VersionedCheckpoint<LearningCheckpoint>? { try await boundary.load(id: id) }
    public func commit(id: UUID, expectedRevision: Int64, operationID: UUID, checkpoint: LearningCheckpoint) async throws -> VersionedCheckpoint<LearningCheckpoint> {
        try await boundary.commit(id: id, expectedRevision: expectedRevision, operationID: operationID, checkpoint: checkpoint)
    }
}

public protocol TravelStore: Sendable {
    func load(id: UUID) async throws -> VersionedCheckpoint<TravelCheckpoint>?
    func commit(id: UUID, expectedRevision: Int64, operationID: UUID, checkpoint: TravelCheckpoint) async throws -> VersionedCheckpoint<TravelCheckpoint>
}
public struct TravelRepository: TravelStore {
    private let boundary: CheckpointStorage<TravelCheckpoint>
    public init(storage: any SnapshotStore) { boundary = CheckpointStorage(storage: storage, scope: .travel) }
    public func load(id: UUID) async throws -> VersionedCheckpoint<TravelCheckpoint>? { try await boundary.load(id: id) }
    public func commit(id: UUID, expectedRevision: Int64, operationID: UUID, checkpoint: TravelCheckpoint) async throws -> VersionedCheckpoint<TravelCheckpoint> {
        try await boundary.commit(id: id, expectedRevision: expectedRevision, operationID: operationID, checkpoint: checkpoint)
    }
}

public protocol QuizResultStore: Sendable {
    func load(id: UUID) async throws -> VersionedCheckpoint<QuizCheckpoint>?
    func commit(id: UUID, expectedRevision: Int64, operationID: UUID, checkpoint: QuizCheckpoint) async throws -> VersionedCheckpoint<QuizCheckpoint>
}
public struct QuizRepository: QuizResultStore {
    private let boundary: CheckpointStorage<QuizCheckpoint>
    public init(storage: any SnapshotStore) { boundary = CheckpointStorage(storage: storage, scope: .quiz) }
    public func load(id: UUID) async throws -> VersionedCheckpoint<QuizCheckpoint>? { try await boundary.load(id: id) }
    public func commit(id: UUID, expectedRevision: Int64, operationID: UUID, checkpoint: QuizCheckpoint) async throws -> VersionedCheckpoint<QuizCheckpoint> {
        try await boundary.commit(id: id, expectedRevision: expectedRevision, operationID: operationID, checkpoint: checkpoint)
    }
}

extension LearningCheckpoint {
    public init(from decoder: any Decoder) throws {
        try rejectUnknownTripFields(decoder, allowed: ["schemaVersion", "events", "progress", "queue", "session", "undo", "studiedSignIDs"])
        let values = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try values.decode(Int.self, forKey: .schemaVersion)
        events = try values.decode(Data.self, forKey: .events)
        progress = try values.decode(Data.self, forKey: .progress)
        queue = try values.decode(Data.self, forKey: .queue)
        session = try values.decode(Data.self, forKey: .session)
        undo = try values.decodeIfPresent(Data.self, forKey: .undo)
        studiedSignIDs = try values.decode([String].self, forKey: .studiedSignIDs)
    }
}
