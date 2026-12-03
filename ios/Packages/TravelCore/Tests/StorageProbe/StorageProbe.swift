// Synthetic process-restart probe; this executable is not linked into the iPhone app.
import Foundation
import Darwin
import TravelCore
import TravelInfrastructure

@main
struct StorageProbe {
    static func main() async throws {
        if CommandLine.arguments.count==3,CommandLine.arguments[1].hasPrefix("restore-") {
            try await restoreProbe(mode:CommandLine.arguments[1],root:URL(fileURLWithPath:CommandLine.arguments[2]));return
        }
        guard CommandLine.arguments.count == 3, ["write", "read", "learning-write", "learning-read"].contains(CommandLine.arguments[1]) else { throw StorageError.invalidRequest }
        let mode = CommandLine.arguments[1]
        let url = URL(fileURLWithPath: CommandLine.arguments[2])
        if mode.hasSuffix("write"), FileManager.default.fileExists(atPath: url.path) { throw StorageError.invalidRequest }
        let store = try CoreDataSnapshotStore(url: url)
        let repository: any LearningStore = LearningRepository(storage: store)
        let id = UUID(uuidString: "00000000-0000-0000-0000-000000000007")!
        if mode.hasPrefix("learning-") {
            let app = LearningEngine(store: repository, id: id, now: { try Instant(Date(timeIntervalSince1970: 1_700_000_000)) }, makeID: { UUID() })
            var state = try await app.restore()
            if mode == "learning-write" {
                state = try await app.start(eligibleIDs: ["synthetic-a", "synthetic-b"], locale: "en")
                guard let token = state.token else { throw LearningError.invalidState }
                state = try await app.reveal(token: token)
                guard let token = state.token else { throw LearningError.invalidState }
                state = try await app.rate(.know, token: token)
                guard let token = state.token else { throw LearningError.invalidState }
                _ = try await app.reveal(token: token)
            } else {
                guard state.document.events.count == 1, state.document.run?.currentID == "synthetic-b",
                      state.document.run?.revealed == true, let eventID = state.document.undo?.eventID else { throw LearningError.invalidState }
                let undone = try await app.undo(eventID: eventID)
                guard undone.document.run?.currentID == "synthetic-a", undone.document.run?.revealed == true,
                      undone.document.progress.isEmpty else { throw LearningError.invalidState }
            }
            try await store.close()
            print("PASS: synthetic process \(mode)")
            return
        }
        let operationID = UUID(uuidString: "00000000-0000-0000-0000-000000000070")!
        let candidate = LearningCheckpoint(events: Data("[\"synthetic-event\"]".utf8), progress: Data("{}".utf8),
            queue: Data("[]".utf8), session: Data("{\"card\":\"synthetic\"}".utf8), undo: nil, studiedSignIDs: ["synthetic-sign"])
        if mode == "write" {
            _ = try await repository.commit(id: id, expectedRevision: 0, operationID: operationID, checkpoint: candidate)
            // Simulate the UI never receiving/applying a successful save result.
        } else {
            guard let loaded = try await repository.load(id: id), loaded.revision == 1, loaded.checkpoint == candidate else { throw StorageError.corruptRecord }
            let retried = try await repository.commit(id: id, expectedRevision: 0, operationID: operationID, checkpoint: candidate)
            guard retried == loaded else { throw StorageError.corruptRecord }
        }
        try await store.close()
        print("PASS: synthetic process \(mode)")
    }
}

private struct EmptyRestoreProbe:BackupSnapshotSource {
    func captureForBackup() -> [StoredSnapshot] {[]}
}
private func restoreProbe(mode:String,root:URL) async throws {
    guard root.lastPathComponent.hasPrefix("kst-private-restore-probe-") else {throw StorageError.invalidRequest}
    let app=root.appendingPathComponent("app")
    if mode=="restore-before" || mode=="restore-after" {
        guard !FileManager.default.fileExists(atPath:root.path) else {throw StorageError.invalidRequest}
        let phase:RestorePhase=mode=="restore-before" ? .willPublish:.didPublish
        let store=try LocalRestoreStore(root:app,checkpoint:{if $0==phase {kill(getpid(),SIGKILL)}})
        let trip=try Trip.newKorean(id:UUID(),name:"Synthetic old",start:LocalDate("2026-11-05"),end:LocalDate("2026-11-05"),makeDayID:{UUID()})
        let key=SnapshotKey(scope:.travel,id:UUID(uuidString:"00000000-0000-0000-0000-000000000003")!)
        let payload=try JSONEncoder().encode(TravelCheckpoint(graph:JSONEncoder().encode(TripCatalog().adding(trip))))
        _ = try await store.client().commit(operationID:UUID(),changes:[SnapshotMutation(key:key,expectedRevision:0,payload:payload)])
        let media=try LocalMediaFiles(root:root.appendingPathComponent("source"))
        let input=try await LocalBackupPackages(root:root.appendingPathComponent("export")).prepare(source:EmptyRestoreProbe(),media:media,contentReferences:[])
        let preview=try await store.preview(input.directory)
        _ = try await store.restore(preview,confirmed:true)
        throw StorageError.invalidRequest
    }
    guard mode=="restore-check-before" || mode=="restore-check-after" else {throw StorageError.invalidRequest}
    let store=try LocalRestoreStore(root:app)
    try await store.recoverInterrupted()
    let rows=try await store.client().captureForBackup()
    guard rows.count==(mode=="restore-check-before" ? 1:0) else {throw StorageError.corruptRecord}
    try await store.close()
    print("PASS: synthetic restore process recovery")
}
