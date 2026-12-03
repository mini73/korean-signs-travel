import Foundation

public struct LearningSummary: Sendable, Equatable {
    public let evaluations: Int
    public let uniqueSigns: Int
    public let know: Int
    public let again: Int
}
public struct LearningReviewOverview: Sendable, Equatable {
    public let due: Int
    public let new: Int
    public let nextReview: Instant?
}
extension LearningDocument {
    public var summary: LearningSummary {
        let ratings = run?.ratings ?? []
        return LearningSummary(evaluations: ratings.count, uniqueSigns: Set(ratings.map(\.signID)).count,
            know: ratings.filter { $0.value == .know }.count, again: ratings.filter { $0.value == .again }.count)
    }
    public func reviewOverview(eligibleIDs: [String], now: Instant) -> LearningReviewOverview {
        if cycleStartAfterSequence > 0 || run?.policyVersion == 2 {
            var latest: [String: SelfRating] = [:]
            for event in events where !event.cancelled && event.sequence > cycleStartAfterSequence { latest[event.signID] = event.value }
            let eligible = Set(eligibleIDs)
            return LearningReviewOverview(due: eligible.filter { latest[$0] == .again }.count,
                new: eligible.filter { latest[$0] == nil }.count, nextReview: nil)
        }
        let eligible = Set(eligibleIDs), reviewed = eligible.compactMap { progress[$0] }
        let future = reviewed.filter { $0.due.date > now.date }.min { $0.due.date < $1.due.date }?.due
        return LearningReviewOverview(due: reviewed.filter { $0.due.date <= now.date }.count,
            new: eligible.filter { progress[$0] == nil }.count, nextReview: future)
    }
}
