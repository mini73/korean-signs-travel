import Foundation

public struct LearningCard: Sendable, Equatable {
    public let signID: String
    public let korean: String
    public let meaning: String
    public let context: String
    public let photoPath: String
    public let focus: ContentManifest.Focus

    public init(signID: String, korean: String, meaning: String, context: String, photoPath: String, focus: ContentManifest.Focus) {
        self.signID = signID
        self.korean = korean
        self.meaning = meaning
        self.context = context
        self.photoPath = photoPath
        self.focus = focus
    }

    public static func == (lhs: LearningCard, rhs: LearningCard) -> Bool {
        lhs.signID == rhs.signID && lhs.korean == rhs.korean && lhs.meaning == rhs.meaning &&
        lhs.context == rhs.context && lhs.photoPath == rhs.photoPath &&
        lhs.focus.x == rhs.focus.x && lhs.focus.y == rhs.focus.y &&
        lhs.focus.width == rhs.focus.width && lhs.focus.height == rhs.focus.height
    }
}

public enum LearningSessionStart: Sendable, Equatable {
    case unavailable
    case ready([LearningCard])
}

public struct LearningSessionBuilder: Sendable {
    private let manifest: ContentManifest
    private let locale: String
    private let assets: [String: String]
    private let allowTestFixtures: Bool

    public init(manifest: ContentManifest, locale: String, assets: [String: String], allowTestFixtures: Bool = false) {
        self.manifest = manifest
        self.locale = locale
        self.assets = assets
        self.allowTestFixtures = allowTestFixtures
    }

    public func start() throws -> LearningSessionStart {
        let cards = try manifest.eligibleSigns(locale: locale, assets: assets, allowTestFixtures: allowTestFixtures)
            .sorted { $0.id < $1.id }
            .compactMap { sign -> LearningCard? in
                guard let translation = sign.translations.first(where: { translation in
                    translation.locale == locale && translation.sourceVersion == sign.sourceVersion && translation.reviewed &&
                    !translation.meaning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                    !translation.context.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }) else { return nil }
                return LearningCard(
                    signID: sign.id,
                    korean: sign.korean,
                    meaning: translation.meaning,
                    context: translation.context,
                    photoPath: sign.photo.path,
                    focus: sign.photo.focus
                )
            }
        return cards.isEmpty ? .unavailable : .ready(cards)
    }
}
