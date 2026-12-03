import Foundation
import Testing
@testable import TravelCore
@testable import TravelInfrastructure

@Test func nineCandidatesPreserveIDsAndRemainUnreviewedInAllFourLocales() throws {
    let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let url=root.appendingPathComponent("content/candidates/legacy-nine/manifest.json")
    #expect(throws:ContentError.testOnly) {try ContentPackLoader.load(manifestURL:url)}
    let pack=try ContentPackLoader.load(manifestURL:url,allowTestFixtures:true)
    #expect(pack.manifest.signs.map(\.id) == (1...9).map{String(format:"sign-%02d",$0)})
    #expect(pack.assetDigests.count == 9)
    for sign in pack.manifest.signs {
        #expect(pack.assetDigests[sign.photo.path] == sign.photo.sha256)
        #expect(sign.pronunciation == nil)
    }
    for locale in ContentLocale.targets {
        #expect(try pack.manifest.eligibleSigns(locale:locale,assets:pack.assetDigests,allowTestFixtures:true).isEmpty)
        #expect(try pack.manifest.eligibleQuestions(locale:locale,assets:pack.assetDigests,allowTestFixtures:true).isEmpty)
    }
    // Mechanical fixture only: original candidate and production flags remain false.
    var fixture=pack.manifest
    for i in fixture.kinds.indices {fixture.kinds[i].reviewed=true}
    for i in fixture.signs.indices {fixture.signs[i].reviewed=true;fixture.signs[i].reviewReference="AUTOMATION FIXTURE NOT HUMAN APPROVAL";for t in fixture.signs[i].translations.indices {fixture.signs[i].translations[t].reviewed=true}}
    for i in fixture.questions.indices {fixture.questions[i].reviewed=true;for t in fixture.questions[i].translations.indices {fixture.questions[i].translations[t].reviewed=true}}
    for locale in ContentLocale.targets {
        #expect(try fixture.eligibleSigns(locale:locale,assets:pack.assetDigests,allowTestFixtures:true).count == 9)
        #expect(try fixture.eligibleQuestions(locale:locale,assets:pack.assetDigests,allowTestFixtures:true).count == 9)
    }
}

@Test func optionalAudioLoaderRejectsMissingTamperedAndEscapedFilesWithoutLosingCards() throws {
    let repo=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.copyItem(at:repo.appendingPathComponent("content/candidates/legacy-nine"),to:root)
    defer {try? FileManager.default.removeItem(at:root)}
    let path=root.appendingPathComponent("manifest.json")
    var m=try JSONDecoder().decode(ContentManifest.self,from:Data(contentsOf:path))
    m.signs[0].reviewed=true
    let bytes=Data("digest fixture only; not speech".utf8)
    let audio=root.appendingPathComponent("audio.wav");try bytes.write(to:audio)
    let digest=try ContentPackLoader.assetDigest(path:"audio.wav",root:root)
    m.signs[0].pronunciation = .init(path:"audio.wav",sha256:digest,sourceVersion:1,text:m.signs[0].korean,language:"kor",reviewed:true,approved:true,reviewReference:"TECHNICAL FIXTURE ONLY")
    try JSONEncoder().encode(m).write(to:path)
    let loaded=try ContentPackLoader.load(manifestURL:path,allowTestFixtures:true)
    #expect(try loaded.manifest.pronunciation(signID:"sign-01",assets:loaded.assetDigests,allowTestFixtures:true) != nil)
    try Data("changed".utf8).write(to:audio)
    let changed=try ContentPackLoader.load(manifestURL:path,allowTestFixtures:true)
    #expect(try changed.manifest.pronunciation(signID:"sign-01",assets:changed.assetDigests,allowTestFixtures:true) == nil)
    try FileManager.default.removeItem(at:audio)
    try FileManager.default.createSymbolicLink(at:audio,withDestinationURL:repo.appendingPathComponent("content/candidates/legacy-nine/photos/sign-01.jpg"))
    let escaped=try ContentPackLoader.load(manifestURL:path,allowTestFixtures:true)
    #expect(escaped.assetDigests["audio.wav"] == nil)
    try FileManager.default.removeItem(at:audio)
    let missing=try ContentPackLoader.load(manifestURL:path,allowTestFixtures:true)
    #expect(missing.assetDigests["audio.wav"] == nil)
    #expect(missing.manifest.signs.map(\.id) == loaded.manifest.signs.map(\.id))
    #expect(missing.assetDigests[m.signs[0].photo.path] == m.signs[0].photo.sha256)
}

