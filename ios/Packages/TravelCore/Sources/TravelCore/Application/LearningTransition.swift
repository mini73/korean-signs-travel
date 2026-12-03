import Foundation

public enum LearningPolicy: Int, Sendable { case legacySpacedRepetition = 1, basicSorting = 2 }

/// A validated, read-only transition candidate; it never rewrites a checkpoint.
public struct LearningTransition: Sendable {
    public let source: LearningCheckpoint
    public let document: LearningDocument
    public let cycleStartAfterSequence: Int64
    public let latestRatings: [String: LearningEvent]
    public let studiedSignIDs: Set<String>
    public let activePolicy: LearningPolicy?
    public let nextPolicy: LearningPolicy = .basicSorting

    public init(checkpoint: LearningCheckpoint, cycleStartAfterSequence: Int64? = nil) throws {
        let document = try LearningDocument.decode(checkpoint)
        let cycleStartAfterSequence = cycleStartAfterSequence ?? document.cycleStartAfterSequence
        let hasActiveRun = document.run?.currentID != nil
        // Only initial conversion or a prospective new cycle at the current tail is represented here.
        guard cycleStartAfterSequence >= 0,
              cycleStartAfterSequence == document.cycleStartAfterSequence ||
                (!hasActiveRun && cycleStartAfterSequence == document.events.last?.sequence) else {
            throw LearningError.invalidState
        }
        var latest: [String: LearningEvent] = [:], studied: Set<String> = []
        for event in document.events where !event.cancelled {
            studied.insert(event.signID)
            if event.sequence > cycleStartAfterSequence { latest[event.signID] = event }
        }
        self.source = checkpoint; self.document = document
        self.cycleStartAfterSequence = cycleStartAfterSequence
        latestRatings = latest; studiedSignIDs = studied
        activePolicy = hasActiveRun ? LearningPolicy(rawValue: document.run!.policyVersion) : nil
    }
}
