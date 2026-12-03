import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

private enum ResetFailure: Error { case injected }
private let learningDocumentID = UUID(uuidString: "00000000-0000-0000-0000-000000000112")!
private func engine(_ storage: CoreDataSnapshotStore) -> LearningEngine {
    LearningEngine(store: LearningRepository(storage: storage), id: learningDocumentID,
        now: { try Instant(Date(timeIntervalSince1970: 1_700_000_000)) }, makeID: { UUID() })
}

@Test func readOnlyTravelRoundTripLeavesLearningCheckpointBytesAndUndoUnchanged() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let storage = try CoreDataSnapshotStore(url: url), app = engine(storage)
    _ = try await app.restore()
    var state = try await app.start(eligibleIDs: ["a", "b"], locale: "en")
    state = try await app.reveal(token: #require(state.token))
    state = try await app.rate(.know, token: #require(state.token))
    state = try await app.reveal(token: #require(state.token))
    let key = SnapshotKey(scope: .learning, id: learningDocumentID)
    let before = try await storage.read(key)
    let date = try LocalDate("2024-02-29")
    let trip = try Trip.newKorean(id: UUID(), name: "Synthetic trip", start: date, end: date, makeDayID: { UUID() })
    let catalog = try TripCatalog().adding(trip)
    #expect(try catalog.select(tripID: trip.id, date: date) == trip.days[0])
    #expect(try await app.restore() == state)
    #expect(try await storage.read(key) == before)
    let restored = engine(storage)
    #expect(try await restored.restore() == state)
    #expect(try await storage.read(key) == before)
    try await storage.close()
}

@Test func restartRestoresRevealedCardAndResetFailurePreservesAllNamespaces() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let seed = try CoreDataSnapshotStore(url: url), first = engine(seed)
    _ = try await first.restore()
    var state = try await first.start(eligibleIDs: ["a", "b"], locale: "en")
    state = try await first.reveal(token: #require(state.token))
    state = try await first.rate(.know, token: #require(state.token))
    state = try await first.reveal(token: #require(state.token))
    let protected = [StorageScope.travel, .quiz, .draft].map { scope in SnapshotMutation(key: .init(scope: scope, id: learningDocumentID), expectedRevision: 0, payload: Data("keep-\(scope.rawValue)".utf8)) }
    let receipt = try await seed.commit(operationID: UUID(), changes: protected)
    try await seed.close()
    let failing = try CoreDataSnapshotStore(url: url, beforeSave: { throw ResetFailure.injected })
    let failedEngine = engine(failing)
    #expect(try await failedEngine.restore() == state)
    await #expect(throws: ResetFailure.self) { try await failedEngine.resetLearning() }
    #expect(await failedEngine.snapshot() == state)
    #expect(try await LearningRepository(storage: failing).load(id: learningDocumentID)?.revision == state.revision)
    try await failing.close()
    let reopened = try CoreDataSnapshotStore(url: url), restored = engine(reopened)
    #expect(try await restored.restore() == state)
    let reset = try await restored.resetLearning()
    #expect(reset.document.events.isEmpty && reset.document.progress.isEmpty && reset.document.run == nil && reset.document.undo == nil)
    #expect(try await LearningHistoryQuery(storage: reopened).studiedSignIDs(learningID: learningDocumentID).isEmpty)
    for original in receipt.snapshots { #expect(try await reopened.read(original.key) == original) }
    try await reopened.close()
}

@Test func invalidLearningCheckpointDoesNotBecomeEmptyOrAcceptNewSession() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let storage = try CoreDataSnapshotStore(url: url)
    let repository = LearningRepository(storage: storage)
    let original = try await repository.commit(id: learningDocumentID, expectedRevision: 0, operationID: UUID(), checkpoint: LearningCheckpoint(events: Data("[]".utf8), progress: Data("{}".utf8), queue: Data("[]".utf8), session: Data("{}".utf8), undo: nil, studiedSignIDs: []))
    let app = engine(storage)
    await #expect(throws: (any Error).self) { try await app.restore() }
    await #expect(throws: LearningError.notReady) { try await app.start(eligibleIDs: ["a"], locale: "en") }
    #expect(try await repository.load(id: learningDocumentID) == original)
    try await storage.close()
}
