import Foundation
import TravelCore

public struct ContentCredits: Codable, Sendable, Equatable {
    public let signID: String
    public let author: String
    public let sourceURL: URL
    public let license: String
    public let licenseURL: URL?
    public let changes: String

    public static func decode(_ data: Data) throws -> [ContentCredits] {
        let rows=try JSONDecoder().decode([ContentCredits].self,from:data)
        guard Set(rows.map(\.signID)).count == rows.count else {throw ContentError.invalidManifest}
        for row in rows {
            guard !row.signID.isEmpty, !row.author.isEmpty, !row.license.isEmpty else {throw ContentError.invalidManifest}
            for url in [row.sourceURL,row.licenseURL].compactMap({$0}) {
                guard url.scheme == "https", url.host != nil, url.user == nil, url.password == nil else {throw ContentError.invalidManifest}
            }
        }
        return rows
    }
}
