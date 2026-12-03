import Foundation
import Testing
@testable import TravelCore

func learningInstant(_ seconds: Double = 1_700_000_000) throws -> Instant { try Instant(Date(timeIntervalSince1970: seconds)) }

@Test func reviewQueueUsesFiveAndFiveThenFillsWithoutFutureOrUnknownCards() throws {
    let now = try learningInstant()
    let progress = Dictionary(uniqueKeysWithValues: (0..<8).map { ("r\($0)", ReviewProgress(streak: 1, due: now)) })
    let ids = (0..<8).map { "r\($0)" } + (0..<8).map { "n\($0)" }
    let queue = try ReviewRules.queue(eligibleIDs: ids, progress: progress, now: now)
    #expect(queue.count == 10)
    #expect(queue.filter { $0.hasPrefix("r") }.count == 5)
    #expect(queue.filter { $0.hasPrefix("n") }.count == 5)
    #expect(try ReviewRules.queue(eligibleIDs: Array(ids.prefix(9)), progress: progress, now: now).count == 9)
    #expect(try ReviewRules.queue(eligibleIDs: ["n0"], progress: progress, now: now) == ["n0"])
    #expect(try ReviewRules.queue(eligibleIDs: ["r0"], progress: progress, now: learningInstant(now.date.timeIntervalSince1970 - 1)).isEmpty)
    #expect(throws: StorageError.invalidRequest) { try ReviewRules.queue(eligibleIDs: ["a", "a"], progress: [:], now: now) }
}

@Test func reviewIntervalsAreElapsedHoursAndAgainIsDueNow() throws {
    let now = try learningInstant()
    var progress: ReviewProgress?
    for days in [1, 3, 7, 14, 14] {
        progress = try ReviewRules.updated(progress, rating: .know, now: now)
        #expect(progress?.due.date.timeIntervalSince(now.date) == Double(days * 86400))
    }
    #expect(progress?.streak == 5)
    let earlier = try learningInstant(now.date.timeIntervalSince1970 - 3600)
    let next = try ReviewRules.updated(progress, rating: .know, now: earlier)
    #expect(next.due.date.timeIntervalSince(earlier.date) == 14 * 86400)
    #expect(try #require(progress).due.date.timeIntervalSince(now.date) == Double(14 * 86400))
    let again = try ReviewRules.updated(progress, rating: .again, now: now)
    #expect(again.streak == 0)
    #expect(again.due == now)
}

@Test func againWaitsForThreeOtherEvaluationsAndNeverExceedsTwoExposuresOrTenRatings() throws {
    var run = try LearningRun(id: UUID(), locale: "en", queue: ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j"])
    var seen: [String] = []
    while let id = run.currentID {
        run.revealed = true
        seen.append(id)
        try run.evaluate(.again)
    }
    #expect(seen.count == 10)
    #expect(Array(seen.prefix(5)) == ["a", "b", "c", "d", "a"])
    #expect(Set(seen).allSatisfy { id in seen.filter { $0 == id }.count <= 2 })
    var short = try LearningRun(id: UUID(), locale: "en", queue: ["a", "b", "c"])
    while short.currentID != nil { short.revealed = true; try short.evaluate(.again) }
    #expect(short.ratings.map(\.signID) == ["a", "b", "c"])
}

@Test func unrevealedOrFinishedRunCannotRateAndEqualityBoundaryIsDue() throws {
    let now = try learningInstant()
    var run = try LearningRun(id: UUID(), locale: "en", queue: ["a"])
    #expect(throws: LearningError.notReady) { try run.evaluate(.know) }
    #expect(run.ratings.isEmpty)
    run.revealed = true; try run.evaluate(.know)
    #expect(run.currentID == nil)
    #expect(throws: LearningError.notReady) { try run.evaluate(.know) }
    #expect(try ReviewRules.queue(eligibleIDs: ["a"], progress: ["a": ReviewProgress(streak: 1, due: now)], now: now) == ["a"])
}
