import Foundation

public struct LearningEvent: Codable, Sendable, Equatable {
    public let id: UUID
    public let runID: UUID
    public let signID: String
    public let value: SelfRating
    public let at: Instant
    public let sequence: Int64
    public var cancelled: Bool
}

public struct LearningUndo: Codable, Sendable, Equatable {
    public let eventID: UUID
    public let previousProgress: ReviewProgress?
    public let previousRun: LearningRun
    public let previousClockWarning: Bool
}

public struct LearningDocument: Sendable, Equatable {
    public var cycleStartAfterSequence: Int64 = 0
    public var locale = "en"
    public var events: [LearningEvent] = []
    public var progress: [String: ReviewProgress] = [:]
    public var run: LearningRun?
    public var undo: LearningUndo?
    public var clockMovedBack = false
    public init() {}
}

public struct LearningActionToken: Sendable, Equatable {
    public let revision: Int64
    public let runID: UUID
    public let signID: String
}

public struct LearningSnapshot: Sendable, Equatable {
    public let revision: Int64
    public let document: LearningDocument
    public var token: LearningActionToken? {
        guard let run = document.run, let signID = run.currentID else { return nil }
        return LearningActionToken(revision: revision, runID: run.id, signID: signID)
    }
}

private struct LearningSessionRecord: Codable {
    let schemaVersion: Int
    let locale: String
    let runID: UUID?
    let ratings: [RunRating]
    let revealed: Bool
    let clockMovedBack: Bool
    var cycleStartAfterSequence: Int64? = nil
}

extension LearningDocument {
    // The home preview and committed session share the same selection rule.
    public func nextBasicQueue(eligibleIDs: [String]) throws -> [String] {
        guard Set(eligibleIDs).count == eligibleIDs.count, eligibleIDs.allSatisfy({ !$0.isEmpty }) else { throw StorageError.invalidRequest }
        var latest: [String: LearningEvent] = [:]
        for event in events where !event.cancelled && event.sequence > cycleStartAfterSequence { latest[event.signID] = event }
        let again = eligibleIDs.filter { latest[$0]?.value == .again }.sorted {
            let a = latest[$0]!.sequence, b = latest[$1]!.sequence
            return a == b ? $0 < $1 : a < b
        }
        let fresh = eligibleIDs.filter { latest[$0] == nil }.sorted()
        return Array((again + fresh).prefix(10))
    }

