import Foundation

extension QuizCandidates {
    public func start<R: RandomNumberGenerator>(locale: String, choiceCount: Int, id: UUID, random: inout R) throws -> QuizRun {
        guard locale == self.locale else { throw QuizError.invalid }
        let pool = try questionPool(choiceCount: choiceCount)
        var items: [QuizItem] = []
        for (question, text, wrong) in pool {
            let options = (Array(wrong.shuffled(using: &random).prefix(choiceCount - 1)) + [question.signID]).shuffled(using: &random)
            items.append(QuizItem(id:question.id,prompt:text.prompt,hint:text.hint,explanation:text.explanation,answer:question.signID,options:options))
        }
        return try QuizRun(id:id,locale:locale,items:Array(items.shuffled(using:&random).prefix(5)),choiceCount:choiceCount)
    }

    public func availableQuestionCount(choiceCount: Int) throws -> Int {
        min(5, try questionPool(choiceCount: choiceCount).count)
    }

    // Preview and start use the same eligibility rules, without consuming randomness in preview.
    private func questionPool(choiceCount: Int) throws -> [(ContentManifest.Question, ContentManifest.QuestionTranslation, [String])] {
        guard [2, 4].contains(choiceCount) else { throw QuizError.invalid }
        guard scopeSignCount > 0 else { throw QuizError.noSigns }
        guard signs.count >= choiceCount else { throw QuizError.insufficientPhotos }
        let ids = Set(signs.map(\.id))
        let pool = questions.compactMap { question -> (ContentManifest.Question, ContentManifest.QuestionTranslation, [String])? in
            guard let text = question.translations.first(where: { $0.locale == locale }),
                  text.choices.first(where: \.correct)?.id == question.signID else { return nil }
            let wrong = text.choices.filter { !$0.correct && ids.contains($0.id) }.map(\.id)
            return wrong.count >= choiceCount - 1 ? (question, text, wrong) : nil
        }
        guard !pool.isEmpty else { throw QuizError.noQuestions }
        return pool
    }

}
