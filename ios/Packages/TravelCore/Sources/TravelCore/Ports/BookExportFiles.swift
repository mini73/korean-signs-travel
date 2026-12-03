import Foundation

public protocol BookExportFiles:Sendable {
    func write(pageCount:Int,page:@escaping @Sendable (Int) async throws -> Data) async throws -> [URL]
}
