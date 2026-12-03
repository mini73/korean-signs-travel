import Foundation

public enum BackupContractError: Error, Equatable { case unsupportedVersion, invalidManifest }

/// Inventory contract only. File bytes and record relationships require staging validation.
public struct BackupManifest: Codable, Sendable, Equatable {
    public enum Category: String, Codable, Sendable, CaseIterable {
        case trips, plans, savedPlaces, learning, completedQuizzes, settings, diaries, deletedPlanSources, drafts
    }
    public enum ContentAvailability: Sendable { case requiresAssetVerification }
    public struct ContentReference: Codable, Sendable, Equatable {
        public let id:String
        public let version:Int
        public init(id:String,version:Int) {self.id=id;self.version=version}
    }
    public struct DataFile: Codable, Sendable, Equatable {
        public let category:Category
        public let path:String
        public let schemaVersion:Int
        public let byteCount:Int64
        public let sha256:String
        public init(category:Category,schemaVersion:Int,byteCount:Int64,sha256:String) {
            self.category=category;path="data/"+category.rawValue+".json"
            self.schemaVersion=schemaVersion;self.byteCount=byteCount;self.sha256=sha256
        }
    }
    public let formatVersion:Int
    public let id:UUID
    public let createdAt:Date
    public let dataFiles:[DataFile]
    public let media:[MediaReference]
    public let contentReferences:[ContentReference]
    public var contentAvailability:ContentAvailability {.requiresAssetVerification}

    public init(id:UUID,createdAt:Date,dataFiles:[DataFile],media:[MediaReference],contentReferences:[ContentReference]) throws {
        formatVersion=1;self.id=id;self.createdAt=createdAt;self.dataFiles=dataFiles;self.media=media;self.contentReferences=contentReferences
        try validate()
    }
    /// Caller supplies references from saved diaries and drafts; no file I/O occurs here.
    public func validateMediaReferences(_ references:[MediaReference]) throws {
        let inventory=Dictionary(uniqueKeysWithValues:media.map{($0.relativePath,$0)})
        guard references.allSatisfy({inventory[$0.relativePath] == $0}) else {throw BackupContractError.invalidManifest}
    }
    private func validate() throws {
        guard createdAt.timeIntervalSince1970.isFinite,
              dataFiles.count == Category.allCases.count,
              Set(dataFiles.map(\.category)) == Set(Category.allCases),
              dataFiles.allSatisfy({$0.path == "data/"+$0.category.rawValue+".json" && $0.schemaVersion > 0 && $0.byteCount > 0 && $0.sha256.count == 64 && $0.sha256.allSatisfy{"0123456789abcdef".contains($0)}}),
              Set(media.map(\.relativePath)).count == media.count,
              Set(contentReferences.map(\.id)).count == contentReferences.count,
              contentReferences.allSatisfy({!$0.id.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && $0.version > 0}) else {throw BackupContractError.invalidManifest}
        try media.forEach {try $0.validate()}
    }
    public init(from decoder:any Decoder) throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        guard try c.decode(Int.self,forKey:.formatVersion) == 1 else {throw BackupContractError.unsupportedVersion}
        try self.init(id:c.decode(UUID.self,forKey:.id),createdAt:c.decode(Date.self,forKey:.createdAt),dataFiles:c.decode([DataFile].self,forKey:.dataFiles),media:c.decode([MediaReference].self,forKey:.media),contentReferences:c.decode([ContentReference].self,forKey:.contentReferences))
    }
}
