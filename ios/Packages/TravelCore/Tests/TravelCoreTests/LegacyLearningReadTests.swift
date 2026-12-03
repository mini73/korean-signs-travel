import Foundation
import Testing
@testable import TravelCore

private func legacyBytes() throws -> Data {
    try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Fixtures/legacy-learning-v1.json"))
}

private func legacyCheckpoint(_ edit: (inout [String: Any]) throws -> Void = { _ in }) throws -> LearningCheckpoint {
    var json = try JSONSerialization.jsonObject(with: legacyBytes()) as! [String: Any]
    try edit(&json)
    return try JSONDecoder().decode(LearningCheckpoint.self, from: JSONSerialization.data(withJSONObject: json))
}

private func editPayload(_ json: inout [String: Any], _ field: String, _ edit: (inout Any) -> Void) throws {
    var value = try JSONSerialization.jsonObject(with: Data(base64Encoded: json[field] as! String)!)
    edit(&value)
    json[field] = try JSONSerialization.data(withJSONObject: value).base64EncodedString()
}

@Test func legacyReadPreservesRepeatQueueClockReversalCancelledEventsAndUndo() throws {
    let bytes = try legacyBytes(), checkpoint = try legacyCheckpoint()
    let doc = try LearningDocument.decode(checkpoint)
    #expect(doc.events.map(\.sequence) == [1, 2, 3, 4])
    #expect(doc.events[2].cancelled)
    #expect(doc.events[1].at.date < doc.events[0].at.date)
    #expect(doc.run?.queue == ["d", "e", "f", "c", "g"])
    #expect(doc.run?.revealed == true)
    #expect(doc.undo?.previousRun.queue == ["c", "d", "e", "f", "g"])
    #expect(doc.progress["a"]?.streak == 2)
    #expect(try doc.checkpoint() == checkpoint)
    #expect(try LearningDocument.decode(doc.checkpoint()) == doc)
    #expect(try legacyBytes() == bytes)
}

private actor LegacySnapshotReader: SnapshotStore {
    let payload: Data
    var writes = 0
    init(_ payload: Data) { self.payload = payload }
    func read(_ key: SnapshotKey) -> StoredSnapshot? { .init(key: key, revision: 1, payload: payload) }
    func commit(operationID: UUID, changes: [SnapshotMutation]) throws -> CommitReceipt {
        writes += 1; throw StorageError.invalidRequest
    }
}

@Test func legacyStudiedQueryRejectsUnverifiedCachedIDsWithoutWriting() async throws {
    let checkpoint = try legacyCheckpoint { $0["studiedSignIDs"] = ["a", "b", "c"] }
    let store = LegacySnapshotReader(try JSONEncoder().encode(checkpoint))
    await #expect(throws: LearningError.invalidState) {
        try await LearningHistoryQuery(storage: store).studiedSignIDs(learningID: UUID())
    }
    #expect(await store.writes == 0)
}

@Test(arguments: ["outer", "events", "progress", "rating", "undo", "previousRun", "previousProgress", "previousRating"])
func legacyReadRejectsUnknownFieldsInsteadOfDroppingThem(location: String) throws {
    #expect(throws: StorageError.unsupportedSchema) {
        let checkpoint = try legacyCheckpoint { json in
            if location == "outer" { json["futurePolicy"] = 2; return }
            let field = location == "rating" ? "session" : ["previousRun", "previousProgress", "previousRating"].contains(location) ? "undo" : location
            try editPayload(&json, field) { value in
                if location == "events" {
                    var rows = value as! [[String: Any]]; rows[0]["futurePolicy"] = 2; value = rows
                } else {
                    var object = value as! [String: Any]
                    if location == "progress" {
                        var row = object["a"] as! [String: Any]; row["futurePolicy"] = 2; object["a"] = row
                    } else if location == "rating" {
                        var rows = object["ratings"] as! [[String: Any]]; rows[0]["futurePolicy"] = 2; object["ratings"] = rows
                    } else if location == "previousRun" || location == "previousRating" {
                        var run = object["previousRun"] as! [String: Any]
                        if location == "previousRun" { run["futurePolicy"] = 2 }
                        else { run["ratings"] = [["signID": "a", "value": "know", "futurePolicy": 2]] }
                        object["previousRun"] = run
                    } else if location == "previousProgress" {
                        object["previousProgress"] = ["streak": 0, "due": 1700000000, "futurePolicy": 2]
                    } else { object["futurePolicy"] = NSNull() }
                    value = object
                }
            }
        }
        _ = try LearningDocument.decode(checkpoint)
    }
}

