import Foundation

public struct NotificationSettings:Codable,Sendable,Equatable {
    public let schemaVersion:Int
    public let visitsEnabled:Bool
    public let eveningEnabled:Bool
    public let eveningTime:LocalTime?
    public init(visitsEnabled:Bool=false,eveningEnabled:Bool=false,eveningTime:LocalTime?=nil) throws {
        schemaVersion=1;self.visitsEnabled=visitsEnabled;self.eveningEnabled=eveningEnabled;self.eveningTime=eveningTime;try validate()
    }
    private func validate() throws {
        guard schemaVersion == 1 else {throw StorageError.unsupportedSchema}
        guard !eveningEnabled || eveningTime != nil else {throw StorageError.invalidRequest}
    }
    public init(from decoder:any Decoder) throws {
        try rejectUnknownTripFields(decoder,allowed:["schemaVersion","visitsEnabled","eveningEnabled","eveningTime"])
        let c=try decoder.container(keyedBy:CodingKeys.self)
        schemaVersion=try c.decode(Int.self,forKey:.schemaVersion);visitsEnabled=try c.decode(Bool.self,forKey:.visitsEnabled)
        eveningEnabled=try c.decode(Bool.self,forKey:.eveningEnabled);eveningTime=try c.decodeIfPresent(LocalTime.self,forKey:.eveningTime);try validate()
    }
}
public struct NotificationSettingsRepository:Sendable {
    private let storage:any SnapshotStore
    public static let id=UUID(uuidString:"00000000-0000-0000-0000-000000000006")!
    public init(storage:any SnapshotStore) {self.storage=storage}
    public func load() async throws -> VersionedCheckpoint<NotificationSettings>? {
        guard let value=try await TravelRepository(storage:storage).load(id:Self.id) else {return nil}
        return VersionedCheckpoint(revision:value.revision,checkpoint:try JSONDecoder().decode(NotificationSettings.self,from:value.checkpoint.graph))
    }
    public func commit(_ settings:NotificationSettings,revision:Int64,operationID:UUID) async throws -> VersionedCheckpoint<NotificationSettings> {
        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        let graph=try encoder.encode(settings)
        let saved=try await TravelRepository(storage:storage).commit(id:Self.id,expectedRevision:revision,operationID:operationID,checkpoint:TravelCheckpoint(graph:graph))
        guard saved.revision == revision+1,saved.checkpoint.graph == graph else {throw StorageError.corruptRecord}
        return VersionedCheckpoint(revision:saved.revision,checkpoint:settings)
    }
}
