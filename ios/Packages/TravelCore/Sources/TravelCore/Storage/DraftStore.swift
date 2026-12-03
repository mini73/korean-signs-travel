import Foundation

public enum DraftEntryContext: String, Codable, Sendable, Equatable {
    case tripPlan, learnPlan, dayDiary, visitDiary
}

public struct DraftTarget: Codable, Sendable, Equatable {
    public let context: DraftEntryContext
    public let tripID: UUID?
    public let localDate: LocalDate?
    public let sourceSignID: String?
    public let targetID: UUID?

    public init(context: DraftEntryContext, tripID: UUID?, localDate: LocalDate?, sourceSignID: String?, targetID: UUID?) throws {
        self.context = context; self.tripID = tripID; self.localDate = localDate; self.sourceSignID = sourceSignID; self.targetID = targetID
        try validate()
    }

    func validate() throws {
        guard !(tripID == nil && localDate != nil) else { throw StorageError.invalidRequest }
        switch context {
        case .tripPlan:
            guard sourceSignID == nil else { throw StorageError.invalidRequest }
        case .learnPlan:
            guard tripID != nil, localDate != nil, let sourceSignID, !sourceSignID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw StorageError.invalidRequest }
        case .dayDiary, .visitDiary:
            guard tripID != nil, localDate != nil, sourceSignID == nil else { throw StorageError.invalidRequest }
        }
    }
}

public enum DraftPayload: Codable, Sendable, Equatable {
    case plan(Data)
    case dayDiary(Data)
    case visitDiary(Data)

    fileprivate var context: DraftEntryContext {
        switch self {
        case .plan: .tripPlan
        case .dayDiary: .dayDiary
        case .visitDiary: .visitDiary
        }
    }

    fileprivate var document: Data {
        switch self {
        case let .plan(document), let .dayDiary(document), let .visitDiary(document): document
        }
    }
}

public struct DraftMediaPreparation: Codable, Sendable, Equatable {
    public let token: UUID
    public let baseRevision: Int64
    public init(token: UUID, baseRevision: Int64) { self.token = token; self.baseRevision = baseRevision }
}

public struct DraftMediaCompletion: Sendable, Equatable {
    public let prepared: PreparedMedia
    public init(prepared: PreparedMedia) { self.prepared = prepared }
}

public struct DraftCheckpoint: Codable, Sendable, Equatable, Checkpoint {
    public let schemaVersion: Int
    public let target: DraftTarget
    public let payload: DraftPayload
    public let attachments: [MediaReference]
    public let pendingMedia: DraftMediaPreparation?

    public init(target: DraftTarget, payload: DraftPayload, attachments: [MediaReference], pendingMedia: DraftMediaPreparation?) throws {
        schemaVersion = 1; self.target = target; self.payload = payload; self.attachments = attachments; self.pendingMedia = pendingMedia
        try validate()
    }

    func validate() throws {
        guard schemaVersion == 1 else { throw StorageError.unsupportedSchema }
        try target.validate()
        let payloadMatchesTarget = switch target.context {
        case .tripPlan, .learnPlan: payload.context == .tripPlan
        case .dayDiary: payload.context == .dayDiary
        case .visitDiary: payload.context == .visitDiary
        }
        guard payloadMatchesTarget else { throw StorageError.invalidRequest }
        try validateDocument(payload.document)
        guard Set(attachments.map(\.relativePath)).count == attachments.count, attachments.allSatisfy(validReference), pendingMedia?.baseRevision ?? 1 >= 1 else { throw StorageError.invalidRequest }
    }
}

public protocol DraftStore: Sendable {
    func load(id: UUID) async throws -> VersionedCheckpoint<DraftCheckpoint>?
    func commit(id: UUID, expectedRevision: Int64, operationID: UUID, checkpoint: DraftCheckpoint) async throws -> VersionedCheckpoint<DraftCheckpoint>
    func applyPreparedMedia(id: UUID, expectedRevision: Int64, operationID: UUID, completion: DraftMediaCompletion) async throws -> VersionedCheckpoint<DraftCheckpoint>
}

public struct DraftRepository: DraftStore {
    private let boundary: CheckpointStorage<DraftCheckpoint>
    public init(storage: any SnapshotStore) { boundary = CheckpointStorage(storage: storage, scope: .draft) }
    public func load(id: UUID) async throws -> VersionedCheckpoint<DraftCheckpoint>? { try await boundary.load(id: id) }
    public func commit(id: UUID, expectedRevision: Int64, operationID: UUID, checkpoint: DraftCheckpoint) async throws -> VersionedCheckpoint<DraftCheckpoint> {
        try await boundary.commit(id: id, expectedRevision: expectedRevision, operationID: operationID, checkpoint: checkpoint)
    }
    public func applyPreparedMedia(id: UUID, expectedRevision: Int64, operationID: UUID, completion: DraftMediaCompletion) async throws -> VersionedCheckpoint<DraftCheckpoint> {
        let prepared = completion.prepared
        guard expectedRevision >= 1, prepared.request.draftID == id, prepared.request.revision == expectedRevision else { throw StorageError.staleDraftOperation }
        guard let current = try await load(id: id) else { throw StorageError.staleDraftOperation }
        guard current.revision == expectedRevision, current.checkpoint.target.tripID == prepared.request.tripID,
              current.checkpoint.pendingMedia == DraftMediaPreparation(token: prepared.request.token, baseRevision: expectedRevision),
              !current.checkpoint.attachments.contains(prepared.reference) else { throw StorageError.staleDraftOperation }
        let next = try DraftCheckpoint(target: current.checkpoint.target, payload: current.checkpoint.payload,
                                       attachments: current.checkpoint.attachments + [prepared.reference], pendingMedia: nil)
        return try await commit(id: id, expectedRevision: expectedRevision, operationID: operationID, checkpoint: next)
    }
}

private func validReference(_ reference: MediaReference) -> Bool {
    do { try reference.validate(); return true } catch { return false }
}
