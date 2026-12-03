import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

@Test func lifecycleWritesKeepFuturePlansAndDiarySnapshotsByteForByte() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let store=try CoreDataSnapshotStore(url:url),catalogID=UUID(),planID=UUID(),diaryID=UUID()
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2026-11-02"),end:LocalDate("2026-11-04"),makeDayID:{UUID()})
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:1,input:PlanInput(kindID:"k",date:trip.endDate,time:nil,storeName:"Future",address:"",activity:"",memo:""),trip:trip)
    let photo=try MediaReference(relativePath:"media/"+UUID().uuidString,checksum:String(repeating:"a",count:64),byteCount:3,mediaType:"image/png")
    let record=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:"Keep",photos:[photo])
    let plans=PlanningRepository(storage:store,id:planID),diaries=DiaryRepository(storage:store,id:diaryID)
    _ = try await plans.commit(book:PlanBook(plans:[plan]),revision:0,operationID:UUID(),draft:nil)
    _ = try await diaries.commit(DiaryBook(records:[record]),revision:0,operationID:UUID())
    let keys=[SnapshotKey(scope:.travel,id:planID),SnapshotKey(scope:.travel,id:diaryID)]
    let before=[try await store.read(keys[0]),try await store.read(keys[1])]
    let repository=TripCatalogRepository(travel:TravelRepository(storage:store))
    let catalog=try TripCatalog().adding(trip)
    _ = try await repository.commit(id:catalogID,expectedRevision:0,operationID:UUID(),catalog:catalog)
    let extended=try catalog.extending(tripID:trip.id,to:trip.endDate.adding(days:1),makeDayID:{UUID()})
    _ = try await repository.commit(id:catalogID,expectedRevision:1,operationID:UUID(),catalog:extended)
    let completed=try extended.completing(tripID:trip.id,at:Instant(Date(timeIntervalSince1970:1793628000)))
    let operationID=UUID()
    let first=try await repository.commit(id:catalogID,expectedRevision:2,operationID:operationID,catalog:completed)
    #expect(try await repository.commit(id:catalogID,expectedRevision:2,operationID:operationID,catalog:completed) == first)
    #expect(try await store.read(keys[0]) == before[0])
    #expect(try await store.read(keys[1]) == before[1])
    try await store.close()
    let reopened=try CoreDataSnapshotStore(url:url)
    #expect(try await reopened.read(keys[0]) == before[0]);#expect(try await reopened.read(keys[1]) == before[1])
    try await reopened.close()
}
