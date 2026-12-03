import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

private let draftID = UUID(uuidString: "00000000-0000-0000-0000-000000000009")!

private func document(_ value: String) -> Data { Data("{\"value\":\"\(value)\"}".utf8) }

private func planTarget(tripID: UUID? = UUID(), date: String? = "2024-02-29") throws -> DraftTarget {
    try DraftTarget(context: .learnPlan, tripID: tripID, localDate: try date.map(LocalDate.init), sourceSignID: "cafe", targetID: nil)
}

private func planDraft(token: UUID? = nil, target: DraftTarget? = nil) throws -> DraftCheckpoint {
    try DraftCheckpoint(target: target ?? planTarget(), payload: .plan(document("plan")), attachments: [], pendingMedia: token.map { DraftMediaPreparation(token: $0, baseRevision: 1) })
}

private func temporaryDraftMediaRoot() throws -> URL {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("kst-draft-media-synthetic-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return root
}

private func preparedMedia(in root: URL, draftID: UUID, tripID: UUID?, revision: Int64, token: UUID) async throws -> PreparedMedia {
    let source = root.appendingPathComponent("source.jpg")
    try Data("prepared-media-bytes".utf8).write(to: source)
    let files = try LocalMediaFiles(root: root.appendingPathComponent("app-media"))
    return try await files.prepare(source: source, request: MediaPreparationRequest(tripID: tripID, draftID: draftID, revision: revision, token: token, mediaType: "image/jpeg"))
}

@Test func detachedPlanDraftAndDiaryDraftsAreTypedAndPersistedSeparatelyFromTravelRecords() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let storage = try CoreDataSnapshotStore(url: url)
    let drafts = DraftRepository(storage: storage)
    let detached = try DraftTarget(context: .tripPlan, tripID: nil, localDate: nil, sourceSignID: nil, targetID: nil)
    let plan = try DraftCheckpoint(target: detached, payload: .plan(document("unassigned")), attachments: [], pendingMedia: nil)
    let saved = try await drafts.commit(id: draftID, expectedRevision: 0, operationID: UUID(), checkpoint: plan)
    #expect(saved.checkpoint.target.tripID == nil)
    #expect(saved.checkpoint.target.localDate == nil)
    let diaryID = UUID()
    let dayTarget = try DraftTarget(context: .dayDiary, tripID: UUID(), localDate: try LocalDate("2024-02-29"), sourceSignID: nil, targetID: nil)
    let day = try DraftCheckpoint(target: dayTarget, payload: .dayDiary(document("day")), attachments: [], pendingMedia: nil)
    let savedDay = try await drafts.commit(id: diaryID, expectedRevision: 0, operationID: UUID(), checkpoint: day)
    let visitID = UUID()
    let visitTarget = try DraftTarget(context: .visitDiary, tripID: dayTarget.tripID, localDate: dayTarget.localDate, sourceSignID: nil, targetID: UUID())
    let visit = try DraftCheckpoint(target: visitTarget, payload: .visitDiary(document("visit")), attachments: [], pendingMedia: nil)
    let savedVisit = try await drafts.commit(id: visitID, expectedRevision: 0, operationID: UUID(), checkpoint: visit)
    try await storage.close()

    let reopened = try CoreDataSnapshotStore(url: url)
    let reopenedDrafts = DraftRepository(storage: reopened)
    #expect(try await reopenedDrafts.load(id: draftID) == saved)
    #expect(try await reopenedDrafts.load(id: diaryID) == savedDay)
    #expect(try await reopenedDrafts.load(id: visitID) == savedVisit)

    let tripRecord = try await TravelRepository(storage: reopened).commit(id: draftID, expectedRevision: 0, operationID: UUID(), checkpoint: TravelCheckpoint(graph: document("travel")))
    #expect(try await reopenedDrafts.load(id: draftID) == saved)
    #expect(try await TravelRepository(storage: reopened).load(id: draftID) == tripRecord)
    try await reopened.close()
}

