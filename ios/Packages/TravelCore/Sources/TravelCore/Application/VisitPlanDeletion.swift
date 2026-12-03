import Foundation

public struct DeletedPlanSource:Codable,Sendable,Equatable {
    public let planID:UUID
    public let tripID:UUID
    public let kindID:String
    public let kindLabel:String
    public let locale:String
    public let storeName:String
    public let activity:String
    public let scheduledDate:LocalDate
    public let scheduledTime:LocalTime?
    public let creationSequence:Int64?
    public init(plan:VisitPlan,kindLabel:String,locale:String) {
        planID=plan.id;tripID=plan.tripID;kindID=plan.input.kindID;self.kindLabel=kindLabel;self.locale=locale
        storeName=plan.input.storeName;activity=plan.input.activity;scheduledDate=plan.input.date;scheduledTime=plan.input.time
        creationSequence=plan.sequence
    }
    public init(from decoder:any Decoder) throws {
        try rejectUnknownTripFields(decoder,allowed:["planID","tripID","kindID","kindLabel","locale","storeName","activity","scheduledDate","scheduledTime","creationSequence"])
        let c=try decoder.container(keyedBy:CodingKeys.self)
        planID=try c.decode(UUID.self,forKey:.planID);tripID=try c.decode(UUID.self,forKey:.tripID)
        kindID=try c.decode(String.self,forKey:.kindID);kindLabel=try c.decode(String.self,forKey:.kindLabel);locale=try c.decode(String.self,forKey:.locale)
        storeName=try c.decode(String.self,forKey:.storeName);activity=try c.decode(String.self,forKey:.activity)
        scheduledDate=try c.decode(LocalDate.self,forKey:.scheduledDate);scheduledTime=try c.decodeIfPresent(LocalTime.self,forKey:.scheduledTime)
        creationSequence=try c.decodeIfPresent(Int64.self,forKey:.creationSequence)
        guard creationSequence == nil || creationSequence! > 0 else {throw StorageError.corruptRecord}
        guard !kindID.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {throw StorageError.corruptRecord}
    }

}
public struct VisitPlanDeletion:Sendable {
    public struct Command:Sendable {
        let operationID:UUID
        let changes:[SnapshotMutation]
    }
    private let storage:any SnapshotStore
    private let planBookID:UUID
    private let diaryBookID:UUID
    public init(storage:any SnapshotStore,planBookID:UUID,diaryBookID:UUID) {
        self.storage=storage;self.planBookID=planBookID;self.diaryBookID=diaryBookID
    }
    public func prepare(planID:UUID,operationID:UUID,kindLabel:String,locale:String) async throws -> Command {
        guard let plans=try await PlanningRepository(storage:storage,id:planBookID).load(),let plan=plans.checkpoint.plans.first(where:{$0.id == planID}) else {throw TripError.targetNotFound}
        let diaries=try await DiaryRepository(storage:storage,id:diaryBookID).load()
        let book=try diaries?.checkpoint ?? DiaryBook()
        guard !book.deletedPlans.contains(where:{$0.planID == planID}) else {throw StorageError.corruptRecord}
        let nextPlans=try plans.checkpoint.movingToTrash(planID)
        let nextDiaries=try DiaryBook(records:book.records,draftIDs:book.draftIDs,deletedPlans:book.deletedPlans+[DeletedPlanSource(plan:plan,kindLabel:kindLabel,locale:locale)])
        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        return Command(operationID:operationID,changes:[
            SnapshotMutation(key:SnapshotKey(scope:.travel,id:planBookID),expectedRevision:plans.revision,payload:try encoder.encode(TravelCheckpoint(graph:encoder.encode(nextPlans)))),
            SnapshotMutation(key:SnapshotKey(scope:.travel,id:diaryBookID),expectedRevision:diaries?.revision ?? 0,payload:try encoder.encode(TravelCheckpoint(graph:encoder.encode(nextDiaries))))
        ])
    }
    public func prepareRestore(planID:UUID,trip:Trip?,operationID:UUID) async throws -> Command {
        guard let plans=try await PlanningRepository(storage:storage,id:planBookID).load(),
              let diaries=try await DiaryRepository(storage:storage,id:diaryBookID).load(),
              diaries.checkpoint.deletedPlans.contains(where:{$0.planID == planID}) else {throw TripError.targetNotFound}
        let next=try plans.checkpoint.restoring(planID,trip:trip)
        let book=try DiaryBook(records:diaries.checkpoint.records,draftIDs:diaries.checkpoint.draftIDs,deletedPlans:diaries.checkpoint.deletedPlans.filter{$0.planID != planID})
        return try command(operationID,plans:plans,next:next,diaries:diaries,nextDiaries:book)
    }
    public func preparePermanentDeletion(planID:UUID,operationID:UUID) async throws -> Command {
        guard let plans=try await PlanningRepository(storage:storage,id:planBookID).load() else {throw TripError.targetNotFound}
        let base=try command(operationID,plans:plans,next:plans.checkpoint.permanentlyDeleting(planID))
        var changes=base.changes
        for id in plans.checkpoint.draftIDs {
            guard let draft=try await DraftRepository(storage:storage).load(id:id) else {throw StorageError.corruptRecord}
            if let retired=try PlanEditor.decode(id:id,value:draft).retiring(planID:planID) {
                changes.append(SnapshotMutation(key:SnapshotKey(scope:.draft,id:id),expectedRevision:draft.revision,payload:try JSONEncoder().encode(retired)))
            }
        }
        return Command(operationID:operationID,changes:changes)
    }
    public func preparePhoto(_ photo:PreparedMedia,planID:UUID,operationID:UUID) async throws -> Command {
        guard let plans=try await PlanningRepository(storage:storage,id:planBookID).load(),plans.revision == photo.request.revision else {throw StorageError.invalidRequest}
        return try command(operationID,plans:plans,next:plans.checkpoint.replacingPhoto(photo,planID:planID))
    }
    private func command(_ id:UUID,plans:VersionedCheckpoint<PlanBook>,next:PlanBook,diaries:VersionedCheckpoint<DiaryBook>?=nil,nextDiaries:DiaryBook?=nil) throws -> Command {
        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        var changes=[SnapshotMutation(key:SnapshotKey(scope:.travel,id:planBookID),expectedRevision:plans.revision,payload:try encoder.encode(TravelCheckpoint(graph:encoder.encode(next))))]
        if let diaries,let nextDiaries {changes.append(SnapshotMutation(key:SnapshotKey(scope:.travel,id:diaryBookID),expectedRevision:diaries.revision,payload:try encoder.encode(TravelCheckpoint(graph:encoder.encode(nextDiaries)))))}
        return Command(operationID:id,changes:changes)
    }
    public func apply(_ command:Command) async throws {
        let receipt=try await storage.commit(operationID:command.operationID,changes:command.changes)
        guard receipt.operationID == command.operationID,receipt.snapshots.count == command.changes.count else {throw StorageError.corruptRecord}
        for change in command.changes {
            guard let saved=receipt.snapshots.first(where:{$0.key == change.key}),saved.revision == change.expectedRevision+1,saved.payload == change.payload else {throw StorageError.corruptRecord}
        }
    }
}
