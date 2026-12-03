import Foundation

public struct DiaryRecord: Codable, Sendable, Equatable {
    public let id:UUID
    public let tripID:UUID
    public let date:LocalDate
    public let planID:UUID?
    public let text:String
    public let photos:[MediaReference]
    public let rotations:[String:Int]

    public init(id:UUID,trip:Trip,date:LocalDate,plan:VisitPlan?=nil,text:String="",photos:[MediaReference]=[]) throws {
        guard try trip.calendar.contains(date),plan == nil || plan?.tripID == trip.id else {throw StorageError.invalidRequest}
        self.id=id;tripID=trip.id;self.date=date;planID=plan?.id;self.text=text;self.photos=photos;rotations=[:]
        try validate()
    }
    private init(id:UUID,tripID:UUID,date:LocalDate,planID:UUID?,text:String,photos:[MediaReference],rotations:[String:Int]) throws {
        self.id=id;self.tripID=tripID;self.date=date;self.planID=planID;self.text=text;self.photos=photos;self.rotations=rotations
        try validate()
    }
    public func editing(text:String,photos:[MediaReference]) throws -> DiaryRecord {
        try DiaryRecord(id:id,tripID:tripID,date:date,planID:planID,text:text,photos:photos,rotations:rotations.filter{key,_ in photos.contains{$0.relativePath == key}})
    }
    public func rotatingPhoto(at index:Int) throws -> DiaryRecord {
        guard photos.indices.contains(index) else {throw StorageError.invalidRequest}
        var next=rotations;let key=photos[index].relativePath;next[key]=((next[key] ?? 0)+1)%4
        return try DiaryRecord(id:id,tripID:tripID,date:date,planID:planID,text:text,photos:photos,rotations:next)
    }
    private func validate() throws {
        guard rotations.allSatisfy({key,value in (0...3).contains(value) && photos.contains{$0.relativePath == key}}) else {throw StorageError.invalidRequest}
        try photos.forEach{try $0.validate()}
        guard Set(photos.map(\.relativePath)).count == photos.count else {throw StorageError.invalidRequest}
    }
    public var hasContent:Bool {!text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || !photos.isEmpty}
    var owner:String {tripID.uuidString + (planID.map{":visit:"+$0.uuidString} ?? ":day:"+date.description)}
    public init(from decoder:any Decoder) throws {
        try rejectUnknownTripFields(decoder,allowed:["id","tripID","date","planID","text","photos","rotations"])
        let c=try decoder.container(keyedBy:CodingKeys.self)
        try self.init(id:c.decode(UUID.self,forKey:.id),tripID:c.decode(UUID.self,forKey:.tripID),date:c.decode(LocalDate.self,forKey:.date),planID:c.decodeIfPresent(UUID.self,forKey:.planID),text:c.decode(String.self,forKey:.text),photos:c.decode([MediaReference].self,forKey:.photos),rotations:c.decodeIfPresent([String:Int].self,forKey:.rotations) ?? [:])
    }
}

