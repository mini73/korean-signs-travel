import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

private enum BookWriteTestError:Error {case injected}
private let png=Data(base64Encoded:"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aX1sAAAAASUVORK5CYII=")!
@Test func bookExportFilesystemFailureAndAlreadyCancelledTaskPreserveExistingBytes() async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:root)}
    let bytes=Data("Existing file, not an export directory".utf8);try bytes.write(to:root)
    let writer=LocalBookExportFiles(root:root)
    await #expect(throws:(any Error).self) {try await writer.write(pageCount:1){_ in png}}
    #expect(try Data(contentsOf:root) == bytes)
    let cancelled=Task {
        withUnsafeCurrentTask{$0?.cancel()}
        return try await writer.write(pageCount:1){_ in throw BookWriteTestError.injected}
    }
    await #expect(throws:CancellationError.self) {try await cancelled.value}
    #expect(try Data(contentsOf:root) == bytes)
}
@Test func bookExportFailureCancellationRetryKeepPreviousFilesAndNeverPublishPartialSet() async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:root)}
    let writer=LocalBookExportFiles(root:root)
    let first=try await writer.write(pageCount:2){_ in png}
    #expect(first.count == 2 && first.allSatisfy{(try? Data(contentsOf:$0)) == png})
    await #expect(throws:BookWriteTestError.self) {try await writer.write(pageCount:3){n in if n == 1 {throw BookWriteTestError.injected};return png}}
    await #expect(throws:CancellationError.self) {try await writer.write(pageCount:3){n in if n == 1 {throw CancellationError()};return png}}
    #expect(try FileManager.default.contentsOfDirectory(atPath:root.path).count == 1)
    let retry=try await writer.write(pageCount:3){_ in png}
    #expect(Set(first).isDisjoint(with:retry))
    #expect(first.allSatisfy{(try? Data(contentsOf:$0)) == png})
    #expect(try FileManager.default.contentsOfDirectory(atPath:root.path).count == 2)
    await #expect(throws:StorageError.invalidRequest) {try await writer.write(pageCount:0){_ in png}}
}
