#if DEBUG
import Foundation
import TravelCore

actor UITestPlanningStore:PlanningStore {
    let base:any PlanningStore
    let failAt:Int
    let onlyPlans:Bool
    let blockedMemo:String?
    let delay:UInt64
    var count=0
    init(base:any PlanningStore,failAt:Int,onlyPlans:Bool=false,blockedMemo:String?=nil,delay:UInt64=0) {self.base=base;self.failAt=failAt;self.onlyPlans=onlyPlans;self.blockedMemo=blockedMemo;self.delay=delay}
    func load() async throws -> VersionedCheckpoint<PlanBook>? {if delay>0 {try await Task.sleep(nanoseconds:delay)};return try await base.load()}
    func draft(id:UUID) async throws -> VersionedCheckpoint<DraftCheckpoint>? {try await base.draft(id:id)}
    func commit(book:PlanBook,revision:Int64,operationID:UUID,draft:PlanDraftWrite?) async throws -> VersionedCheckpoint<PlanBook> {
        if delay>0 {try await Task.sleep(nanoseconds:delay)}
        if let blockedMemo,let draft,case let .plan(data)=draft.checkpoint.payload,
           let body=try JSONSerialization.jsonObject(with:data) as? [String:Any],
           let input=body["input"] as? [String:Any],input["memo"] as? String == blockedMemo {throw StorageError.closed}
        let shouldCount:Bool
        if onlyPlans {let prior=try await base.load();shouldCount=book.plans != (prior?.checkpoint.plans ?? [])}
        else {shouldCount=true}
        if shouldCount {count+=1;if count == failAt {throw StorageError.closed}}
        return try await base.commit(book:book,revision:revision,operationID:operationID,draft:draft)
    }
}
actor UITestTravelStore:TravelStore {
    let base:any TravelStore
    let failAt:Int
    var count=0
    init(base:any TravelStore,failAt:Int) {self.base=base;self.failAt=failAt}
    func load(id:UUID) async throws -> VersionedCheckpoint<TravelCheckpoint>? {try await base.load(id:id)}
    func commit(id:UUID,expectedRevision:Int64,operationID:UUID,checkpoint:TravelCheckpoint) async throws -> VersionedCheckpoint<TravelCheckpoint> {
        count+=1;if count == failAt {throw StorageError.closed}
        return try await base.commit(id:id,expectedRevision:expectedRevision,operationID:operationID,checkpoint:checkpoint)
    }
}
actor UITestDiaryStore:DiaryStore {
    let base:any DiaryStore
    let failAt:Int
    let preparedPhotoOnly:Bool
    var count=0
    var failLoad:Bool
    init(base:any DiaryStore,failAt:Int,preparedPhotoOnly:Bool=false,failLoad:Bool=false) {self.base=base;self.failAt=failAt;self.preparedPhotoOnly=preparedPhotoOnly;self.failLoad=failLoad}
    func load() async throws -> VersionedCheckpoint<DiaryBook>? {if failLoad {failLoad=false;throw StorageError.closed};return try await base.load()}
    func draft(id:UUID) async throws -> VersionedCheckpoint<DraftCheckpoint>? {try await base.draft(id:id)}
    func commit(_ book:DiaryBook,revision:Int64,operationID:UUID,draft:PlanDraftWrite?) async throws -> VersionedCheckpoint<DiaryBook> {
        let prepared=draft?.checkpoint.pendingMedia == nil && !(draft?.checkpoint.attachments.isEmpty ?? true)
        if !preparedPhotoOnly || prepared {
            count+=1
            if count == failAt {print("KST_TEST_DIARY_FAILURE phase=\(prepared ? "prepared-photo":"checkpoint")");throw StorageError.closed}
        }
        return try await base.commit(book,revision:revision,operationID:operationID,draft:draft)
    }
}
#endif

#if DEBUG
actor UITestDeletionStorage:SnapshotStore {
    let base:any SnapshotStore
    private var failed=false
    init(base:any SnapshotStore) {self.base=base}
    func read(_ key:SnapshotKey) async throws -> StoredSnapshot? {try await base.read(key)}
    func commit(operationID:UUID,changes:[SnapshotMutation]) async throws -> CommitReceipt {
        if !failed {failed=true;throw StorageError.closed}
        return try await base.commit(operationID:operationID,changes:changes)
    }
}
#endif