public struct DiaryBook: Codable, Sendable, Equatable {
    public let schemaVersion:Int
    public let records:[DiaryRecord]
    public let draftIDs:[UUID]
    public let deletedPlans:[DeletedPlanSource]
    public init(records:[DiaryRecord]=[],draftIDs:[UUID]=[],deletedPlans:[DeletedPlanSource]=[]) throws {
        schemaVersion=1;self.records=records;self.draftIDs=draftIDs;self.deletedPlans=deletedPlans;try validate()
    }
    private func validate() throws {
        guard schemaVersion == 1 else {throw StorageError.unsupportedSchema}
        guard Set(deletedPlans.map(\.planID)).count == deletedPlans.count, Set(draftIDs).count == draftIDs.count, records.allSatisfy(\.hasContent),Set(records.map(\.id)).count == records.count,Set(records.map(\.owner)).count == records.count else {throw StorageError.invalidRequest}
        let sources=Dictionary(uniqueKeysWithValues:deletedPlans.map{($0.planID,$0.tripID)})
        for record in records {if let planID=record.planID,let owner=sources[planID],owner != record.tripID {throw StorageError.corruptRecord}}
    }
    public func records(tripID:UUID,date:LocalDate)->[DiaryRecord] {records.filter{$0.tripID == tripID && $0.date == date}}
    public func saving(_ record:DiaryRecord) throws -> DiaryBook {
        if let old=records.first(where:{$0.id == record.id}) {
            guard old.tripID == record.tripID,old.date == record.date,old.planID == record.planID else {throw StorageError.invalidRequest}
        }
        var next=records
        if let index=next.firstIndex(where:{$0.id == record.id}) {next[index]=record} else {next.append(record)}
        return try DiaryBook(records:next,draftIDs:draftIDs,deletedPlans:deletedPlans)
    }
    public init(from decoder:any Decoder) throws {
        try rejectUnknownTripFields(decoder,allowed:["schemaVersion","records","draftIDs","deletedPlans"])
        let c=try decoder.container(keyedBy:CodingKeys.self)
        schemaVersion=try c.decode(Int.self,forKey:.schemaVersion);records=try c.decode([DiaryRecord].self,forKey:.records);draftIDs=try c.decodeIfPresent([UUID].self,forKey:.draftIDs) ?? [];deletedPlans=try c.decodeIfPresent([DeletedPlanSource].self,forKey:.deletedPlans) ?? [];try validate()
    }
}

public protocol DiaryStore:Sendable {
    func load() async throws -> VersionedCheckpoint<DiaryBook>?
    func draft(id:UUID) async throws -> VersionedCheckpoint<DraftCheckpoint>?
    func commit(_ book:DiaryBook,revision:Int64,operationID:UUID,draft:PlanDraftWrite?) async throws -> VersionedCheckpoint<DiaryBook>
}
public extension DiaryStore {
    func commit(_ book:DiaryBook,revision:Int64,operationID:UUID) async throws -> VersionedCheckpoint<DiaryBook> {
        try await commit(book,revision:revision,operationID:operationID,draft:nil)
    }
}
public struct DiaryRepository:DiaryStore {
    private let storage:any SnapshotStore
    private let id:UUID
    public init(storage:any SnapshotStore,id:UUID) {self.storage=storage;self.id=id}
    public func load() async throws -> VersionedCheckpoint<DiaryBook>? {
        guard let saved=try await TravelRepository(storage:storage).load(id:id) else {return nil}
        return VersionedCheckpoint(revision:saved.revision,checkpoint:try JSONDecoder().decode(DiaryBook.self,from:saved.checkpoint.graph))
    }
    public func draft(id:UUID) async throws -> VersionedCheckpoint<DraftCheckpoint>? {try await DraftRepository(storage:storage).load(id:id)}
    public func commit(_ book:DiaryBook,revision:Int64,operationID:UUID,draft:PlanDraftWrite?) async throws -> VersionedCheckpoint<DiaryBook> {
        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        let key=SnapshotKey(scope:.travel,id:id)
        var changes=[SnapshotMutation(key:key,expectedRevision:revision,payload:try encoder.encode(TravelCheckpoint(graph:encoder.encode(book))))]
        if let draft {
            guard book.draftIDs.contains(draft.id) else {throw StorageError.invalidRequest}
            try draft.checkpoint.validate()
            changes.append(SnapshotMutation(key:SnapshotKey(scope:.draft,id:draft.id),expectedRevision:draft.revision,payload:try encoder.encode(draft.checkpoint)))
        }
        let receipt=try await storage.commit(operationID:operationID,changes:changes)
        guard receipt.operationID == operationID,receipt.snapshots.count == changes.count else {throw StorageError.corruptRecord}
        for change in changes {
            guard let saved=receipt.snapshots.first(where:{$0.key == change.key}),saved.revision == change.expectedRevision+1,saved.payload == change.payload else {throw StorageError.corruptRecord}
        }
        return VersionedCheckpoint(revision:revision+1,checkpoint:book)
    }
}