@Test(arguments: ["outerVersion", "sessionVersion", "duplicateStudied", "duplicateEvent", "sequence", "progress", "queue", "studied", "undo"])
func legacyReadRejectsCorruptOrUnsupportedCheckpoint(kind: String) throws {
    #expect(throws: (any Error).self) {
        let checkpoint = try legacyCheckpoint { json in
            switch kind {
            case "outerVersion": json["schemaVersion"] = 2
            case "duplicateStudied": json["studiedSignIDs"] = ["a", "a", "c"]
            case "studied": json["studiedSignIDs"] = ["a", "b", "c"]
            default:
                let field = kind == "sessionVersion" ? "session" : ["duplicateEvent", "sequence"].contains(kind) ? "events" : kind
                try editPayload(&json, field) { value in
                    switch kind {
                    case "duplicateEvent", "sequence":
                        var rows = value as! [[String: Any]]
                        if kind == "duplicateEvent" { rows[1]["id"] = rows[0]["id"] }
                        else { rows[1]["sequence"] = 1 }
                        value = rows
                    case "progress": value = [String: Any]()
                    case "queue": value = ["d", "d"]
                    default:
                        var object = value as! [String: Any]
                        if kind == "sessionVersion" { object["schemaVersion"] = 2 }
                        else { object["eventID"] = "00000000-0000-0000-0000-000000000099" }
                        value = object
                    }
                }
            }
        }
        _ = try LearningDocument.decode(checkpoint)
    }
}

private actor LegacyReadStore: LearningStore {
    var value: VersionedCheckpoint<LearningCheckpoint>?
    var commits = 0
    init(_ checkpoint: LearningCheckpoint) { value = .init(revision: 7, checkpoint: checkpoint) }
    func replace(_ checkpoint: LearningCheckpoint?) { value = checkpoint.map { .init(revision: 7, checkpoint: $0) } }
    func load(id: UUID) -> VersionedCheckpoint<LearningCheckpoint>? { value }
    func commit(id: UUID, expectedRevision: Int64, operationID: UUID, checkpoint: LearningCheckpoint) -> VersionedCheckpoint<LearningCheckpoint> {
        commits += 1
        let result = VersionedCheckpoint(revision: expectedRevision + 1, checkpoint: checkpoint)
        value = result; return result
    }
}

@Test(arguments: [false, true])
func legacyFailedReloadBlocksStaleWritesUntilSuccessfulRead(missing: Bool) async throws {
    let original = try legacyCheckpoint(), store = LegacyReadStore(original)
    let engine = LearningEngine(store: store, id: UUID(), now: { try Instant(Date(timeIntervalSince1970: 1700000200)) }, makeID: { UUID() })
    let before = try await engine.restore()
    let invalid = LearningCheckpoint(events: Data("[]".utf8), progress: Data("{}".utf8), queue: Data("[]".utf8), session: Data("{}".utf8), undo: nil, studiedSignIDs: [])
    await store.replace(missing ? nil : invalid)
    await #expect(throws: (any Error).self) { try await engine.restore() }
    #expect(await engine.snapshot() == before)
    await #expect(throws: LearningError.notReady) { try await engine.resetLearning() }
    #expect(await store.commits == 0)
    await store.replace(original)
    #expect(try await engine.restore() == before)
    let undone = try await engine.undo(eventID: #require(before.document.undo).eventID)
    #expect(undone.document.events.last?.cancelled == true)
    #expect(undone.document.run == before.document.undo?.previousRun)
    #expect(undone.document.progress["c"] == nil)
    #expect(await store.commits == 1)
}
