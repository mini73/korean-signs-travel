import Foundation
import CoreData
import Testing
import TravelCore
@testable import TravelInfrastructure

func temporaryStoreURL() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("kst-synthetic-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory.appendingPathComponent("test.sqlite")
}
private let key = SnapshotKey(scope: .learning, id: UUID(uuidString: "00000000-0000-0000-0000-000000000006")!)
private func change(_ bytes: String, revision: Int64 = 0, key: SnapshotKey = key) -> SnapshotMutation {
    SnapshotMutation(key: key, expectedRevision: revision, payload: Data(bytes.utf8))
}
private enum InjectedFailure: Error { case beforeSave }

@Test func sqliteCommitSurvivesClosingAndReopening() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let store = try CoreDataSnapshotStore(url: url)
    #expect(try await store.checkReadiness() == .ready)
    #expect(try await store.read(key) == nil)
    let saved = try await store.commit(operationID: UUID(), changes: [change("original")])
    #expect(saved.snapshots[0].revision == 1)
    try await store.close()
    let reopened = try CoreDataSnapshotStore(url: url)
    #expect(try await reopened.read(key) == saved.snapshots[0])
    try await reopened.close()
}

@Test func wholeTransactionRollsBackAndRetryCommitsOnce() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let seed = try CoreDataSnapshotStore(url: url)
    _ = try await seed.commit(operationID: UUID(), changes: [change("old")])
    try await seed.close()
    let failing = try CoreDataSnapshotStore(url: url, beforeSave: { throw InjectedFailure.beforeSave })
    let second = SnapshotKey(scope: .travel, id: UUID())
    let operation = UUID()
    let changes = [change("new", revision: 1), change("trip", key: second)]
    await #expect(throws: InjectedFailure.self) { try await failing.commit(operationID: operation, changes: changes) }
    #expect(try await failing.read(key)?.payload == Data("old".utf8))
    #expect(try await failing.read(second) == nil)
    try await failing.close()
    let good = try CoreDataSnapshotStore(url: url)
    let result = try await good.commit(operationID: operation, changes: changes)
    #expect(result.snapshots.count == 2)
    #expect(try await good.commit(operationID: operation, changes: changes) == result)
    try await good.close()
}

@Test func retryReturnsOriginalReceiptAndRejectsOperationReuse() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let store = try CoreDataSnapshotStore(url: url)
    let operation = UUID()
    let first = try await store.commit(operationID: operation, changes: [change("one")])
    _ = try await store.commit(operationID: UUID(), changes: [change("two", revision: 1)])
    #expect(try await store.commit(operationID: operation, changes: [change("one")]) == first)
    await #expect(throws: StorageError.operationMismatch) { try await store.commit(operationID: operation, changes: [change("tampered")]) }
    await #expect(throws: StorageError.revisionConflict) { try await store.commit(operationID: UUID(), changes: [change("stale")]) }
    #expect(try await store.read(key)?.payload == Data("two".utf8))
    try await store.close()
}

@Test func concurrentWritersCannotBothReplaceTheSameRevision() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let store = try CoreDataSnapshotStore(url: url)
    let successes = await withTaskGroup(of: Bool.self) { group in
        for i in 0..<8 { group.addTask { do { _ = try await store.commit(operationID: UUID(), changes: [change("\(i)")]); return true } catch { return false } } }
        var count = 0
        for await ok in group { if ok { count += 1 } }
        return count
    }
    #expect(successes == 1)
    #expect(try await store.read(key)?.revision == 1)
    try await store.close()
}

@Test func readOnlySQLiteSaveFailurePreservesOriginal() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let writer = try CoreDataSnapshotStore(url: url)
    _ = try await writer.commit(operationID: UUID(), changes: [change("old")])
    try await writer.close()
    let readonly = try CoreDataSnapshotStore(url: url, readOnly: true)
    await #expect(throws: (any Error).self) { try await readonly.commit(operationID: UUID(), changes: [change("new", revision: 1)]) }
    #expect(try await readonly.read(key)?.payload == Data("old".utf8))
    try await readonly.close()
}

@Test func corruptExistingFileIsNotDeletedOrRecreated() throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let bytes = Data("NOT A DATABASE — SYNTHETIC".utf8)
    try bytes.write(to: url)
    #expect(throws: (any Error).self) { try CoreDataSnapshotStore(url: url) }
    #expect(try Data(contentsOf: url) == bytes)
}

@Test func cancelledOrInvalidRequestNeverCommits() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let store = try CoreDataSnapshotStore(url: url)
    let task = Task {
        withUnsafeCurrentTask { $0?.cancel() }
        return try await store.commit(operationID: UUID(), changes: [change("cancelled")])
    }
    await #expect(throws: CancellationError.self) { try await task.value }
    await #expect(throws: StorageError.invalidRequest) { try await store.commit(operationID: UUID(), changes: [change("a"), change("b")]) }
    #expect(try await store.read(key) == nil)
    try await store.close()
}

@Test func emptySQLiteCanReopenAndDuplicateReceiptSurvivesRestart() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let empty = try CoreDataSnapshotStore(url: url)
    try await empty.close()
    let first = try CoreDataSnapshotStore(url: url)
    let id = UUID()
    let receipt = try await first.commit(operationID: id, changes: [change("once")])
    try await first.close()
    let second = try CoreDataSnapshotStore(url: url)
    #expect(try await second.commit(operationID: id, changes: [change("once")]) == receipt)
    #expect(try await second.read(key)?.revision == 1)
    try await second.close()
}

@Test func unsupportedModelVersionIsRejectedWithoutRewritingStore() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let first = try CoreDataSnapshotStore(url: url)
    _ = try await first.commit(operationID: UUID(), changes: [change("keep")])
    try await first.close()
    var metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: NSSQLiteStoreType, at: url, options: nil)
    metadata[NSStoreModelVersionIdentifiersKey] = ["FutureVersion"]
    try NSPersistentStoreCoordinator.setMetadata(metadata, forPersistentStoreOfType: NSSQLiteStoreType, at: url, options: nil)
    let before = try Data(contentsOf: url)
    #expect(throws: StorageError.unsupportedSchema) { try CoreDataSnapshotStore(url: url) }
    #expect(try Data(contentsOf: url) == before)
}

@Test func cancellationWhileWaitingToSaveRollsBackAllChanges() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let entered = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
    let store = try CoreDataSnapshotStore(url: url, beforeSave: {
        entered.signal()
        guard release.wait(timeout: .now() + 10) == .success else { throw InjectedFailure.beforeSave }
    })
    let task = Task { try await store.commit(operationID: UUID(), changes: [change("cancel-before-save")]) }
    let reachedSave = await withCheckedContinuation { continuation in
        DispatchQueue.global().async { continuation.resume(returning: entered.wait(timeout: .now() + 5) == .success) }
    }
    #expect(reachedSave)
    task.cancel()
    release.signal()
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(try await store.read(key) == nil)
    try await store.close()
}
