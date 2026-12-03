import CryptoKit
import Foundation
import TravelCore

public actor LocalMediaFiles: MediaFiles {
    private let root: URL
    private let beforePromote: @Sendable () throws -> Void

    public init(root: URL) throws { try self.init(root: root, beforePromote: {}) }

    init(root: URL, beforePromote: @escaping @Sendable () throws -> Void) throws {
        self.root = root.standardizedFileURL
        self.beforePromote = beforePromote
        let stableRoot = root.standardizedFileURL
        try FileManager.default.createDirectory(at: stableRoot.appendingPathComponent("pending", isDirectory: true), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: stableRoot.appendingPathComponent("media", isDirectory: true), withIntermediateDirectories: true)
    }

    public func prepare(source: URL, request: MediaPreparationRequest) throws -> PreparedMedia {
        try request.validate()
        let source = source.standardizedFileURL
        guard source.isFileURL, FileManager.default.fileExists(atPath: source.path) else { throw MediaError.sourceUnavailable }
        let candidate = pendingDirectory.appendingPathComponent(request.token.uuidString + ".partial")
        let destination = mediaDirectory.appendingPathComponent(request.token.uuidString)
        guard !FileManager.default.fileExists(atPath: candidate.path), !FileManager.default.fileExists(atPath: destination.path) else { throw MediaError.destinationAlreadyExists }
        try FileManager.default.copyItem(at: source, to: candidate)
        let data = try Data(contentsOf: candidate, options: [.mappedIfSafe])
        guard !data.isEmpty else { throw MediaError.invalidRequest }
        let reference = try MediaReference(relativePath: "media/" + request.token.uuidString,
                                           checksum: SHA256.hash(data: data).hexString,
                                           byteCount: Int64(data.count), mediaType: request.mediaType)
        try beforePromote()
        try FileManager.default.moveItem(at: candidate, to: destination)
        try validate(reference)
        return try PreparedMedia(request: request, reference: reference)
    }

    public func read(_ reference: MediaReference) throws -> Data {
        let file = try fileURL(for: reference)
        guard FileManager.default.fileExists(atPath: file.path) else { throw MediaError.missingPreparedFile }
        let data = try Data(contentsOf: file, options: [.mappedIfSafe])
        try validate(data, against: reference)
        return data
    }

    public func validate(_ reference: MediaReference) throws { _ = try read(reference) }

    public func recoverPending() throws -> MediaRecovery {
        let candidates = try FileManager.default.contentsOfDirectory(at: pendingDirectory, includingPropertiesForKeys: nil)
        let tokens = candidates.compactMap { candidate -> String? in
            let name = candidate.lastPathComponent
            guard name.hasSuffix(".partial"), UUID(uuidString: String(name.dropLast(".partial".count))) != nil else { return nil }
            return String(name.dropLast(".partial".count))
        }.sorted()
        for token in tokens {
            try FileManager.default.removeItem(at: pendingDirectory.appendingPathComponent(token + ".partial"))
        }
        return MediaRecovery(removedCandidateTokens: tokens)
    }

    func preparePlanPhoto(source:URL,request:MediaPreparationRequest) throws -> PreparedMedia {
        try request.validate()
        guard !FileManager.default.fileExists(atPath:pendingDirectory.appendingPathComponent(request.token.uuidString+".partial").path),
              !FileManager.default.fileExists(atPath:mediaDirectory.appendingPathComponent(request.token.uuidString).path) else {throw MediaError.destinationAlreadyExists}
        let journal=root.appendingPathComponent("plan-photo-candidates",isDirectory:true)
        try FileManager.default.createDirectory(at:journal,withIntermediateDirectories:true)
        try Data().write(to:journal.appendingPathComponent(request.token.uuidString),options:.atomic)
        return try prepare(source:source,request:request)
    }
    func recoverPlanCandidates(referenced:Set<String>) throws {
        let journal=root.appendingPathComponent("plan-photo-candidates",isDirectory:true)
        guard FileManager.default.fileExists(atPath:journal.path) else {return}
        for marker in try FileManager.default.contentsOfDirectory(at:journal,includingPropertiesForKeys:nil) {
            let token=marker.lastPathComponent
            guard UUID(uuidString:token)?.uuidString == token else {throw MediaError.invalidRequest}
            if !referenced.contains("media/"+token) {
                for file in [mediaDirectory.appendingPathComponent(token),pendingDirectory.appendingPathComponent(token+".partial")] where FileManager.default.fileExists(atPath:file.path) {
                    guard try FileManager.default.attributesOfItem(atPath:file.path)[.type] as? FileAttributeType == .typeRegular else {throw MediaError.invalidRequest}
                    try FileManager.default.removeItem(at:file)
                }
            }
            try FileManager.default.removeItem(at:marker)
        }
    }

    // Called only under the store's exclusive gate after checking all saved references.
    func removeOwnedFile(_ reference:MediaReference) throws {
        try reference.validate()
        let file=try fileURL(for:reference)
        guard FileManager.default.fileExists(atPath:file.path) else {return}
        let attributes=try FileManager.default.attributesOfItem(atPath:file.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular else {throw MediaError.invalidRequest}
        try validate(reference)
        try FileManager.default.removeItem(at:file)
    }

    private var pendingDirectory: URL { root.appendingPathComponent("pending", isDirectory: true) }
    private var mediaDirectory: URL { root.appendingPathComponent("media", isDirectory: true) }

    private func fileURL(for reference: MediaReference) throws -> URL {
        guard reference.byteCount >= 0, !reference.checksum.isEmpty, !reference.mediaType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              reference.relativePath.hasPrefix("media/"), !reference.relativePath.contains(".."),
              let token = UUID(uuidString: String(reference.relativePath.dropFirst("media/".count))),
              reference.relativePath == "media/" + token.uuidString else { throw MediaError.invalidRequest }
        return mediaDirectory.appendingPathComponent(token.uuidString)
    }

    private func validate(_ data: Data, against reference: MediaReference) throws {
        guard Int64(data.count) == reference.byteCount else { throw MediaError.checksumMismatch }
        guard SHA256.hash(data: data).hexString == reference.checksum else { throw MediaError.checksumMismatch }
    }
}

private extension Digest {
    var hexString: String { map { String(format: "%02x", $0) }.joined() }
}
