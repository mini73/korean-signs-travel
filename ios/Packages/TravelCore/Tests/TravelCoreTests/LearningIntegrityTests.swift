import Foundation
import Testing
@testable import TravelCore

@Test func learningRestoreRejectsUnknownMetadataAndForgedUndoProgress() async throws {
    let store = TestLearningStore(), engine = try newLearningEngine(store: store)
    _ = try await engine.restore()
    var state = try await engine.start(eligibleIDs: ["a", "b"], locale: "en")
    state = try await engine.reveal(token: #require(state.token))
    state = try await engine.rate(.know, token: #require(state.token))
    let original = try state.document.checkpoint()
    var metadata = try #require(JSONSerialization.jsonObject(with: original.session) as? [String: Any])
    metadata["futureState"] = ["mustKeep": true]
    let unknown = LearningCheckpoint(events: original.events, progress: original.progress, queue: original.queue,
        session: try JSONSerialization.data(withJSONObject: metadata), undo: original.undo, studiedSignIDs: original.studiedSignIDs)
    #expect(throws: StorageError.unsupportedSchema) { try LearningDocument.decode(unknown) }
    let undoData = try #require(original.undo)
    var undo = try #require(JSONSerialization.jsonObject(with: undoData) as? [String: Any])
    undo["previousProgress"] = ["streak": 12, "due": 100]
    let forged = LearningCheckpoint(events: original.events, progress: original.progress, queue: original.queue,
        session: original.session, undo: try JSONSerialization.data(withJSONObject: undo), studiedSignIDs: original.studiedSignIDs)
    #expect(throws: LearningError.invalidState) { try LearningDocument.decode(forged) }
}
