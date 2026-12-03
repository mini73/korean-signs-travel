import Foundation
import Testing
@testable import TravelCore

private let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)
private let fixedID = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!
private enum StorageFailure: Error { case unavailable }

private actor FakeStorage: StorageReadinessChecking {
    var failuresRemaining: Int
    var calls = 0
    let readiness: StorageReadiness

    init(_ readiness: StorageReadiness = .ready, failures: Int = 0) {
        self.readiness = readiness
        self.failuresRemaining = failures
    }

    func checkReadiness() async throws -> StorageReadiness {
        calls += 1
        if failuresRemaining > 0 {
            failuresRemaining -= 1
            throw StorageFailure.unavailable
        }
        return readiness
    }
}

private func makeCheck(_ storage: any StorageReadinessChecking) -> CheckStorage {
    CheckStorage(storage: storage, now: { fixedDate }, makeID: { fixedID })
}

@Test func injectedStorageClockAndRandomIDAreUsed() async throws {
    let storage = FakeStorage()
    let result = try await makeCheck(storage).run()
    #expect(result.readiness == .ready)
    #expect(result.checkedAt == fixedDate)
    #expect(result.id == fixedID)
    #expect(await storage.calls == 1)
}

@Test func unconfiguredStorageIsNotReportedAsReady() async throws {
    let result = try await makeCheck(FakeStorage(.notConfigured)).run()
    #expect(result.readiness == .notConfigured)
}

@Test func failurePropagatesAndSameUseCaseCanRetry() async throws {
    let storage = FakeStorage(failures: 1)
    let check = makeCheck(storage)
    await #expect(throws: StorageFailure.self) { try await check.run() }
    let result = try await check.run()
    #expect(result.readiness == .ready)
    #expect(await storage.calls == 2)
}

@Test func cancellationBeforeCheckDoesNotCallStorage() async {
    let storage = FakeStorage()
    let task = Task {
        withUnsafeCurrentTask { $0?.cancel() }
        return try await makeCheck(storage).run()
    }
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(await storage.calls == 0)
}

private struct CancellingStorage: StorageReadinessChecking {
    func checkReadiness() async throws -> StorageReadiness {
        withUnsafeCurrentTask { $0?.cancel() }
        return .ready
    }
}

@Test func cancellationDuringCheckCannotBecomeSuccess() async {
    let task = Task { try await makeCheck(CancellingStorage()).run() }
    await #expect(throws: CancellationError.self) { try await task.value }
}

@Test func separateCompositionsDoNotShareStorageOrGeneratedValues() async throws {
    let first = makeCheck(FakeStorage(.notConfigured))
    let otherDate = fixedDate.addingTimeInterval(86_400)
    let otherID = UUID(uuidString: "00000000-0000-0000-0000-000000000004")!
    let second = CheckStorage(storage: FakeStorage(), now: { otherDate }, makeID: { otherID })
    let a = try await first.run()
    let b = try await second.run()
    #expect(a.readiness == .notConfigured)
    #expect(b.readiness == .ready)
    #expect(a.checkedAt != b.checkedAt)
    #expect(a.id != b.id)
}
