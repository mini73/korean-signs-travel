public enum StorageReadiness: Sendable, Equatable {
    case notConfigured
    case ready
}

public protocol StorageReadinessChecking: Sendable {
    func checkReadiness() async throws -> StorageReadiness
}
