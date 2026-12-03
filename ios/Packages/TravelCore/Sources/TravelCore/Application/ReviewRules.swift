import Foundation

public enum LearningError: Error, Equatable { case notReady, busy, staleAction, unavailable, invalidState }
public enum SelfRating: String, Codable, Sendable { case know, again }

public struct ReviewProgress: Codable, Sendable, Equatable {
    public let streak: Int
    public let due: Instant
    public init(streak: Int, due: Instant) { self.streak = streak; self.due = due }
}

public enum ReviewRules {
    public static func queue(eligibleIDs: [String], progress: [String: ReviewProgress], now: Instant) throws -> [String] {
        guard Set(eligibleIDs).count == eligibleIDs.count, eligibleIDs.allSatisfy({ !$0.isEmpty }),
              progress.values.allSatisfy({ $0.streak >= 0 }) else { throw StorageError.invalidRequest }
        let due = eligibleIDs.filter { progress[$0].map { $0.due.date <= now.date } ?? false }.sorted {
            let a = progress[$0]!.due.date, b = progress[$1]!.due.date
            return a == b ? $0 < $1 : a < b
        }
        let fresh = eligibleIDs.filter { progress[$0] == nil }.sorted()
        var result = Array(due.prefix(5)) + Array(fresh.prefix(5))
        result += (Array(due.dropFirst(5)) + Array(fresh.dropFirst(5))).prefix(10 - result.count)
        return result
    }

    public static func updated(_ previous: ReviewProgress?, rating: SelfRating, now: Instant) throws -> ReviewProgress {
        guard previous?.streak ?? 0 >= 0, previous?.streak ?? 0 < Int.max else { throw StorageError.invalidRequest }
        if rating == .again { return ReviewProgress(streak: 0, due: now) }
        let streak = (previous?.streak ?? 0) + 1
        let seconds = Double([1, 3, 7, 14][min(streak - 1, 3)]) * 86400
        return try ReviewProgress(streak: streak, due: Instant(now.date.addingTimeInterval(seconds)))
    }
}

public struct RunRating: Codable, Sendable, Equatable {
    public let signID: String
    public let value: SelfRating
}

public struct LearningRun: Codable, Sendable, Equatable {
    enum CodingKeys: String, CodingKey { case id, locale, queue, ratings, revealed, policyVersion }
    public let id: UUID
    public var policyVersion: Int = 1
    public var locale: String
    public var queue: [String]
    public var ratings: [RunRating]
    public var revealed: Bool
    public var currentID: String? { queue.first }
    public init(id: UUID, locale: String, queue: [String]) throws {
        guard ContentLocale.targets.contains(locale), queue.count <= 10, Set(queue).count == queue.count,
              queue.allSatisfy({ !$0.isEmpty }) else { throw StorageError.invalidRequest }
        self.id = id; self.locale = locale; self.queue = queue; ratings = []; revealed = false
    }
    public mutating func evaluate(_ value: SelfRating) throws {
        guard revealed, let signID = currentID, ratings.count < 10 else { throw LearningError.notReady }
        queue.removeFirst()
        ratings.append(RunRating(signID: signID, value: value))
        if policyVersion == 1, value == .again, ratings.filter({ $0.signID == signID }).count < 2, queue.count >= 3, ratings.count + 3 < 10 {
            queue.insert(signID, at: 3)
        }
        queue = Array(queue.prefix(10 - ratings.count))
        revealed = false
    }
}

extension ReviewProgress {
    public init(from decoder: any Decoder) throws {
        try rejectUnknownTripFields(decoder, allowed: ["streak", "due"])
        let values = try decoder.container(keyedBy: CodingKeys.self)
        streak = try values.decode(Int.self, forKey: .streak)
        due = try values.decode(Instant.self, forKey: .due)
    }
}

extension RunRating {
    public init(from decoder: any Decoder) throws {
        try rejectUnknownTripFields(decoder, allowed: ["signID", "value"])
        let values = try decoder.container(keyedBy: CodingKeys.self)
        signID = try values.decode(String.self, forKey: .signID)
        value = try values.decode(SelfRating.self, forKey: .value)
    }
}

extension LearningRun {
    public init(from decoder: any Decoder) throws {
        try rejectUnknownTripFields(decoder, allowed: ["id", "locale", "queue", "ratings", "revealed", "policyVersion"])
        let values = try decoder.container(keyedBy: CodingKeys.self)
        policyVersion = try values.decodeIfPresent(Int.self, forKey: .policyVersion) ?? 1
        guard [1, 2].contains(policyVersion) else { throw StorageError.unsupportedSchema }
        id = try values.decode(UUID.self, forKey: .id)
        locale = try values.decode(String.self, forKey: .locale)
        queue = try values.decode([String].self, forKey: .queue)
        ratings = try values.decode([RunRating].self, forKey: .ratings)
        revealed = try values.decode(Bool.self, forKey: .revealed)
    }
}

extension LearningRun {
    public func encode(to encoder: any Encoder) throws {
        var v = encoder.container(keyedBy: CodingKeys.self)
        try v.encode(id, forKey: .id); try v.encode(locale, forKey: .locale)
        try v.encode(queue, forKey: .queue); try v.encode(ratings, forKey: .ratings)
        try v.encode(revealed, forKey: .revealed)
        if policyVersion != 1 { try v.encode(policyVersion, forKey: .policyVersion) }
    }
}
