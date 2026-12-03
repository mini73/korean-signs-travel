import Foundation
import Testing
@testable import TravelCore

private enum PortFailure: Error { case write }
private actor FailingSnapshotStore: SnapshotStore {
    var writes = 0
    var reads = 0
    func read(_ key: SnapshotKey) async throws -> StoredSnapshot? { reads += 1; return nil }
    func commit(operationID: UUID, changes: [SnapshotMutation]) async throws -> CommitReceipt {
        writes += 1
        throw PortFailure.write
    }
}

@Test func sameFeaturePortPropagatesFakeFailureWithoutSuccessOrFallback() async throws {
    let fake = FailingSnapshotStore()
    let repo: any LearningStore = LearningRepository(storage: fake)
    let id = UUID()
    let candidate = LearningCheckpoint(events: Data("[]".utf8), progress: Data("{}".utf8), queue: Data("[]".utf8), session: Data("{}".utf8), undo: nil, studiedSignIDs: [])
    await #expect(throws: PortFailure.self) { try await repo.commit(id: id, expectedRevision: 0, operationID: UUID(), checkpoint: candidate) }
    #expect(await fake.writes == 1)
    #expect(try await repo.load(id: id) == nil)
    let query: any StudiedSignQuery = LearningHistoryQuery(storage: fake)
    #expect(try await query.studiedSignIDs(learningID: id).isEmpty)
    #expect(await fake.writes == 1)
}

@Test func incompleteLearningBundleIsRejectedBeforeStorage() async {
    let fake = FailingSnapshotStore()
    let candidate = LearningCheckpoint(events: Data("[]".utf8), progress: Data(), queue: Data("[]".utf8), session: Data("{}".utf8), undo: nil, studiedSignIDs: [])
    await #expect(throws: StorageError.invalidRequest) { try await LearningRepository(storage: fake).commit(id: UUID(), expectedRevision: 0, operationID: UUID(), checkpoint: candidate) }
    #expect(await fake.writes == 0)
}
