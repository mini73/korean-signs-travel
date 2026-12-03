import Foundation
import TravelCore

public actor LocalBookExportFiles:BookExportFiles {
    private let root:URL
    public init(root:URL) {self.root=root}
    public func write(pageCount:Int,page:@escaping @Sendable (Int) async throws -> Data) async throws -> [URL] {
        guard pageCount>0 else {throw StorageError.invalidRequest}
        try Task.checkCancellation()
        let folder=root.appendingPathComponent(UUID().uuidString,isDirectory:true)
        do {
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            var files:[URL]=[]
            for index in 0..<pageCount {
                try Task.checkCancellation()
                let data=try await page(index)
                guard !data.isEmpty else {throw StorageError.invalidRequest}
                try Task.checkCancellation()
                let file=folder.appendingPathComponent(String(format:"page-%04d.png",index+1))
                try data.write(to:file,options:.atomic)
                guard try Data(contentsOf:file) == data else {throw StorageError.corruptRecord}
                files.append(file)
            }
            try Task.checkCancellation()
            return files
        } catch {
            // This invocation owns only its new folder; previous exports are never overwritten.
            try? FileManager.default.removeItem(at:folder)
            throw error
        }
    }
}
