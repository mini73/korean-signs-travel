#if DEBUG
import Foundation

// Process-local URL loading guard; no Mac-wide network or simulator settings change.
final class OfflineTestProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { ["http", "https"].contains(request.url?.scheme?.lowercased() ?? "") }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
    override func stopLoading() {}
    static func installAndVerify() async throws {
        guard URLProtocol.registerClass(Self.self) else { throw URLError(.unknown) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Self.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        do {
            _ = try await session.data(from: URL(string: "https://example.invalid/offline-test")!)
            throw URLError(.unknown)
        } catch let error as URLError where error.code == .notConnectedToInternet { }
    }
}
#endif
