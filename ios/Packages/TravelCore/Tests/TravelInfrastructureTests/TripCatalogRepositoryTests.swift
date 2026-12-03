import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

private enum TripSaveFailure: Error { case injected }

@Test func tripsPersistTogetherRetryOnceAndReopenWithoutCrossTripSelection() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let catalogID = UUID(), operation = UUID(), day = try LocalDate("2024-02-29")
    let first = try Trip.newKorean(id: UUID(), name: "A", start: day, end: day.adding(days: 2), makeDayID: { UUID() })
    let second = try Trip.newKorean(id: UUID(), name: "B", start: day, end: day, makeDayID: { UUID() })
    let seed = try CoreDataSnapshotStore(url: url)
    let original = try await TripCatalogRepository(travel: TravelRepository(storage: seed)).commit(id: catalogID, expectedRevision: 0, operationID: UUID(), catalog: TripCatalog().adding(first))
    try await seed.close()
    let failing = try CoreDataSnapshotStore(url: url, beforeSave: { throw TripSaveFailure.injected })
    let failedRepo = TripCatalogRepository(travel: TravelRepository(storage: failing))
    let candidate = try original.checkpoint.adding(second)
    await #expect(throws: TripSaveFailure.self) { try await failedRepo.commit(id: catalogID, expectedRevision: original.revision, operationID: operation, catalog: candidate) }
    #expect(try await failedRepo.load(id: catalogID) == original)
    try await failing.close()
    let live = try CoreDataSnapshotStore(url: url)
    let repo = TripCatalogRepository(travel: TravelRepository(storage: live))
    let saved = try await repo.commit(id: catalogID, expectedRevision: original.revision, operationID: operation, catalog: candidate)
    #expect(saved.revision == 2)
    #expect(try await repo.commit(id: catalogID, expectedRevision: original.revision, operationID: operation, catalog: candidate) == saved)
    await #expect(throws: StorageError.revisionConflict) { try await repo.commit(id: catalogID, expectedRevision: original.revision, operationID: UUID(), catalog: original.checkpoint) }
    try await live.close()
    let reopened = try CoreDataSnapshotStore(url: url)
    let loaded = try #require(try await TripCatalogRepository(travel: TravelRepository(storage: reopened)).load(id: catalogID))
    #expect(loaded == saved)
    #expect(loaded.checkpoint.trips.allSatisfy { $0.timeZoneID == "Asia/Seoul" })
    #expect(try loaded.checkpoint.select(tripID: second.id, date: day) == second.days[0])
    #expect(try loaded.checkpoint.select(tripID: first.id, date: day) == first.days[0])
    try await reopened.close()
}

@Test func unknownTravelGraphIsNotReplacedWithEmptyCatalog() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let storage = try CoreDataSnapshotStore(url: url)
    let travel = TravelRepository(storage: storage), id = UUID()
    let raw = try await travel.commit(id: id, expectedRevision: 0, operationID: UUID(), checkpoint: TravelCheckpoint(graph: Data(#"{"existingDiary":"keep"}"#.utf8)))
    await #expect(throws: (any Error).self) { try await TripCatalogRepository(travel: travel).load(id: id) }
    #expect(try await travel.load(id: id) == raw)
    try await storage.close()
}
