import Foundation
import CryptoKit
import Testing
import TravelCore
@testable import TravelInfrastructure

@Test func loaderHashesRealFilesAndRejectsSymlinkEscape() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let bytes = Data("SYNTHETIC NOT A SIGN PHOTO".utf8)
    try bytes.write(to: root.appendingPathComponent("image.bin"))
    let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    #expect(try ContentPackLoader.assetDigest(path: "image.bin", root: root) == digest)
    try Data("changed".utf8).write(to: root.appendingPathComponent("image.bin"))
    #expect(try ContentPackLoader.assetDigest(path: "image.bin", root: root) != digest)
    #expect(throws: (any Error).self) { try ContentPackLoader.assetDigest(path: "../elsewhere", root: root) }
    try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("escape"), withDestinationURL: root.deletingLastPathComponent())
    #expect(throws: (any Error).self) { try ContentPackLoader.assetDigest(path: "escape/outside", root: root) }
}

@Test func bundledEmptyProductionPackHasNoFakePublicContent() throws {
    let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let path = repo.appendingPathComponent("TravelApp/Resources/Content/manifest.json")
    let pack = try ContentPackLoader.load(manifestURL: path)
    #expect(!pack.manifest.testOnly)
    #expect(pack.manifest.signs.isEmpty)
    for locale in ContentLocale.targets {
        #expect(try pack.manifest.eligibleSigns(locale: locale, assets: pack.assetDigests).isEmpty)
    }
}

@Test func stringCatalogHasEnglishAndUnreviewedLocalesRemainUnavailable() throws {
    let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let resources = repo.appendingPathComponent("TravelApp/Resources")
    let catalog = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: resources.appendingPathComponent("Localizable.xcstrings"))) as? [String: Any])
    #expect(catalog["sourceLanguage"] as? String == "en")
    let strings = try #require(catalog["strings"] as? [String: [String: Any]])
    #expect(!strings.isEmpty)
    for value in strings.values {
        let translations = try #require(value["localizations"] as? [String: [String: Any]])
        let unit = try #require(translations["en"]?["stringUnit"] as? [String: String])
        #expect(unit["state"] == "translated")
        #expect(!(unit["value"] ?? "").isEmpty)
    }
    let registry = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: resources.appendingPathComponent("Content/locale-registry.json"))) as? [String: Any])
    let targets = try #require(registry["targets"] as? [[String: Any]])
    #expect(targets.compactMap { $0["id"] as? String } == ContentLocale.targets)
    #expect(targets.allSatisfy { $0["selectable"] as? Bool == false })
}