@Test func lateMediaResultCannotApplyToReplacedDraftTarget() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let mediaRoot = try temporaryDraftMediaRoot()
    defer { try? FileManager.default.removeItem(at: mediaRoot) }
    let storage = try CoreDataSnapshotStore(url: url)
    let drafts = DraftRepository(storage: storage)
    let token = UUID()
    let first = try await drafts.commit(id: draftID, expectedRevision: 0, operationID: UUID(), checkpoint: planDraft(token: token))
    let prepared = try await preparedMedia(in: mediaRoot, draftID: draftID, tripID: first.checkpoint.target.tripID, revision: first.revision, token: token)
    let replacementTarget = try planTarget(date: "2024-03-01")
    let replacement = try DraftCheckpoint(target: replacementTarget, payload: .plan(document("replacement")), attachments: [], pendingMedia: nil)
    let current = try await drafts.commit(id: draftID, expectedRevision: first.revision, operationID: UUID(), checkpoint: replacement)

    await #expect(throws: StorageError.staleDraftOperation) {
        try await drafts.applyPreparedMedia(id: draftID, expectedRevision: current.revision, operationID: UUID(), completion: DraftMediaCompletion(prepared: prepared))
    }
    #expect(try await drafts.load(id: draftID) == current)
    try await storage.close()
}

@Test func matchingMediaResultAttachesOnlyToOriginalDraftCheckpoint() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let mediaRoot = try temporaryDraftMediaRoot()
    defer { try? FileManager.default.removeItem(at: mediaRoot) }
    let storage = try CoreDataSnapshotStore(url: url)
    let drafts = DraftRepository(storage: storage)
    let token = UUID()
    let initial = try await drafts.commit(id: draftID, expectedRevision: 0, operationID: UUID(), checkpoint: planDraft(token: token))
    let prepared = try await preparedMedia(in: mediaRoot, draftID: draftID, tripID: initial.checkpoint.target.tripID, revision: initial.revision, token: token)
    let result = try await drafts.applyPreparedMedia(id: draftID, expectedRevision: initial.revision, operationID: UUID(),
        completion: DraftMediaCompletion(prepared: prepared))

    #expect(result.revision == 2)
    #expect(result.checkpoint.attachments == [prepared.reference])
    #expect(result.checkpoint.pendingMedia == nil)
    try await storage.close()
}

@Test func mismatchedPreparedOperationAndInvalidReferenceCannotMutateDraft() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let mediaRoot = try temporaryDraftMediaRoot()
    defer { try? FileManager.default.removeItem(at: mediaRoot) }
    let storage = try CoreDataSnapshotStore(url: url)
    let drafts = DraftRepository(storage: storage)
    let token = UUID()
    let initial = try await drafts.commit(id: draftID, expectedRevision: 0, operationID: UUID(), checkpoint: planDraft(token: token))
    let wrongDraft = try await preparedMedia(in: mediaRoot, draftID: UUID(), tripID: initial.checkpoint.target.tripID, revision: initial.revision, token: token)

    await #expect(throws: StorageError.staleDraftOperation) {
        try await drafts.applyPreparedMedia(id: draftID, expectedRevision: initial.revision, operationID: UUID(), completion: DraftMediaCompletion(prepared: wrongDraft))
    }
    let invalid = Data(#"{"relativePath":"media/00000000-0000-0000-0000-000000000010","checksum":"abc","byteCount":3,"mediaType":"image/jpeg"}"#.utf8)
    #expect(throws: MediaError.invalidRequest) { try JSONDecoder().decode(MediaReference.self, from: invalid) }
    #expect(try await drafts.load(id: draftID) == initial)
    try await storage.close()
}

@Test func mixedDraftKindsAndInvalidContextsAreRejectedBeforeStorage() async throws {
    let url = try temporaryStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let storage = try CoreDataSnapshotStore(url: url)
    let drafts = DraftRepository(storage: storage)
    let plan = try planTarget()

    #expect(throws: StorageError.invalidRequest) { try DraftCheckpoint(target: plan, payload: .dayDiary(document("wrong-kind")), attachments: [], pendingMedia: nil) }
    #expect(throws: StorageError.invalidRequest) { try DraftTarget(context: .dayDiary, tripID: nil, localDate: nil, sourceSignID: nil, targetID: nil) }
    #expect(try await drafts.load(id: draftID) == nil)
    try await storage.close()
}