    func checkpoint() throws -> LearningCheckpoint {
        try validate()
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]
        let session = LearningSessionRecord(schemaVersion: cycleStartAfterSequence > 0 ? 3 : (run?.policyVersion == 2 ? 2 : 1), locale: locale, runID: run?.id,
            ratings: run?.ratings ?? [], revealed: run?.revealed ?? false, clockMovedBack: clockMovedBack, cycleStartAfterSequence: cycleStartAfterSequence > 0 ? cycleStartAfterSequence : nil)
        return try LearningCheckpoint(events: e.encode(events), progress: e.encode(progress), queue: e.encode(run?.queue ?? []),
            session: e.encode(session), undo: undo.map { try e.encode($0) }, studiedSignIDs: Array(Set(events.filter { !$0.cancelled }.map(\.signID))))
    }

    static func decode(_ checkpoint: LearningCheckpoint) throws -> LearningDocument {
        try checkpoint.validate()
        guard let metadata = try JSONSerialization.jsonObject(with: checkpoint.session) as? [String: Any],
              Set(metadata.keys).isSubset(of: ["schemaVersion", "locale", "runID", "ratings", "revealed", "clockMovedBack", "cycleStartAfterSequence"]) else { throw StorageError.unsupportedSchema }
        let d = JSONDecoder()
        let session = try d.decode(LearningSessionRecord.self, from: checkpoint.session)
        guard [1, 2, 3].contains(session.schemaVersion) else { throw StorageError.unsupportedSchema }
        guard session.schemaVersion == 3 ? (session.cycleStartAfterSequence ?? 0) > 0 : metadata["cycleStartAfterSequence"] == nil else { throw LearningError.invalidState }
        var result = LearningDocument()
        result.cycleStartAfterSequence = session.cycleStartAfterSequence ?? 0
        result.locale = session.locale; result.clockMovedBack = session.clockMovedBack
        result.events = try d.decode([LearningEvent].self, from: checkpoint.events)
        result.progress = try d.decode([String: ReviewProgress].self, from: checkpoint.progress)
        let queue = try d.decode([String].self, from: checkpoint.queue)
        if let id = session.runID {
            var run = try LearningRun(id: id, locale: session.locale, queue: queue)
            run.policyVersion = session.schemaVersion == 3 ? 2 : session.schemaVersion
            run.ratings = session.ratings; run.revealed = session.revealed
            result.run = run
        } else if !queue.isEmpty || !session.ratings.isEmpty || session.revealed { throw LearningError.invalidState }
        result.undo = try checkpoint.undo.map { try d.decode(LearningUndo.self, from: $0) }
        try result.validate()
        guard Set(checkpoint.studiedSignIDs) == Set(result.events.filter { !$0.cancelled }.map(\.signID)) else { throw LearningError.invalidState }
        return result
    }

    func validate() throws {
        guard ContentLocale.targets.contains(locale), Set(events.map(\.id)).count == events.count else { throw LearningError.invalidState }
        var replay: [String: ReviewProgress] = [:], sequence: Int64 = 0
        var beforeLastProgress: ReviewProgress?
        for event in events {
            guard event.sequence > sequence, !event.signID.isEmpty else { throw LearningError.invalidState }
            sequence = event.sequence
            if event.id == events.last?.id { beforeLastProgress = replay[event.signID] }
            if !event.cancelled { replay[event.signID] = try ReviewRules.updated(replay[event.signID], rating: event.value, now: event.at) }
        }
        guard cycleStartAfterSequence >= 0,
              cycleStartAfterSequence == 0 || events.contains(where: { $0.sequence == cycleStartAfterSequence }),
              replay == progress else { throw LearningError.invalidState }
        if let run {
            guard [1, 2].contains(run.policyVersion) else { throw StorageError.unsupportedSchema }
            if cycleStartAfterSequence > 0 {
                guard run.policyVersion == 2, events.filter({ $0.runID == run.id }).allSatisfy({ $0.sequence > cycleStartAfterSequence }) else { throw LearningError.invalidState }
            }
            if run.policyVersion == 2 {
                let ids = run.ratings.map(\.signID) + run.queue
                guard Set(ids).count == ids.count else { throw LearningError.invalidState }
            }
            let ratings = events.filter { $0.runID == run.id && !$0.cancelled }.map { RunRating(signID: $0.signID, value: $0.value) }
            guard run.locale == locale, run.ratings == ratings, run.ratings.count + run.queue.count <= 10,
                  Set(run.queue).count == run.queue.count, run.queue.allSatisfy({ !$0.isEmpty }),
                  Set(ratings.map(\.signID)).allSatisfy({ id in ratings.filter { $0.signID == id }.count <= 2 }),
                  !(run.currentID == nil && run.revealed) else { throw LearningError.invalidState }
        }
        if let undo {
            guard let event = events.last, event.id == undo.eventID, !event.cancelled,
                  let current = run, current.currentID != nil, undo.previousRun.currentID == event.signID,
                  undo.previousRun.revealed, undo.previousRun.id == event.runID,
                  undo.previousProgress == beforeLastProgress else { throw LearningError.invalidState }
            var replayedRun = undo.previousRun
            try replayedRun.evaluate(event.value)
            replayedRun.revealed = current.revealed
            guard replayedRun == current else { throw LearningError.invalidState }
        }
    }
}

