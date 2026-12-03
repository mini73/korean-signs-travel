import Foundation
import Testing
@testable import TravelCore

@Test func pronunciationRequiresExactIDTextVersionApprovalAndBytes() throws {
    var m=sampleManifest()
    m.signs[0].pronunciation = .init(path:"audio/test.wav",sha256:String(repeating:"b",count:64),sourceVersion:1,text:"시험",language:"kor",reviewed:true,approved:true,reviewReference:"SYNTHETIC TEST ONLY")
    let assets=["audio/test.wav":String(repeating:"b",count:64)]
    #expect(try m.pronunciation(signID:"test-sign",assets:assets,allowTestFixtures:true)?.path == "audio/test.wav")
    #expect(try m.pronunciation(signID:"renamed",assets:assets,allowTestFixtures:true) == nil)
    let good=m
    for variant in 0..<7 {
        m=good
        switch variant {
        case 0: m.signs[0].pronunciation?.reviewed=false
        case 1: m.signs[0].pronunciation?.approved=false
        case 2: m.signs[0].pronunciation?.sourceVersion=2
        case 3: m.signs[0].pronunciation?.text="다른 말"
        case 4: m.signs[0].pronunciation?.language="eng"
        case 5: m.signs[0].pronunciation?.reviewReference=" "
        default: m.signs[0].reviewed=false
        }
        #expect(try m.pronunciation(signID:"test-sign",assets:assets,allowTestFixtures:true) == nil)
    }
    #expect(try good.pronunciation(signID:"test-sign",assets:[:],allowTestFixtures:true) == nil)
    #expect(try good.pronunciation(signID:"test-sign",assets:["audio/test.wav":"tampered"],allowTestFixtures:true) == nil)
    m=good;m.signs[0].pronunciation?.path="../private.wav"
    #expect(throws:ContentError.self) {try m.validate(allowTestFixtures:true)}
}

@Test func oldContentWithoutAudioStillDecodesAndRoundTrips() throws {
    let original=sampleManifest(), data=try JSONEncoder().encode(original)
    let decoded=try JSONDecoder().decode(ContentManifest.self,from:data)
    #expect(decoded.signs[0].pronunciation == nil)
    #expect(try decoded.pronunciation(signID:"test-sign",assets:[:],allowTestFixtures:true) == nil)
    #expect(decoded.signs[0].id == original.signs[0].id)
}
