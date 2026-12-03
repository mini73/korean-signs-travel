import Foundation

public enum ContentLocale {
    public static let targets = ["en", "ja", "zh-Hans", "zh-Hant"]
    public static let candidates = ["es", "pt-BR", "fr", "de", "vi", "th", "id", "ru"]
}

public enum ContentError: Error, Equatable { case testOnly, invalidManifest }

public struct ContentManifest: Codable, Sendable {
    public var schemaVersion: Int
    public var id: String
    public var version: Int
    public var testOnly: Bool
    public var kinds: [Kind]
    public var signs: [Sign]
    public var questions: [Question] = []

    public struct Kind: Codable, Sendable {
        public struct Label: Codable, Sendable { public var locale:String; public var sourceVersion:Int; public var reviewed:Bool; public var text:String }
        public var id:String
        public var reviewed:Bool
        public var sourceVersion:Int = 1
        public var labels:[Label] = []
        public init(id:String,reviewed:Bool) {self.id=id;self.reviewed=reviewed}
        public init(from decoder:any Decoder) throws {
            let c=try decoder.container(keyedBy:CodingKeys.self)
            id=try c.decode(String.self,forKey:.id); reviewed=try c.decode(Bool.self,forKey:.reviewed)
            sourceVersion=try c.decodeIfPresent(Int.self,forKey:.sourceVersion) ?? 1
            labels=try c.decodeIfPresent([Label].self,forKey:.labels) ?? []
            guard sourceVersion > 0, Set(labels.map(\.locale)).count == labels.count else {throw ContentError.invalidManifest}
        }
        public func label(locale:String) -> String? {
            guard reviewed,let row=labels.first(where:{$0.locale == locale && $0.sourceVersion == sourceVersion && $0.reviewed}),!row.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {return nil}
            return row.text
        }
    }
    public struct Focus: Codable, Sendable {
        public var x: Double; public var y: Double; public var width: Double; public var height: Double
        var valid: Bool { [x, y, width, height].allSatisfy(\.isFinite) && x >= 0 && y >= 0 && width > 0 && height > 0 && x + width <= 1 && y + height <= 1 }
    }
    public struct Photo: Codable, Sendable { public var path: String; public var sha256: String; public var focus: Focus }
    public struct Translation: Codable, Sendable {
        public var locale: String; public var sourceVersion: Int; public var reviewed: Bool
        public var meaning: String; public var context: String
    }
    public struct Pronunciation: Codable, Sendable, Equatable {
        public var path: String; public var sha256: String; public var sourceVersion: Int
        public var text: String; public var language: String; public var reviewed: Bool; public var approved: Bool; public var reviewReference: String
    }
    public struct Sign: Codable, Sendable {
        public var id: String; public var kindID: String; public var sourceVersion: Int; public var korean: String
        public var reviewed: Bool; public var rightsReference: String; public var reviewReference: String
        public var photo: Photo; public var translations: [Translation]
        public var pronunciation: Pronunciation? = nil
    }
    public struct Choice: Codable, Sendable { public var id: String; public var text: String; public var correct: Bool }
    public struct QuestionTranslation: Codable, Sendable {
        public var locale: String; public var sourceVersion: Int; public var reviewed: Bool
        public var prompt: String; public var hint: String; public var explanation: String; public var choices: [Choice]
        var valid: Bool {
            reviewed && [prompt, hint, explanation].allSatisfy(nonempty) && choices.count >= 2 &&
            Set(choices.map(\.id)).count == choices.count && choices.allSatisfy { nonempty($0.id) && nonempty($0.text) } &&
            Set(choices.map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }).count == choices.count &&
            choices.filter(\.correct).count == 1
        }
    }
    public struct Question: Codable, Sendable {
        public var id: String; public var signID: String; public var sourceVersion: Int; public var reviewed: Bool
        public var translations: [QuestionTranslation]
    }

    public func validate(allowTestFixtures: Bool = false) throws {
        guard !testOnly || allowTestFixtures else { throw ContentError.testOnly }
        guard schemaVersion == 1, version > 0, nonempty(id),
              Set(kinds.map(\.id)).count == kinds.count, kinds.allSatisfy({ nonempty($0.id) }),
              Set(signs.map(\.id)).count == signs.count,
              Set(questions.map(\.id)).count == questions.count else { throw ContentError.invalidManifest }
        let kindIDs = Set(kinds.map(\.id)), signIDs = Set(signs.map(\.id))
        for sign in signs {
            guard nonempty(sign.id), nonempty(sign.korean), sign.sourceVersion > 0, kindIDs.contains(sign.kindID),
                  Self.safeAssetPath(sign.photo.path), sign.photo.sha256.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil,
                  Set(sign.translations.map(\.locale)).count == sign.translations.count else { throw ContentError.invalidManifest }
        }
        for sign in signs {
            if let audio = sign.pronunciation {
                guard Self.safeAssetPath(audio.path), audio.sha256.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil, audio.sourceVersion > 0 else { throw ContentError.invalidManifest }
            }
        }
        for question in questions {
            guard nonempty(question.id), question.sourceVersion > 0, signIDs.contains(question.signID),
                  Set(question.translations.map(\.locale)).count == question.translations.count else { throw ContentError.invalidManifest }
        }
    }

    public static func safeAssetPath(_ path: String) -> Bool {
        !path.isEmpty && !path.hasPrefix("/") && !path.contains("\\") && !path.contains(":") &&
        path.split(separator: "/", omittingEmptySubsequences: false).allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
    }

    public func planningKinds(allowTestFixtures: Bool = false) throws -> [Kind] {
        try validate(allowTestFixtures: allowTestFixtures)
        return kinds.filter(\.reviewed)
    }

    public func eligibleSigns(locale: String, assets: [String: String], allowTestFixtures: Bool = false) throws -> [Sign] {
        try validate(allowTestFixtures: allowTestFixtures)
        guard ContentLocale.targets.contains(locale) else { return [] }
        let reviewedKinds = Set(kinds.filter(\.reviewed).map(\.id))
        return signs.filter { sign in
            sign.reviewed && nonempty(sign.rightsReference) && nonempty(sign.reviewReference) && reviewedKinds.contains(sign.kindID) &&
            sign.photo.focus.valid && assets[sign.photo.path] == sign.photo.sha256 &&
            sign.translations.contains { $0.locale == locale && $0.sourceVersion == sign.sourceVersion && $0.reviewed && nonempty($0.meaning) && nonempty($0.context) }
        }
    }

    public func pronunciation(signID: String, assets: [String: String], allowTestFixtures: Bool = false) throws -> Pronunciation? {
        try validate(allowTestFixtures: allowTestFixtures)
        guard let sign = signs.first(where: { $0.id == signID }), sign.reviewed,
              let audio = sign.pronunciation, audio.reviewed, audio.approved, nonempty(audio.reviewReference),
              audio.sourceVersion == sign.sourceVersion, audio.text == sign.korean, audio.language == "kor",
              assets[audio.path] == audio.sha256 else { return nil }
        return audio
    }

    public func eligibleQuestions(locale: String, assets: [String: String], allowTestFixtures: Bool = false) throws -> [Question] {
        let signIDs = Set(try eligibleSigns(locale: locale, assets: assets, allowTestFixtures: allowTestFixtures).map(\.id))
        return questions.filter { question in
            question.reviewed && signIDs.contains(question.signID) && question.translations.contains {
                $0.locale == locale && $0.sourceVersion == question.sourceVersion && $0.valid
            }
        }
    }
}

private func nonempty(_ value: String) -> Bool { !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
