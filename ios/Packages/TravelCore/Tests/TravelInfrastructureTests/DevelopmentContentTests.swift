import Foundation
import Testing
@testable import TravelCore
@testable import TravelInfrastructure

@Test func mainDevelopmentPackKeepsLegacyIDsAndRequiresApproval() throws {
    let repo=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let root=repo.appendingPathComponent("content/candidates/app-development")
    let url=root.appendingPathComponent("manifest.json")
    #expect(throws:ContentError.testOnly) {try ContentPackLoader.load(manifestURL:url)}
    let raw=try ContentPackLoader.load(manifestURL:url,allowTestFixtures:true)
    #expect(raw.manifest.signs.count == 13)
    #expect(Array(raw.manifest.signs.prefix(9)).map(\.id) == (1...9).map{String(format:"sign-%02d",$0)})
    let credits=try ContentCredits.decode(Data(contentsOf:root.appendingPathComponent("attribution.json")))
    #expect(Set(credits.map(\.signID)) == Set(raw.manifest.signs.map(\.id)))
    #expect(raw.manifest.signs.allSatisfy{!$0.reviewed && $0.pronunciation?.approved == false && $0.pronunciation?.reviewed == false})
    for sign in raw.manifest.signs {
        #expect(raw.assetDigests[sign.pronunciation!.path] == sign.pronunciation!.sha256)
        #expect(try raw.manifest.pronunciation(signID:sign.id,assets:raw.assetDigests,allowTestFixtures:true) == nil)
    }
    for locale in ContentLocale.targets {
        #expect(try raw.manifest.eligibleSigns(locale:locale,assets:raw.assetDigests,allowTestFixtures:true).isEmpty)
    }
    #if DEBUG
    let preview=try ContentPackLoader.loadCandidatePreview(manifestURL:url)
    for locale in ContentLocale.targets {
        #expect(try preview.manifest.eligibleSigns(locale:locale,assets:preview.assetDigests,allowTestFixtures:true).count == 13)
        #expect(try preview.manifest.eligibleQuestions(locale:locale,assets:preview.assetDigests,allowTestFixtures:true).count == 13)
    }
    #endif
}
