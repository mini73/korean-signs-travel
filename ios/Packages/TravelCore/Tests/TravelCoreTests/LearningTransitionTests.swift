import Foundation
import Testing
@testable import TravelCore

private func transitionSource() throws -> LearningCheckpoint {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Fixtures/legacy-learning-v1.json")
    return try JSONDecoder().decode(LearningCheckpoint.self, from: Data(contentsOf: url))
}

@Test func transitionPreservesLegacyRunAndUsesLatestValidSequence() throws {
    let source = try transitionSource()
    let state = try LearningTransition(checkpoint: source)
    #expect(state.source == source)
    #expect(state.activePolicy == .legacySpacedRepetition)
    #expect(state.nextPolicy == .basicSorting)
    #expect(state.latestRatings["a"]?.sequence == 2)
    #expect(state.latestRatings["a"]?.value == .know)
    #expect(state.latestRatings["b"] == nil)
    #expect(state.latestRatings["c"]?.value == .again)
    #expect(state.studiedSignIDs == Set(["a", "c"]))
    #expect(state.document.run?.queue == ["d", "e", "f", "c", "g"])
    #expect(state.document.undo != nil)
    #expect(try state.document.checkpoint() == source)
}

@Test func transitionCompletedOrAbsentLegacyRunSelectsBasicPolicy() throws {
    var doc = try LearningDocument.decode(transitionSource())
    doc.run?.queue = []; doc.run?.revealed = false; doc.undo = nil
    let completed = try LearningTransition(checkpoint: doc.checkpoint())
    #expect(completed.activePolicy == nil)
    #expect(completed.nextPolicy == .basicSorting)
    #expect(completed.document.run?.ratings.count == 1)
    let empty = try LearningTransition(checkpoint: LearningDocument().checkpoint())
    #expect(empty.activePolicy == nil)
    #expect(empty.latestRatings.isEmpty)
}

@Test func transitionUndoRevealsPreviousClassificationWithoutLosingQuizHistory() throws {
    var doc = try LearningDocument.decode(transitionSource())
    doc.events[3].cancelled = true
    doc.progress["c"] = nil
    doc.run = doc.undo?.previousRun; doc.undo = nil
    let state = try LearningTransition(checkpoint: doc.checkpoint())
    #expect(state.latestRatings["c"] == nil)
    #expect(state.studiedSignIDs == Set(["a"]))
    #expect(state.document.events.count == 4)
}

@Test func transitionNewCycleSeparatesCurrentClassificationAndLifetimeQuizScope() throws {
    var doc = try LearningDocument.decode(transitionSource())
    doc.run?.queue = []; doc.run?.revealed = false; doc.undo = nil
    let source = try doc.checkpoint()
    let state = try LearningTransition(checkpoint: source, cycleStartAfterSequence: 4)
    #expect(state.latestRatings.isEmpty)
    #expect(state.studiedSignIDs == Set(["a", "c"]))
    #expect(state.source == source)
    #expect(state.document.events.count == 4)
}

@Test(arguments: [-1, 1, 3, 5])
func transitionRejectsInventedCycleBoundary(boundary: Int64) throws {
    #expect(throws: LearningError.invalidState) {
        try LearningTransition(checkpoint: transitionSource(), cycleStartAfterSequence: boundary)
    }
}

@Test func transitionRejectsCycleResetDuringActiveLegacyRun() throws {
    #expect(throws: LearningError.invalidState) {
        try LearningTransition(checkpoint: transitionSource(), cycleStartAfterSequence: 4)
    }
}

@Test func transitionRejectsCorruptCheckpointRatherThanInventingNewState() throws {
    let source = try transitionSource()
    let invalid = LearningCheckpoint(events: source.events, progress: source.progress, queue: source.queue,
        session: source.session, undo: source.undo, studiedSignIDs: ["invented"])
    #expect(throws: LearningError.invalidState) { try LearningTransition(checkpoint: invalid) }
}

@Test func transitionCancelledLatestRatingFallsBackToPreviousValidRating() throws {
    var doc = LearningDocument()
    let time = try Instant(Date(timeIntervalSince1970: 1000))
    let runID = UUID()
    doc.events = [
        LearningEvent(id: UUID(), runID: runID, signID: "stable-id", value: .know, at: time, sequence: 1, cancelled: false),
        LearningEvent(id: UUID(), runID: runID, signID: "stable-id", value: .again, at: time, sequence: 2, cancelled: false)
    ]
    doc.progress["stable-id"] = try ReviewRules.updated(nil, rating: .again, now: time)
    #expect(try LearningTransition(checkpoint: doc.checkpoint()).latestRatings["stable-id"]?.value == .again)
    doc.events[1].cancelled = true
    doc.progress["stable-id"] = try ReviewRules.updated(nil, rating: .know, now: time)
    let undone = try LearningTransition(checkpoint: doc.checkpoint())
    #expect(undone.latestRatings["stable-id"]?.value == .know)
    #expect(undone.latestRatings["stable-id"]?.sequence == 1)
    #expect(undone.studiedSignIDs == ["stable-id"])
    #expect(undone.document.events.count == 2)
}
