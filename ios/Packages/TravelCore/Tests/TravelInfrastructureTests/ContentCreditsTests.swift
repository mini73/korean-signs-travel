import Foundation
import Testing
@testable import TravelInfrastructure

@Test func contentCreditsRejectExecutableURLsAndDuplicateIDs() throws {
    func data(_ source:String,_ extra:String="") -> Data {Data("[{\"signID\":\"sign-01\",\"author\":\"Photographer\",\"sourceURL\":\"\(source)\",\"license\":\"CC BY-SA 4.0\",\"licenseURL\":\"https://creativecommons.org/licenses/by-sa/4.0/\",\"changes\":\"Full frame resized\"}\(extra)]".utf8)}
    let valid=try ContentCredits.decode(data("https://commons.wikimedia.org/wiki/File:Sign.jpg"))
    #expect(valid.count == 1)
    #expect(valid[0].signID == "sign-01")
    #expect(throws:(any Error).self){try ContentCredits.decode(data("javascript:alert(1)"))}
    #expect(throws:(any Error).self){try ContentCredits.decode(data("file:///private/data"))}
    let publicDomain=Data("[{\"signID\":\"public-domain\",\"author\":\"Photographer\",\"sourceURL\":\"https://commons.wikimedia.org/wiki/File:Sign.jpg\",\"license\":\"Public domain\",\"licenseURL\":null,\"changes\":\"Unchanged\"}]".utf8)
    #expect(try ContentCredits.decode(publicDomain).first?.licenseURL == nil)
    let duplicated=try JSONEncoder().encode([valid[0],valid[0]])
    #expect(throws:(any Error).self){try ContentCredits.decode(duplicated)}
}
