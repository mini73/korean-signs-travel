#if DEBUG
import Foundation
import TravelCore

// Only installed for explicit UUID-isolated UI fixtures; never used by the release app.
actor UITestLearningStore: LearningStore {
    private let base: any LearningStore
    private let failAt: Int
    private var attempts = 0
    init(base: any LearningStore, failAt: Int) { self.base = base; self.failAt = failAt }
    func load(id: UUID) async throws -> VersionedCheckpoint<LearningCheckpoint>? { try await base.load(id: id) }
    func commit(id: UUID, expectedRevision: Int64, operationID: UUID, checkpoint: LearningCheckpoint) async throws -> VersionedCheckpoint<LearningCheckpoint> {
        attempts += 1
        if attempts == Int(ProcessInfo.processInfo.environment["KST_UI_TEST_DELAY_LEARNING_COMMIT"] ?? "") {
            try await Task.sleep(for: .seconds(8))
        }
        if attempts == failAt { throw StorageError.closed }
        return try await base.commit(id: id, expectedRevision: expectedRevision, operationID: operationID, checkpoint: checkpoint)
    }
}
#endif
