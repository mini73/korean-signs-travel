import Foundation
import Testing
@testable import TravelCore

actor FakeNotifications:NotificationService {
    var permission:NotificationAuthorization = .authorized
    var values:[String:ScheduledTripNotification]=[:]
    var foreignCount=0
    var failAdd=0
    var addCount=0
    var ignoreRemove=false
    func authorization() async -> NotificationAuthorization {permission}
    func requestAuthorization() async throws -> NotificationAuthorization {permission}
    func pending() async throws -> NotificationInventory {NotificationInventory(ids:Array(values.keys),requests:Array(values.values),foreignCount:foreignCount)}
    func add(_ request:ScheduledTripNotification,locale:String) async throws {
        addCount+=1;if failAdd == addCount {throw StorageError.closed};values[request.intent.requestID]=request
    }
    func remove(_ ids:[String]) async {if !ignoreRemove {for id in ids {values.removeValue(forKey:id)}}}
    func configure(permission:NotificationAuthorization = .authorized,foreign:Int=0,fail:Int=0,ignore:Bool=false) {self.permission=permission;foreignCount=foreign;failAdd=fail;ignoreRemove=ignore}
}
private func notificationScheduleFixture() throws -> NotificationSchedule {
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-05"),makeDayID:{UUID()})
    return try NotificationSchedule.build(catalog:TripCatalog().adding(trip),plans:PlanBook(),settings:NotificationSettings(eveningEnabled:true,eveningTime:LocalTime("20:00")),now:Instant(Date(timeIntervalSince1970:1793650000)))
}
@Test func notificationPartialFailureRetriesWithoutDuplicatesAndCancelsDeletedTargets() async throws {
    let service=FakeNotifications(),engine=NotificationReconciler(service:service),schedule=try notificationScheduleFixture()
    await service.configure(fail:2)
    await #expect(throws:StorageError.closed) {try await engine.apply(schedule,locale:"en")}
    #expect(try await service.pending().requests.count == 1)
    let result=try await engine.apply(schedule,locale:"en");#expect(result.scheduled == 3)
    #expect(try await engine.apply(schedule,locale:"en").scheduled == 3)
    #expect(try await service.pending().requests.count == 3)
    let empty=try NotificationSchedule.build(catalog:TripCatalog(),plans:PlanBook(),settings:NotificationSettings(),now:Instant(Date()))
    #expect(try await engine.apply(empty,locale:"en").scheduled == 0)
    #expect(try await service.pending().requests.isEmpty)
}
@Test func notificationPermissionCapacityAndRemoveVerificationAreSeparate() async throws {
    let service=FakeNotifications(),engine=NotificationReconciler(service:service,capacity:3),schedule=try notificationScheduleFixture()
    await service.configure(foreign:1)
    let limited=try await engine.apply(schedule,locale:"en")
    #expect(limited.scheduled == 2 && limited.deferred == 1)
    #expect(limited.through == schedule.requests[1].fireAt)
    await service.configure(permission:.denied,ignore:true)
    await #expect(throws:StorageError.corruptRecord) {try await engine.apply(schedule,locale:"en")}
    await service.configure(permission:.denied)
    let denied=try await engine.apply(schedule,locale:"en")
    #expect(denied.authorization == .denied && denied.scheduled == 0)
    #expect(try await service.pending().requests.isEmpty)
}

@Test func notificationCapacityKeepsSoonest64AndReportsRemainder() async throws {
    let service=FakeNotifications(),engine=NotificationReconciler(service:service)
    let trip=try Trip.newKorean(id:UUID(),name:"Long",start:LocalDate("2026-11-03"),end:LocalDate("2027-01-06"),makeDayID:{UUID()})
    let schedule=try NotificationSchedule.build(catalog:TripCatalog().adding(trip),plans:PlanBook(),settings:NotificationSettings(eveningEnabled:true,eveningTime:LocalTime("20:00")),now:Instant(Date(timeIntervalSince1970:1793650000)))
    let report=try await engine.apply(schedule,locale:"en")
    #expect(schedule.requests.count == 65 && report.scheduled == 64 && report.deferred == 1)
    #expect(report.through == schedule.requests[63].fireAt)
    #expect(try await service.pending().requests.allSatisfy{schedule.requests.prefix(64).contains($0)})
}
