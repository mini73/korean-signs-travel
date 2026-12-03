import Foundation

public enum QuizError: Error, Equatable { case invalid, noSigns, insufficientPhotos, noQuestions, busy }
public enum QuizOutcome: String, Codable, Sendable { case first, hint, miss }
public struct QuizItem: Codable, Sendable, Equatable {
    public let id: String
    public let prompt: String
    public let hint: String
    public let explanation: String
    public let answer: String
    public let options: [String]
    public init(id: String, prompt: String, hint: String, explanation: String, answer: String, options: [String]) {
        self.id=id; self.prompt=prompt; self.hint=hint; self.explanation=explanation; self.answer=answer; self.options=options
    }
}
public struct QuizRun: Codable, Sendable, Equatable {
    public let id: UUID
    public let locale: String
    public let items: [QuizItem]
    public let choiceCount: Int
    public private(set) var index = 0
    public private(set) var picks: [[String]]
    public private(set) var outcomes: [QuizOutcome?]
    public var current: QuizItem { items[index] }
    public var currentResult: QuizOutcome? { outcomes[index] }
    public var showHint: Bool { choiceCount == 4 && picks[index].count > 0 && picks[index][0] != current.answer }
    public var complete: Bool { outcomes.allSatisfy { $0 != nil } }
    public init(id: UUID, locale: String, items: [QuizItem], choiceCount: Int) throws {
        guard [2,4].contains(choiceCount), ContentLocale.targets.contains(locale), (1...5).contains(items.count), Set(items.map(\.id)).count == items.count,
              items.allSatisfy({ !$0.id.isEmpty && $0.options.count == choiceCount && Set($0.options).count == choiceCount && $0.options.contains($0.answer) && !$0.prompt.isEmpty && !$0.hint.isEmpty && !$0.explanation.isEmpty }) else { throw QuizError.invalid }
        self.id=id; self.locale=locale; self.items=items; self.choiceCount=choiceCount
        picks=Array(repeating: [], count: items.count); outcomes=Array(repeating: nil, count: items.count)
    }
    public mutating func pick(_ signID: String, questionID: String, zoomed: Bool = false) throws {
        guard !zoomed, current.id == questionID, currentResult == nil, current.options.contains(signID), !picks[index].contains(signID) else { throw QuizError.invalid }
        picks[index].append(signID)
        if signID == current.answer { outcomes[index] = picks[index].count == 1 ? .first : .hint }
        else if choiceCount == 2 || picks[index].count == 2 { outcomes[index] = .miss }
    }
    public mutating func next() throws {
        guard currentResult != nil, index + 1 < items.count else { throw QuizError.invalid }
        index += 1
    }
}


extension QuizRun {
    public func validateCompletion() throws {
        var replay=try QuizRun(id:id,locale:locale,items:items,choiceCount:choiceCount)
        guard picks.count == items.count, outcomes.count == items.count, index == items.count-1 else { throw QuizError.invalid }
        for i in items.indices {
            for pick in picks[i] { try replay.pick(pick,questionID:items[i].id) }
            guard replay.currentResult != nil else { throw QuizError.invalid }
            if i+1 < items.count { try replay.next() }
        }
        guard replay == self else { throw QuizError.invalid }
    }
}
