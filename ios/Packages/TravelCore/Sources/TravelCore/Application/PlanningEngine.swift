import Foundation

private struct PlanDraftBody: Codable {
    let schemaVersion:Int
    let input:PlanInput
    let savedPlanID:UUID?
    let basePlan:VisitPlan?
    init(input:PlanInput,savedPlanID:UUID?,basePlan:VisitPlan?) { schemaVersion=1; self.input=input; self.savedPlanID=savedPlanID;self.basePlan=basePlan }
    init(from decoder:any Decoder) throws {
        try rejectUnknownTripFields(decoder,allowed:["schemaVersion","input","savedPlanID","basePlan"])
        let c=try decoder.container(keyedBy:CodingKeys.self)
        schemaVersion=try c.decode(Int.self,forKey:.schemaVersion)
        guard schemaVersion == 1 else { throw StorageError.unsupportedSchema }
        input=try c.decode(PlanInput.self,forKey:.input); savedPlanID=try c.decodeIfPresent(UUID.self,forKey:.savedPlanID);basePlan=try c.decodeIfPresent(VisitPlan.self,forKey:.basePlan)
    }
}
public struct PlanEditor: Sendable, Equatable {
    public let id:UUID
    public let revision:Int64
    public let target:DraftTarget
    public var input:PlanInput
    public let savedPlanID:UUID?
    let basePlan:VisitPlan?
    let attachments:[MediaReference]
    let pendingMedia:DraftMediaPreparation?
    func checkpoint(savedPlanID:UUID? = nil) throws -> DraftCheckpoint {
        guard target.localDate == input.date else { throw StorageError.invalidRequest }
        let encoder=JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        return try DraftCheckpoint(target:target,payload:.plan(encoder.encode(PlanDraftBody(input:input,savedPlanID:savedPlanID,basePlan:basePlan))),attachments:attachments,pendingMedia:pendingMedia)
    }
    func retiring(planID:UUID) throws -> DraftCheckpoint? {
        guard savedPlanID == planID || target.targetID == planID else {return nil}
        guard pendingMedia == nil else {throw StorageError.invalidRequest}
        // Keep a closed draft ID for legacy readers, without a restorable plan or private fields.
        let target=try DraftTarget(context:target.context,tripID:target.tripID,localDate:target.localDate,sourceSignID:target.sourceSignID,targetID:nil)
        let input=PlanInput(kindID:input.kindID,date:input.date,time:nil,storeName:"",address:"",activity:"",memo:"")
        return try DraftCheckpoint(target:target,payload:.plan(JSONEncoder().encode(PlanDraftBody(input:input,savedPlanID:planID,basePlan:nil))),attachments:attachments,pendingMedia:nil)
    }
    static func decode(id:UUID,value:VersionedCheckpoint<DraftCheckpoint>) throws -> PlanEditor {
        guard case let .plan(data)=value.checkpoint.payload else { throw StorageError.corruptRecord }
        let body=try JSONDecoder().decode(PlanDraftBody.self,from:data)
        guard value.checkpoint.target.localDate == body.input.date else { throw StorageError.corruptRecord }
        if let planID=value.checkpoint.target.targetID {
            guard body.basePlan?.id == planID, body.basePlan?.tripID == value.checkpoint.target.tripID else {throw StorageError.corruptRecord}
        } else if body.basePlan != nil {throw StorageError.corruptRecord}
        return PlanEditor(id:id,revision:value.revision,target:value.checkpoint.target,input:body.input,savedPlanID:body.savedPlanID,basePlan:body.basePlan,attachments:value.checkpoint.attachments,pendingMedia:value.checkpoint.pendingMedia)
    }
}
public actor PlanningEngine {
    private let store:any PlanningStore
    private let makeID:@Sendable () -> UUID
    private var book=try! PlanBook()
    private var revision:Int64=0
    private var editors:[UUID:PlanEditor]=[:]
    private var ready=false
    private var saving=false
    private var pending:(UUID,PlanBook,PlanDraftWrite)?
    public init(store:any PlanningStore,makeID:@escaping @Sendable () -> UUID) { self.store=store; self.makeID=makeID }
    public var hasPendingSave:Bool { pending != nil }
    public func snapshot() -> PlanBook { book }
    public func activeDrafts() -> [PlanEditor] { book.draftIDs.compactMap { editors[$0] }.filter { $0.savedPlanID == nil } }
    public func restore(reload:Bool=false) async throws {
        guard !saving, pending == nil else { throw StorageError.invalidRequest }
        if ready && !reload { return }
        saving=true; defer { saving=false }
        let stored=try await store.load()
        var loaded:[UUID:PlanEditor]=[:]
        for id in stored?.checkpoint.draftIDs ?? [] {
            guard let draft=try await store.draft(id:id) else { throw StorageError.corruptRecord }
            loaded[id]=try PlanEditor.decode(id:id,value:draft)
        }
        book=try stored?.checkpoint ?? PlanBook(); revision=stored?.revision ?? 0; editors=loaded; ready=true
    }
    private func available() throws {
        guard ready, !saving, pending == nil else { throw StorageError.invalidRequest }
    }
    public func open(target:DraftTarget,kindID:String) throws -> PlanEditor {
        try available()
        guard let day=target.localDate, target.tripID != nil else { throw StorageError.invalidRequest }
        if let existing=activeDrafts().last(where:{$0.target == target && ($0.target.targetID == nil || $0.basePlan == book.plans.first(where:{$0.id == target.targetID}))}) { return existing }
        let input:PlanInput
        if let planID=target.targetID {
            guard let plan=book.plans.first(where:{$0.id == planID && $0.tripID == target.tripID}) else { throw TripError.targetNotFound }
            input=plan.input
        } else { input=PlanInput(kindID:kindID,date:day,time:nil,storeName:"",address:"",activity:"",memo:"") }
        return PlanEditor(id:makeID(),revision:0,target:target,input:input,savedPlanID:nil,basePlan:book.plans.first{$0.id == target.targetID},attachments:[],pendingMedia:nil)
    }
    public func fork(_ editor:PlanEditor,target:DraftTarget) throws -> PlanEditor {
        try available()
        guard let day=target.localDate, target.tripID != nil, editor.target.targetID == nil, editor.pendingMedia == nil, (editor.attachments.isEmpty || editor.target.tripID == target.tripID) else { throw StorageError.invalidRequest }
        var input=editor.input; input.date=day
        return PlanEditor(id:makeID(),revision:0,target:target,input:input,savedPlanID:nil,basePlan:editor.basePlan,attachments:editor.attachments,pendingMedia:nil)
    }
    public func retargetEditingDraft(_ editor:PlanEditor,target:DraftTarget) throws -> PlanEditor {
        try available()
        guard editor.pendingMedia == nil, let planID=editor.target.targetID, target.targetID == planID,
              target.tripID == editor.target.tripID, target.sourceSignID == editor.target.sourceSignID,
              target.context == editor.target.context, let day=target.localDate else {throw StorageError.invalidRequest}
        var input=editor.input; input.date=day
        return PlanEditor(id:editor.id,revision:editor.revision,target:target,input:input,savedPlanID:nil,basePlan:editor.basePlan,attachments:editor.attachments,pendingMedia:editor.pendingMedia)
    }
    public func saveDraft(_ editor:PlanEditor) async throws -> PlanEditor {
        try available()
        guard editor.savedPlanID == nil, editor.revision == (editors[editor.id]?.revision ?? 0) else { throw StorageError.revisionConflict }
        var ids=book.draftIDs; if !ids.contains(editor.id) { ids.append(editor.id) }
        return try await commit(book:PlanBook(plans:book.plans,draftIDs:ids,trashedPlans:book.trashedPlans,representativePhotos:book.representativePhotos,pendingPhotoRemoval:book.pendingPhotoRemoval,lastSequence:book.lastSequence),draft:PlanDraftWrite(id:editor.id,revision:editor.revision,checkpoint:editor.checkpoint()))
    }
    public func savePlan(draftID:UUID,trip:Trip) async throws -> VisitPlan {
        try available()
        guard let editor=editors[draftID], editor.savedPlanID == nil, editor.pendingMedia == nil, editor.target.tripID == trip.id else { throw StorageError.invalidRequest }
        let plan:VisitPlan
        if let existingID=editor.target.targetID {
            guard let old=book.plans.first(where:{$0.id == existingID}) else { throw TripError.targetNotFound }
            guard editor.basePlan == old else {throw StorageError.revisionConflict}
            plan=try old.editing(editor.input,trip:trip)
        } else {
            let last=book.lastSequence
            guard last < Int64.max else { throw StorageError.invalidRequest }
            plan=try VisitPlan(id:makeID(),tripID:trip.id,sequence:last+1,input:editor.input,trip:trip)
        }
        var plans=book.plans.filter { $0.id != plan.id }; plans.append(plan)
        _ = try await commit(book:PlanBook(plans:plans,draftIDs:book.draftIDs,trashedPlans:book.trashedPlans,representativePhotos:book.representativePhotos,pendingPhotoRemoval:book.pendingPhotoRemoval,lastSequence:max(book.lastSequence,plan.sequence)),draft:PlanDraftWrite(id:editor.id,revision:editor.revision,checkpoint:editor.checkpoint(savedPlanID:plan.id)))
        return plan
    }
    public func retry() async throws -> PlanEditor {
        guard ready, !saving, let pending else { throw StorageError.invalidRequest }
        return try await save(pending)
    }
    private func commit(book:PlanBook,draft:PlanDraftWrite) async throws -> PlanEditor {
        let command=(makeID(),book,draft); pending=command
        return try await save(command)
    }
    private func save(_ command:(UUID,PlanBook,PlanDraftWrite)) async throws -> PlanEditor {
        saving=true; defer { saving=false }
        let result=try await store.commit(book:command.1,revision:revision,operationID:command.0,draft:command.2)
        guard result.checkpoint == command.1, result.revision == revision+1 else { throw StorageError.corruptRecord }
        let editor=try PlanEditor.decode(id:command.2.id,value:VersionedCheckpoint(revision:command.2.revision+1,checkpoint:command.2.checkpoint))
        book=result.checkpoint; revision=result.revision; editors[editor.id]=editor; pending=nil; return editor
    }
}
