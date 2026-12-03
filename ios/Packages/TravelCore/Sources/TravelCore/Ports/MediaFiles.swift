import Foundation

public enum MediaError: Error, Equatable {
    case invalidRequest
    case sourceUnavailable
    case destinationAlreadyExists
    case checksumMismatch
    case missingPreparedFile
}

// The IDs bind an asynchronous file result to its original editor; D09 owns draft persistence.
public struct MediaPreparationRequest: Sendable, Equatable {
    public let tripID: UUID?
    public let draftID: UUID
    public let revision: Int64
    public let token: UUID
    public let mediaType: String

    public init(tripID: UUID?, draftID: UUID, revision: Int64, token: UUID, mediaType: String) {
        self.tripID = tripID; self.draftID = draftID; self.revision = revision; self.token = token; self.mediaType = mediaType
    }

    public func validate() throws {
        guard revision >= 0, !mediaType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw MediaError.invalidRequest }
    }
}

public struct MediaReference: Sendable, Equatable, Codable {
    public let relativePath: String
    public let checksum: String
    public let byteCount: Int64
    public let mediaType: String

    public init(relativePath: String, checksum: String, byteCount: Int64, mediaType: String) throws {
        self.relativePath = relativePath; self.checksum = checksum; self.byteCount = byteCount; self.mediaType = mediaType
        try validate()
    }

    public func validate() throws {
        guard byteCount > 0, !mediaType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              checksum.count == 64, checksum.allSatisfy({ "0123456789abcdef".contains($0) }),
              relativePath.hasPrefix("media/"), let token = UUID(uuidString: String(relativePath.dropFirst("media/".count))),
              relativePath == "media/" + token.uuidString else { throw MediaError.invalidRequest }
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(relativePath: values.decode(String.self, forKey: .relativePath),
                      checksum: values.decode(String.self, forKey: .checksum),
                      byteCount: values.decode(Int64.self, forKey: .byteCount),
                      mediaType: values.decode(String.self, forKey: .mediaType))
    }
}

public struct PreparedMedia: Sendable, Equatable {
    public let request: MediaPreparationRequest
    public let reference: MediaReference
    package init(request: MediaPreparationRequest, reference: MediaReference) throws {
        try request.validate()
        try reference.validate()
        guard reference.relativePath == "media/" + request.token.uuidString, reference.mediaType == request.mediaType else { throw MediaError.invalidRequest }
        self.request = request; self.reference = reference
    }
}

public struct MediaRecovery: Sendable, Equatable {
    public let removedCandidateTokens: [String]
    public init(removedCandidateTokens: [String]) { self.removedCandidateTokens = removedCandidateTokens }
}

public protocol MediaFiles: Sendable {
    func prepare(source: URL, request: MediaPreparationRequest) async throws -> PreparedMedia
    func read(_ reference: MediaReference) async throws -> Data
    func validate(_ reference: MediaReference) async throws
    func recoverPending() async throws -> MediaRecovery
}