public actor LearningEngine {
    private let store: any LearningStore
    private let id: UUID
    private let now: @Sendable () throws -> Instant
    private let makeID: @Sendable () -> UUID
    private var document = LearningDocument()
    private var revision: Int64 = 0
    private var ready = false
    private var saving = false
    private var pending: (id: UUID, document: LearningDocument)?
    public var hasPendingSave: Bool { pending != nil }

    public init(store: any LearningStore, id: UUID, now: @escaping @Sendable () throws -> Instant, makeID: @escaping @Sendable () -> UUID) {
        self.store = store; self.id = id; self.now = now; self.makeID = makeID
    }
    public func snapshot() -> LearningSnapshot { LearningSnapshot(revision: revision, document: document) }

    public func restore() async throws -> LearningSnapshot {
        guard !saving, pending == nil else { throw LearningError.busy }
        ready = false
        saving = true; defer { saving = false }
        if let saved = try await store.load(id: id) {
            let decoded = try LearningDocument.decode(saved.checkpoint)
            document = decoded; revision = saved.revision
        } else if revision > 0 {
            throw StorageError.corruptRecord
        }
        ready = true
        return snapshot()
    }

    public func start(eligibleIDs: [String], locale: String) async throws -> LearningSnapshot {
        try canChange()
        if document.run?.currentID != nil { return snapshot() }
        let queue = try document.nextBasicQueue(eligibleIDs: eligibleIDs)
        guard !queue.isEmpty else { throw LearningError.unavailable }
        var candidate = document
        candidate.locale = locale; candidate.undo = nil
        candidate.run = try LearningRun(id: makeID(), locale: locale, queue: queue)
        candidate.run?.policyVersion = 2
        return try await commit(candidate)
    }

    public func reveal(token: LearningActionToken) async throws -> LearningSnapshot {
        try check(token)
        if document.run?.revealed == true { return snapshot() }
        var candidate = document; candidate.run?.revealed = true
        return try await commit(candidate)
    }

    public func rate(_ value: SelfRating, token: LearningActionToken, zoomed: Bool = false) async throws -> LearningSnapshot {
        try check(token)
        guard !zoomed, var run = document.run, run.revealed else { throw LearningError.notReady }
        let previousRun = run, instant = try now()
        let previousSequence = document.events.last?.sequence ?? 0
        guard previousSequence < Int64.max else { throw LearningError.invalidState }
        try run.evaluate(value)
        let event = LearningEvent(id: makeID(), runID: token.runID, signID: token.signID, value: value, at: instant,
                                  sequence: previousSequence + 1, cancelled: false)
        var candidate = document
        candidate.run = run; candidate.events.append(event)
        candidate.progress[token.signID] = try ReviewRules.updated(document.progress[token.signID], rating: value, now: instant)
        candidate.clockMovedBack = document.events.last.map { instant.date < $0.at.date } ?? false
        candidate.undo = run.currentID == nil ? nil : LearningUndo(eventID: event.id, previousProgress: document.progress[token.signID],
            previousRun: previousRun, previousClockWarning: document.clockMovedBack)
        return try await commit(candidate)
    }

    public func applyLanguage(_ locale: String, eligibleIDs: [String], availableLocales: Set<String>) async throws -> LearningSnapshot {
        try canChange()
        guard ContentLocale.targets.contains(locale), availableLocales.contains(locale) else { throw LearningError.unavailable }
        guard Set(eligibleIDs).count == eligibleIDs.count, eligibleIDs.allSatisfy({ !$0.isEmpty }) else { throw StorageError.invalidRequest }
        if locale == document.locale { return snapshot() }
        var candidate = document
        candidate.locale = locale; candidate.undo = nil
        if var run = candidate.run {
            let previous = run.currentID, eligible = Set(eligibleIDs)
            run.locale = locale; run.queue = run.queue.filter { eligible.contains($0) }
            if run.currentID != previous || run.currentID == nil { run.revealed = false }
            candidate.run = run
        }
        return try await commit(candidate)
    }

    public func endSession() async throws -> LearningSnapshot {
        try canChange()
        guard document.run != nil else { throw LearningError.notReady }
        var candidate = document
        candidate.run?.queue = []; candidate.run?.revealed = false; candidate.undo = nil
        return try await commit(candidate)
    }

    public func startNewCycle(eligibleIDs: [String]) async throws -> LearningSnapshot {
        try canChange()
        guard Set(eligibleIDs).count == eligibleIDs.count, eligibleIDs.allSatisfy({ !$0.isEmpty }) else { throw StorageError.invalidRequest }
        guard document.canStartNewCycle(eligibleIDs: eligibleIDs) else { throw LearningError.unavailable }
        var candidate = document
        candidate.cycleStartAfterSequence = document.events.last!.sequence
        candidate.run = nil; candidate.undo = nil
        return try await commit(candidate)
    }

    public func resetLearning() async throws -> LearningSnapshot {
        try canChange()
        var empty = LearningDocument(); empty.locale = document.locale
        return try await commit(empty)
    }

    public func undo(eventID: UUID) async throws -> LearningSnapshot {
        try canChange()
        guard let undo = document.undo, undo.eventID == eventID,
              let last = document.events.last, last.id == eventID, !last.cancelled else { throw LearningError.staleAction }
        var candidate = document
        candidate.events[candidate.events.count - 1].cancelled = true
        candidate.progress[last.signID] = undo.previousProgress
        candidate.run = undo.previousRun; candidate.clockMovedBack = undo.previousClockWarning; candidate.undo = nil
        return try await commit(candidate)
    }

    public func retry() async throws -> LearningSnapshot {
        guard ready, !saving, let pending else { throw LearningError.notReady }
        return try await save(pending)
    }

    private func canChange() throws {
        guard ready else { throw LearningError.notReady }
        guard !saving, pending == nil else { throw LearningError.busy }
    }
    private func check(_ token: LearningActionToken) throws {
        try canChange()
        guard snapshot().token == token else { throw LearningError.staleAction }
    }
    private func commit(_ candidate: LearningDocument) async throws -> LearningSnapshot {
        try candidate.validate()
        let command = (id: makeID(), document: candidate)
        pending = command
        return try await save(command)
    }
    private func save(_ command: (id: UUID, document: LearningDocument)) async throws -> LearningSnapshot {
        saving = true; defer { saving = false }
        let encoded = try command.document.checkpoint()
        let saved = try await store.commit(id: id, expectedRevision: revision, operationID: command.id, checkpoint: encoded)
        guard saved.checkpoint == encoded, saved.revision == revision + 1 else { throw StorageError.corruptRecord }
        document = command.document; revision = saved.revision; pending = nil
        return snapshot()
    }
}

