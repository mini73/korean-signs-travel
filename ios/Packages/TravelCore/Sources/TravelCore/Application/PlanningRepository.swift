import Foundation

public struct PlanBook: Codable, Sendable, Equatable {
    public let schemaVersion: Int
    public let lastSequence: Int64
    public let plans: [VisitPlan]
    public let draftIDs: [UUID]
    public let trashedPlans: [VisitPlan]
    public let representativePhotos: [UUID: MediaReference]
    public let pendingPhotoRemoval: [MediaReference]
    private enum CodingKeys: String, CodingKey { case schemaVersion, lastSequence, plans, draftIDs, trashedPlans, representativePhotos, pendingPhotoRemoval }
    public init(plans: [VisitPlan] = [], draftIDs: [UUID] = [], trashedPlans: [VisitPlan] = [], representativePhotos: [UUID: MediaReference] = [:], pendingPhotoRemoval: [MediaReference] = [], lastSequence: Int64? = nil) throws {
        let maximum=(plans + trashedPlans).map(\.sequence).max() ?? 0
        self.lastSequence=lastSequence ?? maximum
        schemaVersion = trashedPlans.isEmpty && representativePhotos.isEmpty && pendingPhotoRemoval.isEmpty && self.lastSequence == maximum ? 1 : 2
        self.plans=plans; self.draftIDs=draftIDs; self.trashedPlans=trashedPlans
        self.representativePhotos=representativePhotos; self.pendingPhotoRemoval=pendingPhotoRemoval
        try validate()
    }
    func validate() throws {
        guard schemaVersion == 1 || schemaVersion == 2 else { throw StorageError.unsupportedSchema }
        let all = plans + trashedPlans
        guard (schemaVersion == 2 || (trashedPlans.isEmpty && representativePhotos.isEmpty && pendingPhotoRemoval.isEmpty)),
              lastSequence >= (all.map(\.sequence).max() ?? 0), Set(all.map(\.id)).count == all.count, Set(all.map(\.sequence)).count == all.count,
              Set(draftIDs).count == draftIDs.count,
              Set(representativePhotos.keys).isSubset(of: Set(all.map(\.id))),
              Set(pendingPhotoRemoval.map(\.relativePath)).count == pendingPhotoRemoval.count else { throw StorageError.invalidRequest }
        try representativePhotos.values.forEach { try $0.validate() }
        try pendingPhotoRemoval.forEach { try $0.validate() }
    }
    public init(from decoder: any Decoder) throws {
        let c=try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion=try c.decode(Int.self, forKey: .schemaVersion)
        guard schemaVersion == 1 || schemaVersion == 2 else {throw StorageError.unsupportedSchema}
        try rejectUnknownTripFields(decoder, allowed: schemaVersion == 1 ? ["schemaVersion","plans","draftIDs"] : ["schemaVersion","lastSequence","plans","draftIDs","trashedPlans","representativePhotos","pendingPhotoRemoval"])
        plans=try c.decode([VisitPlan].self,forKey:.plans); draftIDs=try c.decode([UUID].self,forKey:.draftIDs)
        trashedPlans=schemaVersion == 1 ? [] : try c.decode([VisitPlan].self,forKey:.trashedPlans)
        representativePhotos=schemaVersion == 1 ? [:] : try c.decode([UUID:MediaReference].self,forKey:.representativePhotos)
        pendingPhotoRemoval=schemaVersion == 1 ? [] : try c.decode([MediaReference].self,forKey:.pendingPhotoRemoval)
        lastSequence=schemaVersion == 1 ? (plans.map(\.sequence).max() ?? 0) : try c.decode(Int64.self,forKey:.lastSequence)
        try validate()
    }
    public func encode(to encoder: any Encoder) throws {
        var c=encoder.container(keyedBy:CodingKeys.self)
        try c.encode(schemaVersion,forKey:.schemaVersion);try c.encode(plans,forKey:.plans);try c.encode(draftIDs,forKey:.draftIDs)
        if schemaVersion == 2 {
            try c.encode(lastSequence,forKey:.lastSequence)
            try c.encode(trashedPlans,forKey:.trashedPlans);try c.encode(representativePhotos,forKey:.representativePhotos);try c.encode(pendingPhotoRemoval,forKey:.pendingPhotoRemoval)
        }
    }
    public func movingToTrash(_ id:UUID) throws -> PlanBook {
        guard let plan=plans.first(where:{$0.id == id}) else {throw TripError.targetNotFound}
        return try PlanBook(plans:plans.filter{$0.id != id},draftIDs:draftIDs,trashedPlans:trashedPlans+[plan],representativePhotos:representativePhotos,pendingPhotoRemoval:pendingPhotoRemoval,lastSequence:lastSequence)
    }
    public func restoring(_ id:UUID,trip:Trip?) throws -> PlanBook {
        guard let plan=trashedPlans.first(where:{$0.id == id}),let trip else {throw TripError.targetNotFound}
        _ = try plan.editing(plan.input,trip:trip)
        return try PlanBook(plans:plans+[plan],draftIDs:draftIDs,trashedPlans:trashedPlans.filter{$0.id != id},representativePhotos:representativePhotos,pendingPhotoRemoval:pendingPhotoRemoval,lastSequence:lastSequence)
    }
    public func permanentlyDeleting(_ id:UUID) throws -> PlanBook {
        guard trashedPlans.contains(where:{$0.id == id}) else {throw TripError.targetNotFound}
        var photos=representativePhotos, garbage=pendingPhotoRemoval
        if let old=photos.removeValue(forKey:id), !garbage.contains(where:{$0.relativePath == old.relativePath}) {garbage.append(old)}
        return try PlanBook(plans:plans,draftIDs:draftIDs,trashedPlans:trashedPlans.filter{$0.id != id},representativePhotos:photos,pendingPhotoRemoval:garbage,lastSequence:lastSequence)
    }
    public func replacingPhoto(_ photo:PreparedMedia,planID:UUID) throws -> PlanBook {
        guard let plan=plans.first(where:{$0.id == planID}),photo.request.draftID == planID,photo.request.tripID == plan.tripID else {throw TripError.targetNotFound}
        var photos=representativePhotos,garbage=pendingPhotoRemoval
        if let old=photos[planID],old != photo.reference,!garbage.contains(where:{$0.relativePath == old.relativePath}) {garbage.append(old)}
        photos[planID]=photo.reference
        return try PlanBook(plans:plans,draftIDs:draftIDs,trashedPlans:trashedPlans,representativePhotos:photos,pendingPhotoRemoval:garbage,lastSequence:lastSequence)
    }
}
public struct PlanDraftWrite: Sendable {
    public let id:UUID
    public let revision:Int64
    public let checkpoint:DraftCheckpoint
    public init(id:UUID,revision:Int64,checkpoint:DraftCheckpoint) { self.id=id; self.revision=revision; self.checkpoint=checkpoint }
}
public protocol PlanningStore: Sendable {
    func load() async throws -> VersionedCheckpoint<PlanBook>?
    func draft(id:UUID) async throws -> VersionedCheckpoint<DraftCheckpoint>?
    func commit(book:PlanBook,revision:Int64,operationID:UUID,draft:PlanDraftWrite?) async throws -> VersionedCheckpoint<PlanBook>
}
public struct PlanningRepository: PlanningStore {
    private let storage:any SnapshotStore
    private let id:UUID
    public init(storage:any SnapshotStore,id:UUID) { self.storage=storage; self.id=id }
    public func load() async throws -> VersionedCheckpoint<PlanBook>? {
        guard let saved=try await TravelRepository(storage:storage).load(id:id) else { return nil }
        return VersionedCheckpoint(revision:saved.revision,checkpoint:try JSONDecoder().decode(PlanBook.self,from:saved.checkpoint.graph))
    }
    public func draft(id:UUID) async throws -> VersionedCheckpoint<DraftCheckpoint>? {
        try await DraftRepository(storage:storage).load(id:id)
    }
    public func commit(book:PlanBook,revision:Int64,operationID:UUID,draft:PlanDraftWrite?) async throws -> VersionedCheckpoint<PlanBook> {
        try book.validate()
        let encoder=JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let key=SnapshotKey(scope:.travel,id:id)
        let payload=try encoder.encode(TravelCheckpoint(graph:encoder.encode(book)))
        var changes=[SnapshotMutation(key:key,expectedRevision:revision,payload:payload)]
        if let draft {
            try draft.checkpoint.validate()
            guard book.draftIDs.contains(draft.id) else { throw StorageError.invalidRequest }
            changes.append(SnapshotMutation(key:SnapshotKey(scope:.draft,id:draft.id),expectedRevision:draft.revision,payload:try encoder.encode(draft.checkpoint)))
        }
        let receipt=try await storage.commit(operationID:operationID,changes:changes)
        guard receipt.operationID == operationID, receipt.snapshots.count == changes.count else { throw StorageError.corruptRecord }
        for change in changes {
            guard let stored=receipt.snapshots.first(where:{$0.key == change.key}), stored.revision == change.expectedRevision+1, stored.payload == change.payload else { throw StorageError.corruptRecord }
        }
        return VersionedCheckpoint(revision:revision+1,checkpoint:book)
    }
}
