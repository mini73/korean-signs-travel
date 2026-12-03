import Foundation
import CoreData
import TravelCore

// Every managed object stays inside this private context's queue.
public final class CoreDataSnapshotStore: SnapshotStore, BackupSnapshotSource, StorageReadinessChecking, @unchecked Sendable {
    private let context: NSManagedObjectContext
    private let beforeSave: @Sendable () throws -> Void
    private var closed = false

    public convenience init(url: URL) throws { try self.init(url: url, readOnly: false, beforeSave: {}) }

    init(url: URL, readOnly: Bool = false, completeProtection: Bool = false, beforeSave: @escaping @Sendable () throws -> Void = {}) throws {
        let exists = FileManager.default.fileExists(atPath: url.path)
        if exists {
            let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: NSSQLiteStoreType, at: url, options: nil)
            guard metadata[NSStoreModelVersionIdentifiersKey] as? [String] == ["KSTSnapshotV1"] else { throw StorageError.unsupportedSchema }
        }
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: Self.model())
        var options:[AnyHashable:Any] = [
            NSMigratePersistentStoresAutomaticallyOption: false,
            NSInferMappingModelAutomaticallyOption: false,
            NSReadOnlyPersistentStoreOption: readOnly
        ]
        #if os(iOS)
        if completeProtection {options[NSPersistentStoreFileProtectionKey]=FileProtectionType.complete.rawValue}
        #endif
        let persistent=try coordinator.addPersistentStore(type: .sqlite, at: url, options:options)
        #if os(iOS)
        if completeProtection {
            guard persistent.options?[NSPersistentStoreFileProtectionKey] as? String == FileProtectionType.complete.rawValue else {throw StorageError.invalidRequest}
        }
        #else
        _ = persistent
        #endif
        context = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        context.mergePolicy = NSMergePolicy(merge: .errorMergePolicyType)
        context.undoManager = nil
        self.beforeSave = beforeSave
    }

    public func checkReadiness() async throws -> StorageReadiness {
        try await context.perform { [self] in
            guard !closed else { throw StorageError.closed }
            return .ready
        }
    }

    public func read(_ key: SnapshotKey) async throws -> StoredSnapshot? {
        try Task.checkCancellation()
        return try await context.perform { [self] in
            guard !closed else { throw StorageError.closed }
            context.reset()
            guard let row = try fetch("Snapshot", key: key.storageKey) else { return nil }
            return try snapshot(row, key: key)
        }
    }

    public func commit(operationID: UUID, changes: [SnapshotMutation]) async throws -> CommitReceipt {
        try Task.checkCancellation()
        guard !changes.isEmpty, Set(changes.map(\.key)).count == changes.count,
              changes.allSatisfy({ $0.expectedRevision >= 0 && $0.expectedRevision < Int64.max }) else { throw StorageError.invalidRequest }
        let ordered = changes.sorted { $0.key.storageKey < $1.key.storageKey }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let request = try encoder.encode(ordered)
        let cancellation = SaveCancellation()
        return try await withTaskCancellationHandler {
          try await context.perform { [self] in
            try cancellation.check()
            guard !closed else { throw StorageError.closed }
            context.reset()
            do {
                if let prior = try fetch("Operation", key: operationID.uuidString) {
                    guard prior.value(forKey: "request") as? Data == request else { throw StorageError.operationMismatch }
                    guard let result = prior.value(forKey: "receipt") as? Data else { throw StorageError.corruptRecord }
                    return try JSONDecoder().decode(CommitReceipt.self, from: result)
                }
                var saved: [StoredSnapshot] = []
                for change in ordered {
                    let old = try fetch("Snapshot", key: change.key.storageKey)
                    let oldRevision = try old.map { try snapshot($0, key: change.key).revision } ?? 0
                    guard oldRevision == change.expectedRevision else { throw StorageError.revisionConflict }
                    let row = old ?? NSEntityDescription.insertNewObject(forEntityName: "Snapshot", into: context)
                    let revision = oldRevision + 1
                    row.setValue(change.key.storageKey, forKey: "key")
                    row.setValue(revision, forKey: "revision")
                    row.setValue(change.payload, forKey: "payload")
                    saved.append(StoredSnapshot(key: change.key, revision: revision, payload: change.payload))
                }
                let receipt = CommitReceipt(operationID: operationID, snapshots: saved)
                let operation = NSEntityDescription.insertNewObject(forEntityName: "Operation", into: context)
                operation.setValue(operationID.uuidString, forKey: "key")
                operation.setValue(request, forKey: "request")
                operation.setValue(try encoder.encode(receipt), forKey: "receipt")
                try beforeSave()
                try cancellation.check()
                try context.save()
                // Once committed, return the receipt even if the caller is cancelled.
                return receipt
            } catch {
                context.rollback()
                throw error
            }
          }
        } onCancel: { cancellation.cancel() }
    }

    public func captureForBackup() async throws -> [StoredSnapshot] {
        try Task.checkCancellation()
        let captured = try await context.perform { [self] in
            guard !closed else { throw StorageError.closed }
            let reader = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
            reader.persistentStoreCoordinator = context.persistentStoreCoordinator
            return try reader.performAndWait {
                try reader.setQueryGenerationFrom(.current)
                defer { reader.reset() }
                let request = NSFetchRequest<NSManagedObject>(entityName: "Snapshot")
                request.returnsObjectsAsFaults = false
                return try reader.fetch(request).map { row in
                    guard let raw = row.value(forKey: "key") as? String else { throw StorageError.corruptRecord }
                    let parts = raw.split(separator: ":", omittingEmptySubsequences: false)
                    guard parts.count == 2, let scope = StorageScope(rawValue: String(parts[0])),
                          let id = UUID(uuidString: String(parts[1])) else { throw StorageError.corruptRecord }
                    let key = SnapshotKey(scope: scope, id: id)
                    guard key.storageKey == raw else { throw StorageError.corruptRecord }
                    return try snapshot(row, key: key)
                }.sorted { $0.key.storageKey < $1.key.storageKey }
            }
        }
        try Task.checkCancellation()
        return captured
    }

    // Used only for a newly created, isolated generation, never an in-place restore.
    func installValidatedSnapshot(_ snapshot:BackupSnapshot) async throws {
        try await context.perform { [self] in
            guard !closed else {throw StorageError.closed}
            guard try context.count(for:NSFetchRequest<NSFetchRequestResult>(entityName:"Snapshot"))==0,
                  try context.count(for:NSFetchRequest<NSFetchRequestResult>(entityName:"Operation"))==0 else {throw StorageError.invalidRequest}
            do {
                for record in snapshot.records {
                    let row=NSEntityDescription.insertNewObject(forEntityName:"Snapshot",into:context)
                    row.setValue(record.key.storageKey,forKey:"key")
                    row.setValue(record.revision,forKey:"revision")
                    row.setValue(record.payload,forKey:"payload")
                }
                try beforeSave();try Task.checkCancellation();try context.save()
            } catch {context.rollback();throw error}
        }
    }

    public func close() async throws {
        try await context.perform { [self] in
            guard !closed else { return }
            context.reset()
            if let coordinator = context.persistentStoreCoordinator {
                for store in coordinator.persistentStores { try coordinator.remove(store) }
            }
            closed = true
        }
    }

    private func fetch(_ entity: String, key: String) throws -> NSManagedObject? {
        let request = NSFetchRequest<NSManagedObject>(entityName: entity)
        request.predicate = NSPredicate(format: "key == %@", key)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }
    private func snapshot(_ row: NSManagedObject, key: SnapshotKey) throws -> StoredSnapshot {
        guard let revision = row.value(forKey: "revision") as? Int64, revision > 0,
              let payload = row.value(forKey: "payload") as? Data else { throw StorageError.corruptRecord }
        return StoredSnapshot(key: key, revision: revision, payload: payload)
    }
    private static func model() -> NSManagedObjectModel {
        func entity(_ name: String, _ fields: [(String, NSAttributeType)]) -> NSEntityDescription {
            let entity = NSEntityDescription(); entity.name = name; entity.managedObjectClassName = "NSManagedObject"
            entity.properties = fields.map { name, type in
                let attribute = NSAttributeDescription(); attribute.name = name; attribute.attributeType = type; attribute.isOptional = false
                return attribute
            }
            entity.uniquenessConstraints = [["key"]]
            return entity
        }
        let model = NSManagedObjectModel()
        model.versionIdentifiers = ["KSTSnapshotV1"]
        model.entities = [entity("Snapshot", [("key", .stringAttributeType), ("revision", .integer64AttributeType), ("payload", .binaryDataAttributeType)]),
                          entity("Operation", [("key", .stringAttributeType), ("request", .binaryDataAttributeType), ("receipt", .binaryDataAttributeType)])]
        return model
    }
}

private final class SaveCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    func cancel() { lock.withLock { cancelled = true } }
    func check() throws {
        if lock.withLock({ cancelled }) { throw CancellationError() }
    }
}
