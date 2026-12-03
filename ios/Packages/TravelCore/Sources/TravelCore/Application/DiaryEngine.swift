import Foundation

private struct DiaryDraftBody:Codable {
    let record:DiaryRecord
    let base:DiaryRecord?
    let saved:Bool
    init(record:DiaryRecord,base:DiaryRecord?,saved:Bool) {self.record=record;self.base=base;self.saved=saved}
    init(from decoder:any Decoder) throws {
        try rejectUnknownTripFields(decoder,allowed:["record","base","saved"])
        let c=try decoder.container(keyedBy:CodingKeys.self)
        record=try c.decode(DiaryRecord.self,forKey:.record);base=try c.decodeIfPresent(DiaryRecord.self,forKey:.base);saved=try c.decode(Bool.self,forKey:.saved)
    }
}
public struct DiaryEditor:Sendable,Equatable {
    public let id:UUID
    public let revision:Int64
    public var record:DiaryRecord
    let base:DiaryRecord?
    public let saved:Bool
    public let pendingMedia:DraftMediaPreparation?
    func checkpoint(saved:Bool) throws -> DraftCheckpoint {
        let target=try DraftTarget(context:record.planID == nil ? .dayDiary:.visitDiary,tripID:record.tripID,localDate:record.date,sourceSignID:nil,targetID:record.id)
        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        let data=try encoder.encode(DiaryDraftBody(record:record,base:base,saved:saved))
        return try DraftCheckpoint(target:target,payload:record.planID == nil ? .dayDiary(data):.visitDiary(data),attachments:record.photos,pendingMedia:pendingMedia)
    }
    static func decode(id:UUID,value:VersionedCheckpoint<DraftCheckpoint>) throws -> DiaryEditor {
        let data:Data
        switch value.checkpoint.payload {case .dayDiary(let body),.visitDiary(let body):data=body;default:throw StorageError.corruptRecord}
        let body=try JSONDecoder().decode(DiaryDraftBody.self,from:data),target=value.checkpoint.target
        guard target.tripID == body.record.tripID,target.localDate == body.record.date,target.targetID == body.record.id,
              target.context == (body.record.planID == nil ? .dayDiary:.visitDiary),value.checkpoint.attachments == body.record.photos,
              body.base == nil || (body.base?.id == body.record.id && body.base?.owner == body.record.owner && body.base?.date == body.record.date) else {throw StorageError.corruptRecord}
        return DiaryEditor(id:id,revision:value.revision,record:body.record,base:body.base,saved:body.saved,pendingMedia:value.checkpoint.pendingMedia)
    }
}
public actor DiaryEngine {
    private let store:any DiaryStore
    private let makeID:@Sendable ()->UUID
    private var book=try! DiaryBook()
    private var revision:Int64=0
    private var editors:[UUID:DiaryEditor]=[:]
    private var ready=false
    private var writing=false
    private var pending:(UUID,DiaryBook,PlanDraftWrite)?
    public init(store:any DiaryStore,makeID:@escaping @Sendable ()->UUID) {self.store=store;self.makeID=makeID}
    public var hasPendingSave:Bool {pending != nil}
    public func snapshot()->DiaryBook {book}
    public func restore(reload:Bool=false) async throws {
        guard !writing,pending == nil else {throw StorageError.invalidRequest};if ready && !reload {return}
        writing=true;defer {writing=false}
        let stored=try await store.load();var loaded:[UUID:DiaryEditor]=[:]
        for id in stored?.checkpoint.draftIDs ?? [] {
            guard let value=try await store.draft(id:id) else {throw StorageError.corruptRecord}
            loaded[id]=try DiaryEditor.decode(id:id,value:value)
        }
        book=try stored?.checkpoint ?? DiaryBook();revision=stored?.revision ?? 0;editors=loaded;ready=true
    }
    public func activeDrafts()->[DiaryEditor] {
        book.draftIDs.compactMap{editors[$0]}.filter{!$0.saved && ($0.record.hasContent || $0.pendingMedia != nil) && editorBaseMatches($0)}
    }
    private func editorBaseMatches(_ editor:DiaryEditor)->Bool {editor.base == book.records.first(where:{$0.id == editor.record.id})}
    public func openDraft(id:UUID) throws -> DiaryEditor {
        try available();guard let editor=editors[id],!editor.saved,editor.base == book.records.first(where:{$0.id == editor.record.id}) else {throw TripError.targetNotFound};return editor
    }
    private func available() throws {guard ready,!writing,pending == nil else {throw StorageError.invalidRequest}}
    public func open(trip:Trip,date:LocalDate,plan:VisitPlan?=nil) throws -> DiaryEditor {
        try available()
        let existing=book.records.first{$0.tripID == trip.id && (plan == nil ? $0.planID == nil && $0.date == date:$0.planID == plan?.id)}
        let record=try existing ?? DiaryRecord(id:makeID(),trip:trip,date:date,plan:plan)
        return try open(record:record)
    }
    public func openSaved(id:UUID) throws -> DiaryEditor {
        try available();guard let record=book.records.first(where:{$0.id == id}) else {throw TripError.targetNotFound}
        return try open(record:record)
    }
    private func open(record:DiaryRecord) throws -> DiaryEditor {
        let base=book.records.first{$0.id == record.id}
        if let editor=book.draftIDs.reversed().compactMap({editors[$0]}).first(where:{!$0.saved && $0.record.owner == record.owner && $0.base == base}) {return editor}
        let editor=DiaryEditor(id:makeID(),revision:0,record:record,base:base,saved:false,pendingMedia:nil)
        editors[editor.id]=editor;return editor
    }
    public func beginPhoto(_ editor:DiaryEditor,token:UUID) async throws -> DiaryEditor {
        guard editor.pendingMedia == nil else {throw StorageError.invalidRequest}
        let next=DiaryEditor(id:editor.id,revision:editor.revision,record:editor.record,base:editor.base,saved:false,pendingMedia:DraftMediaPreparation(token:token,baseRevision:editor.revision+1))
        return try await checkpoint(next)
    }
    public func finishPhoto(_ editor:DiaryEditor,prepared:PreparedMedia) async throws -> DiaryEditor {
        guard prepared.request.tripID == editor.record.tripID,prepared.request.draftID == editor.id,
              prepared.request.revision == editor.revision,
              editor.pendingMedia == DraftMediaPreparation(token:prepared.request.token,baseRevision:editor.revision),
              !editor.record.photos.contains(prepared.reference) else {throw StorageError.staleDraftOperation}
        let record=try editor.record.editing(text:editor.record.text,photos:editor.record.photos+[prepared.reference])
        return try await checkpoint(DiaryEditor(id:editor.id,revision:editor.revision,record:record,base:editor.base,saved:false,pendingMedia:nil))
    }
    public func cancelPhoto(_ editor:DiaryEditor) async throws -> DiaryEditor {
        try await checkpoint(DiaryEditor(id:editor.id,revision:editor.revision,record:editor.record,base:editor.base,saved:false,pendingMedia:nil))
    }
    public func checkpoint(_ editor:DiaryEditor) async throws -> DiaryEditor {try await persist(editor,saved:false)}
    public func save(_ editor:DiaryEditor) async throws -> DiaryEditor {
        guard editor.pendingMedia == nil,editor.record.hasContent else {throw StorageError.invalidRequest}
        return try await persist(editor,saved:true)
    }
    private func persist(_ editor:DiaryEditor,saved:Bool) async throws -> DiaryEditor {
        try available()
        guard let original=editors[editor.id],original.record.id == editor.record.id,original.record.owner == editor.record.owner,original.record.date == editor.record.date else {throw StorageError.staleDraftOperation}
        guard !editor.saved,editor.revision == (editors[editor.id]?.revision ?? 0),editor.base == book.records.first(where:{$0.id == editor.record.id}) else {throw StorageError.revisionConflict}
        var ids=book.draftIDs;if !ids.contains(editor.id) {ids.append(editor.id)}
        let next=try DiaryBook(records:book.records,draftIDs:ids,deletedPlans:book.deletedPlans)
        let candidate=try saved ? next.saving(editor.record):next
        let command=(makeID(),candidate,PlanDraftWrite(id:editor.id,revision:editor.revision,checkpoint:try editor.checkpoint(saved:saved)))
        pending=command;return try await write(command)
    }
    public func retry() async throws -> DiaryEditor {
        guard ready,!writing,let pending else {throw StorageError.invalidRequest};return try await write(pending)
    }
    private func write(_ command:(UUID,DiaryBook,PlanDraftWrite)) async throws -> DiaryEditor {
        writing=true;defer {writing=false}
        let result=try await store.commit(command.1,revision:revision,operationID:command.0,draft:command.2)
        guard result.checkpoint == command.1,result.revision == revision+1 else {throw StorageError.corruptRecord}
        let editor=try DiaryEditor.decode(id:command.2.id,value:VersionedCheckpoint(revision:command.2.revision+1,checkpoint:command.2.checkpoint))
        book=result.checkpoint;revision=result.revision;editors[editor.id]=editor;pending=nil;return editor
    }
}
