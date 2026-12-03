import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

private let documentID = UUID(uuidString: "00000000-0000-0000-0000-000000000007")!
private func learning(_ marker: String) -> LearningCheckpoint {
    LearningCheckpoint(events: Data("[\"\(marker)\"]".utf8), progress: Data("{\"count\":1}".utf8),
        queue: Data("[\"next\"]".utf8), session: Data("{\"card\":\"\(marker)\"}".utf8),
        undo: Data("{\"previous\":\"before\"}".utf8), studiedSignIDs: ["test-sign"])
}
private enum SaveFailure: Error { case injected }

@Test func learningFieldsRollbackTogetherThenRetryAndRequery() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let seed = try CoreDataSnapshotStore(url: url)
    let original = try await LearningRepository(storage: seed).commit(id: documentID, expectedRevision: 0, operationID: UUID(), checkpoint: learning("old"))
    try await seed.close()
    let failing = try CoreDataSnapshotStore(url: url, beforeSave: { throw SaveFailure.injected })
    let repo = LearningRepository(storage: failing)
    let operation = UUID(), candidate = learning("new")
    await #expect(throws: SaveFailure.self) { try await repo.commit(id: documentID, expectedRevision: 1, operationID: operation, checkpoint: candidate) }
    #expect(try await repo.load(id: documentID) == original)
    try await failing.close()
    let good = try CoreDataSnapshotStore(url: url)
    let live = LearningRepository(storage: good)
    let saved = try await live.commit(id: documentID, expectedRevision: 1, operationID: operation, checkpoint: candidate)
    #expect(saved.revision == 2)
    #expect(saved.checkpoint == candidate)
    #expect(try await live.commit(id: documentID, expectedRevision: 1, operationID: operation, checkpoint: candidate) == saved)
    try await good.close()
    let reopened = try CoreDataSnapshotStore(url: url)
    #expect(try await LearningRepository(storage: reopened).load(id: documentID) == saved)
    try await reopened.close()
}

@Test func quizTravelAndLearningUseIndependentNamespacesAndReadOnlyQuery() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let storage = try CoreDataSnapshotStore(url: url)
    let learn = LearningRepository(storage: storage), travel = TravelRepository(storage: storage), quiz = QuizRepository(storage: storage)
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Fixtures/legacy-learning-v1.json")
    let checkpoint = try JSONDecoder().decode(LearningCheckpoint.self, from: Data(contentsOf: fixture))
    let l = try await learn.commit(id: documentID, expectedRevision: 0, operationID: UUID(), checkpoint: checkpoint)
    let graph = Data(#"{"tripID":"synthetic","date":"2024-02-29","dayDiary":{"text":"test"},"visitDiary":{"planID":null,"sourcePlanID":"deleted-test"}}"#.utf8)
    let t = try await travel.commit(id: documentID, expectedRevision: 0, operationID: UUID(), checkpoint: TravelCheckpoint(graph: graph))
    let q = try await quiz.commit(id: documentID, expectedRevision: 0, operationID: UUID(), checkpoint: QuizCheckpoint(completedResults: Data("[]".utf8)))
    let query: any StudiedSignQuery = LearningHistoryQuery(storage: storage)
    #expect(try await query.studiedSignIDs(learningID: documentID) == ["a", "c"])
    #expect(try await learn.load(id: documentID) == l)
    _ = try await learn.commit(id: documentID, expectedRevision: 1, operationID: UUID(), checkpoint: learning("replacement"))
    #expect(try await travel.load(id: documentID) == t)
    #expect(try await quiz.load(id: documentID) == q)
    #expect(try await travel.load(id: documentID)?.checkpoint.graph == graph)
    try await storage.close()
}

@Test func malformedAndFutureCheckpointsAreErrorsNotEmptyState() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let storage = try CoreDataSnapshotStore(url: url)
    let repo = TravelRepository(storage: storage)
    await #expect(throws: StorageError.invalidRequest) {
        try await repo.commit(id: documentID, expectedRevision: 0, operationID: UUID(), checkpoint: TravelCheckpoint(graph: Data("not-json".utf8)))
    }
    #expect(try await repo.load(id: documentID) == nil)
    let raw = Data(#"{"schemaVersion":99,"graph":"e30="}"#.utf8)
    _ = try await storage.commit(operationID: UUID(), changes: [.init(key: .init(scope: .travel, id: documentID), expectedRevision: 0, payload: raw)])
    await #expect(throws: StorageError.unsupportedSchema) { try await repo.load(id: documentID) }
    try await storage.close()
}
