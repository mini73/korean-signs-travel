import Foundation

public struct QuizCompletion: Codable, Sendable, Equatable {
    public let run: QuizRun
    public let at: Instant
}
public actor QuizHistory {
    private let store: any QuizResultStore
    private let id: UUID
    private let makeID: @Sendable () -> UUID
    private var revision: Int64 = 0
    private var ready = false
    private var saving = false
    private var pending: (UUID, [QuizCompletion])?
    public private(set) var results: [QuizCompletion] = []
    public init(store: any QuizResultStore, id: UUID, makeID: @escaping @Sendable () -> UUID = { UUID() }) { self.store=store; self.id=id; self.makeID=makeID }
    public func restore() async throws -> [QuizCompletion] {
        guard !saving, pending == nil else { throw QuizError.busy }
        if ready { return results }
        saving=true; defer { saving=false }
        if let stored=try await store.load(id:id) {
            let decoded=try JSONDecoder().decode([QuizCompletion].self,from:stored.checkpoint.completedResults)
            guard decoded.count <= 20, Set(decoded.map { $0.run.id }).count == decoded.count, decoded.allSatisfy({ $0.run.complete }) else { throw StorageError.corruptRecord }
            try decoded.forEach { try $0.run.validateCompletion() }
            results=decoded; revision=stored.revision
        }
        ready=true; return results
    }
    public func save(_ run: QuizRun, at: Instant) async throws -> [QuizCompletion] {
        guard ready, !saving, pending == nil else { throw QuizError.busy }
        guard run.complete else { throw QuizError.invalid }
        if results.contains(where: { $0.run.id == run.id }) { return results }
        try run.validateCompletion()
        pending=(makeID(), Array((results + [QuizCompletion(run:run,at:at)]).suffix(20)))
        return try await retry()
    }
    public func retry() async throws -> [QuizCompletion] {
        guard !saving, let pending else { throw QuizError.busy }
        saving=true; defer { saving=false }
        let encoder=JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let checkpoint=QuizCheckpoint(completedResults:try encoder.encode(pending.1))
        let receipt=try await store.commit(id:id,expectedRevision:revision,operationID:pending.0,checkpoint:checkpoint)
        guard receipt.checkpoint == checkpoint, receipt.revision == revision+1 else { throw StorageError.corruptRecord }
        revision=receipt.revision; results=pending.1; self.pending=nil; return results
    }
}
