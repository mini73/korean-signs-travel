import Foundation

public enum NotificationAuthorization:String,Sendable {case notDetermined,denied,authorized,provisional}
public struct NotificationInventory:Sendable {
    public let ids:[String]
    public let requests:[ScheduledTripNotification]
    public let foreignCount:Int
    public init(ids:[String],requests:[ScheduledTripNotification],foreignCount:Int) {self.ids=ids;self.requests=requests;self.foreignCount=foreignCount}
}
public protocol NotificationService:Sendable {
    func authorization() async -> NotificationAuthorization
    func requestAuthorization() async throws -> NotificationAuthorization
    func pending() async throws -> NotificationInventory
    func add(_ request:ScheduledTripNotification,locale:String) async throws
    func remove(_ ids:[String]) async
}
public struct NotificationReconciliation:Sendable,Equatable {
    public let authorization:NotificationAuthorization
    public let scheduled:Int
    public let deferred:Int
    public let through:Instant?
}
// The caller serializes reconciliations; a failed partial run is recomputed from persisted records.
public struct NotificationReconciler:Sendable {
    private let service:any NotificationService
    private let capacity:Int
    public init(service:any NotificationService,capacity:Int=64) {self.service=service;self.capacity=max(0,capacity)}
    public func apply(_ schedule:NotificationSchedule,locale:String) async throws -> NotificationReconciliation {
        let authorization=await service.authorization(),before=try await service.pending()
        let allowed=authorization == .authorized || authorization == .provisional
        let wanted=allowed ? Array(schedule.requests.prefix(max(0,capacity-before.foreignCount))):[]
        let ids=Set(wanted.map{$0.intent.requestID})
        await service.remove(before.ids.filter{!ids.contains($0)})
        for request in wanted {try Task.checkCancellation();try await service.add(request,locale:locale)}
        let after=try await service.pending()
        guard Set(after.ids) == ids,after.requests.count == wanted.count,
              wanted.allSatisfy({after.requests.contains($0)}) else {throw StorageError.corruptRecord}
        return NotificationReconciliation(authorization:authorization,scheduled:wanted.count,deferred:allowed ? schedule.requests.count-wanted.count:0,through:wanted.last?.fireAt)
    }
}
