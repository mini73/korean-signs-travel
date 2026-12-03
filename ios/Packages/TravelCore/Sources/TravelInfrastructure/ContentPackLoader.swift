import Foundation
import CryptoKit
import TravelCore

public struct LoadedContentPack: Sendable {
    public let manifest: ContentManifest
    public let assetDigests: [String: String]
}

public enum ContentPackLoader {
    #if DEBUG
    // Audition in the explicitly marked candidate build; release eligibility stays unchanged.
    public static func candidatePronunciationURL(manifest: ContentManifest, root: URL, signID: String) throws -> URL? {
        guard manifest.testOnly else { throw ContentError.testOnly }
        try manifest.validate(allowTestFixtures: true)
        guard let sign = manifest.signs.first(where: { $0.id == signID }),
              let audio = sign.pronunciation, audio.text == sign.korean,
              audio.sourceVersion == sign.sourceVersion, audio.language == "kor",
              let digest = try? assetDigest(path: audio.path, root: root), digest == audio.sha256 else { return nil }
        return root.appendingPathComponent(audio.path)
    }

    // In-memory eligibility for an explicitly isolated review app; never written back as approval.
    public static func loadCandidatePreview(manifestURL: URL) throws -> LoadedContentPack {
        let source = try load(manifestURL: manifestURL, allowTestFixtures: true)
        guard source.manifest.testOnly else { throw ContentError.testOnly }
        var fixture = source.manifest
        for i in fixture.kinds.indices {
            fixture.kinds[i].reviewed = true
            for j in fixture.kinds[i].labels.indices { fixture.kinds[i].labels[j].reviewed = true }
        }
        for i in fixture.signs.indices {
            fixture.signs[i].reviewed = true
            fixture.signs[i].reviewReference = "DEVELOPMENT PREVIEW — NOT CONTENT APPROVAL"
            for j in fixture.signs[i].translations.indices { fixture.signs[i].translations[j].reviewed = true }
            // Candidate audio must not bypass its separate listening/approval gate.
            fixture.signs[i].pronunciation = nil
        }
        for i in fixture.questions.indices {
            fixture.questions[i].reviewed = true
            for j in fixture.questions[i].translations.indices { fixture.questions[i].translations[j].reviewed = true }
        }
        return LoadedContentPack(manifest: fixture, assetDigests: source.assetDigests)
    }
    #endif

    public static func load(manifestURL: URL, allowTestFixtures: Bool = false) throws -> LoadedContentPack {
        let manifest = try JSONDecoder().decode(ContentManifest.self, from: Data(contentsOf: manifestURL))
        try manifest.validate(allowTestFixtures: allowTestFixtures)
        let root = manifestURL.deletingLastPathComponent()
        var digests: [String: String] = [:]
        for sign in manifest.signs {
            // Missing assets exclude their cards; they never become offline-ready.
            for path in [sign.photo.path, sign.pronunciation?.path].compactMap({ $0 }) {
                if let digest = try? assetDigest(path: path, root: root) { digests[path] = digest }
            }
        }
        return LoadedContentPack(manifest: manifest, assetDigests: digests)
    }

    public static func assetDigest(path: String, root: URL) throws -> String {
        guard ContentManifest.safeAssetPath(path) else { throw ContentError.invalidManifest }
        let base = root.resolvingSymlinksInPath().standardizedFileURL
        let file = base.appendingPathComponent(path).resolvingSymlinksInPath().standardizedFileURL
        guard file.path.hasPrefix(base.path + "/") else { throw ContentError.invalidManifest }
        let values = try file.resourceValues(forKeys: [.isRegularFileKey])
        guard values.isRegularFile == true else { throw ContentError.invalidManifest }
        return SHA256.hash(data: try Data(contentsOf: file)).map { String(format: "%02x", $0) }.joined()
    }
}
