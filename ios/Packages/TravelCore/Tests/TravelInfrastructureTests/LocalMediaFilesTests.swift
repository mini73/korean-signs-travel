import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

private enum MediaFailure: Error { case diskFull }

private func temporaryMediaRoot() throws -> URL {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("kst-media-synthetic-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return root
}

private func syntheticSource(in root: URL, named name: String = "source.jpg", bytes: Data = Data("synthetic-image-bytes".utf8)) throws -> URL {
    let source = root.appendingPathComponent(name)
    try bytes.write(to: source)
    return source
}

private func request(token: UUID = UUID()) -> MediaPreparationRequest {
    MediaPreparationRequest(tripID: UUID(), draftID: UUID(), revision: 3, token: token, mediaType: "image/jpeg")
}

@Test func preparesIndependentValidatedMediaAtStablePath() async throws {
    let root = try temporaryMediaRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    let source = try syntheticSource(in: root)
    let files = try LocalMediaFiles(root: root.appendingPathComponent("app-media"))

    let prepared = try await files.prepare(source: source, request: request())
    try FileManager.default.removeItem(at: source)

    #expect(prepared.reference.relativePath.hasPrefix("media/"))
    #expect(try await files.read(prepared.reference) == Data("synthetic-image-bytes".utf8))
    try await files.validate(prepared.reference)
}

@Test func checksumMismatchDoesNotDeleteStableMedia() async throws {
    let root = try temporaryMediaRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    let files = try LocalMediaFiles(root: root.appendingPathComponent("app-media"))
    let prepared = try await files.prepare(source: try syntheticSource(in: root), request: request())
    let stable = root.appendingPathComponent("app-media").appendingPathComponent(prepared.reference.relativePath)
    try Data("tampered".utf8).write(to: stable)

    await #expect(throws: MediaError.checksumMismatch) { try await files.validate(prepared.reference) }
    #expect(FileManager.default.fileExists(atPath: stable.path))
}

@Test func interruptedPreparationIsRecoveredAfterRelaunchWithoutTouchingStableMedia() async throws {
    let root = try temporaryMediaRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    let appRoot = root.appendingPathComponent("app-media")
    let stableFiles = try LocalMediaFiles(root: appRoot)
    let stable = try await stableFiles.prepare(source: try syntheticSource(in: root, named: "stable.jpg", bytes: Data("stable-bytes".utf8)), request: request())
    let source = try syntheticSource(in: root, named: "interrupted.jpg")
    let token = UUID()
    let failing = try LocalMediaFiles(root: appRoot, beforePromote: { throw MediaFailure.diskFull })

    await #expect(throws: MediaFailure.self) { try await failing.prepare(source: source, request: request(token: token)) }
    let restarted = try LocalMediaFiles(root: appRoot)
    let recovery = try await restarted.recoverPending()

    #expect(recovery.removedCandidateTokens == [token.uuidString])
    #expect(try await restarted.read(stable.reference) == Data("stable-bytes".utf8))
    try await restarted.validate(stable.reference)
    let secondRecovery = try await restarted.recoverPending()
    #expect(secondRecovery.removedCandidateTokens.isEmpty)
}

@Test func invalidRequestsAndMissingSourcesAreRejectedBeforeWriting() async throws {
    let root = try temporaryMediaRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    let files = try LocalMediaFiles(root: root.appendingPathComponent("app-media"))
    let invalid = MediaPreparationRequest(tripID: UUID(), draftID: UUID(), revision: -1, token: UUID(), mediaType: "image/jpeg")

    await #expect(throws: MediaError.invalidRequest) { try await files.prepare(source: root.appendingPathComponent("missing.jpg"), request: invalid) }
    #expect(try await files.recoverPending().removedCandidateTokens.isEmpty)
}

@Test func representativeJournalNeverClaimsExistingNormalFile() async throws {
    let root=try temporaryMediaRoot();defer {try? FileManager.default.removeItem(at:root)}
    let files=try LocalMediaFiles(root:root),source=try syntheticSource(in:root),token=UUID(),operation=request(token:token)
    let normal=try await files.prepare(source:source,request:operation)
    await #expect(throws:MediaError.destinationAlreadyExists) {try await files.preparePlanPhoto(source:source,request:operation)}
    try await files.recoverPlanCandidates(referenced:[])
    #expect(try await files.read(normal.reference) == Data("synthetic-image-bytes".utf8))
}
