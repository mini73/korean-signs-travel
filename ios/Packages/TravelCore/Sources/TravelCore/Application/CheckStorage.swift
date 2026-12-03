import Foundation

public struct StorageCheck: Sendable, Equatable {
    public let id: UUID
    public let checkedAt: Date
    public let readiness: StorageReadiness
}

public struct CheckStorage: Sendable {
    private let storage: any StorageReadinessChecking
    private let now: @Sendable () -> Date
    private let makeID: @Sendable () -> UUID

    public init(
        storage: any StorageReadinessChecking,
        now: @escaping @Sendable () -> Date,
        makeID: @escaping @Sendable () -> UUID
    ) {
        self.storage = storage
        self.now = now
        self.makeID = makeID
    }

    public func run() async throws -> StorageCheck {
        try Task.checkCancellation()
        let readiness = try await storage.checkReadiness()
        try Task.checkCancellation()
        return StorageCheck(id: makeID(), checkedAt: now(), readiness: readiness)
    }
}