#if DEBUG
@Test func candidatePreviewIsExplicitReadOnlyAndNeverProvidesUnapprovedAudio() throws {
    let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let url=root.appendingPathComponent("content/candidates/legacy-nine/manifest.json")
    let before=try Data(contentsOf:url)
    let preview=try ContentPackLoader.loadCandidatePreview(manifestURL:url)
    #expect(preview.manifest.testOnly)
    for locale in ContentLocale.targets {
        #expect(try preview.manifest.eligibleSigns(locale:locale,assets:preview.assetDigests,allowTestFixtures:true).count == 9)
        #expect(try preview.manifest.eligibleQuestions(locale:locale,assets:preview.assetDigests,allowTestFixtures:true).count == 9)
        #expect(try preview.manifest.planningKinds(allowTestFixtures:true).allSatisfy{$0.label(locale:locale) != nil})
    }
    #expect(preview.manifest.signs.allSatisfy{$0.pronunciation == nil})
    #expect(try Data(contentsOf:url) == before)
    let normal=try ContentPackLoader.load(manifestURL:url,allowTestFixtures:true)
    #expect(normal.manifest.signs.allSatisfy{!$0.reviewed})
    #expect(try normal.manifest.eligibleSigns(locale:"en",assets:normal.assetDigests,allowTestFixtures:true).isEmpty)
    let temp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true)
    defer {try? FileManager.default.removeItem(at:temp)}
    var manifest=normal.manifest;manifest.testOnly=false
    let file=temp.appendingPathComponent("manifest.json")
    try JSONEncoder().encode(manifest).write(to:file)
    #expect(throws:ContentError.testOnly){try ContentPackLoader.loadCandidatePreview(manifestURL:file)}
    manifest.testOnly=true;try JSONEncoder().encode(manifest).write(to:file)
    let missing=try ContentPackLoader.loadCandidatePreview(manifestURL:file)
    #expect(try missing.manifest.eligibleSigns(locale:"en",assets:missing.assetDigests,allowTestFixtures:true).isEmpty)
}

#endif

#if DEBUG
@Test func candidateAudioAuditionKeepsReleaseGateAndValidatesExactBinding() throws {
    let repo=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer {try? FileManager.default.removeItem(at:root)}
    var manifest=try JSONDecoder().decode(ContentManifest.self,from:Data(contentsOf:repo.appendingPathComponent("content/candidates/legacy-nine/manifest.json")))
    let bytes=Data("binding fixture, not speech".utf8)
    try bytes.write(to:root.appendingPathComponent("audio.wav"))
    let digest=try ContentPackLoader.assetDigest(path:"audio.wav",root:root)
    manifest.signs[0].pronunciation = .init(path:"audio.wav",sha256:digest,sourceVersion:1,text:manifest.signs[0].korean,language:"kor",reviewed:false,approved:false,reviewReference:"")
    #expect(try ContentPackLoader.candidatePronunciationURL(manifest:manifest,root:root,signID:"sign-01") != nil)
    #expect(try manifest.pronunciation(signID:"sign-01",assets:["audio.wav":digest],allowTestFixtures:true) == nil)
    #expect(!manifest.signs[0].pronunciation!.approved)
    var changed=manifest;changed.signs[0].korean="changed"
    #expect(try ContentPackLoader.candidatePronunciationURL(manifest:changed,root:root,signID:"sign-01") == nil)
    changed=manifest;changed.signs[0].sourceVersion=2
    #expect(try ContentPackLoader.candidatePronunciationURL(manifest:changed,root:root,signID:"sign-01") == nil)
    changed=manifest;changed.testOnly=false
    #expect(throws:ContentError.testOnly){try ContentPackLoader.candidatePronunciationURL(manifest:changed,root:root,signID:"sign-01")}
    try Data("tampered".utf8).write(to:root.appendingPathComponent("audio.wav"))
    #expect(try ContentPackLoader.candidatePronunciationURL(manifest:manifest,root:root,signID:"sign-01") == nil)
    try FileManager.default.removeItem(at:root.appendingPathComponent("audio.wav"))
    #expect(try ContentPackLoader.candidatePronunciationURL(manifest:manifest,root:root,signID:"sign-01") == nil)
}
#endif
