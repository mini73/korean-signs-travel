import Foundation
import Testing
@testable import TravelCore

@Test func summariesCountActualNonCancelledRatingsAndEligibleReviewDates() async throws {
    let store = TestLearningStore(), engine = try newLearningEngine(store: store)
    _ = try await engine.restore()
    var state = try await engine.start(eligibleIDs: ["a", "b"], locale: "en")
    state = try await engine.reveal(token: #require(state.token))
    state = try await engine.rate(.again, token: #require(state.token))
    #expect(state.document.summary.evaluations == 1 && state.document.summary.again == 1)
    state = try await engine.undo(eventID: #require(state.document.undo?.eventID))
    #expect(state.document.summary.evaluations == 0 && state.document.summary.uniqueSigns == 0)
    state = try await engine.rate(.know, token: #require(state.token))
    state = try await engine.reveal(token: #require(state.token))
    state = try await engine.rate(.know, token: #require(state.token))
    #expect(state.document.summary.evaluations == 2 && state.document.summary.uniqueSigns == 2)
    #expect(state.document.summary.know == 2 && state.document.summary.again == 0)
    let overview = state.document.reviewOverview(eligibleIDs: ["a", "b", "c"], now: try learningInstant())
    #expect(overview.due == 0 && overview.new == 1)
    #expect(overview.nextReview == nil)
    var legacy = state.document
    legacy.run = nil
    let legacyOverview = legacy.reviewOverview(eligibleIDs: ["a", "b", "c"], now: try learningInstant())
    #expect(try #require(legacyOverview.nextReview).date.timeIntervalSince(learningInstant().date) == 86400)
    #expect(state.document.reviewOverview(eligibleIDs: [], now: try learningInstant()).nextReview == nil)
}