extension LearningEvent {
    public init(from decoder: any Decoder) throws {
        try rejectUnknownTripFields(decoder, allowed: ["id", "runID", "signID", "value", "at", "sequence", "cancelled"])
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        runID = try values.decode(UUID.self, forKey: .runID)
        signID = try values.decode(String.self, forKey: .signID)
        value = try values.decode(SelfRating.self, forKey: .value)
        at = try values.decode(Instant.self, forKey: .at)
        sequence = try values.decode(Int64.self, forKey: .sequence)
        cancelled = try values.decode(Bool.self, forKey: .cancelled)
    }
}

extension LearningUndo {
    public init(from decoder: any Decoder) throws {
        try rejectUnknownTripFields(decoder, allowed: ["eventID", "previousProgress", "previousRun", "previousClockWarning"])
        let values = try decoder.container(keyedBy: CodingKeys.self)
        eventID = try values.decode(UUID.self, forKey: .eventID)
        previousProgress = try values.decodeIfPresent(ReviewProgress.self, forKey: .previousProgress)
        previousRun = try values.decode(LearningRun.self, forKey: .previousRun)
        previousClockWarning = try values.decode(Bool.self, forKey: .previousClockWarning)
    }
}

extension LearningDocument {
    public func canStartNewCycle(eligibleIDs: [String]) -> Bool {
        guard run?.currentID == nil, !eligibleIDs.isEmpty else { return false }
        var latest: [String: SelfRating] = [:]
        for event in events where !event.cancelled && event.sequence > cycleStartAfterSequence { latest[event.signID] = event.value }
        return eligibleIDs.allSatisfy { latest[$0] == .know }
    }
}
