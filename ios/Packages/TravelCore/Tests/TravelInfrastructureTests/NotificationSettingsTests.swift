import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

@Test func notificationSettingsStartOffAndRequireExplicitEveningTime() throws {
    let initial=try NotificationSettings()
    #expect(!initial.visitsEnabled && !initial.eveningEnabled && initial.eveningTime == nil)
    #expect(throws:StorageError.invalidRequest) {try NotificationSettings(eveningEnabled:true)}
    let active=try NotificationSettings(visitsEnabled:true,eveningEnabled:true,eveningTime:LocalTime("21:17"))
    #expect(try JSONDecoder().decode(NotificationSettings.self,from:JSONEncoder().encode(active)) == active)
}
@Test func notificationSettingsAtomicFailureRetryAndReopenPreserveOtherRecords() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let store=try CoreDataSnapshotStore(url:url),key=SnapshotKey(scope:.travel,id:UUID())
    let original=try await store.commit(operationID:UUID(),changes:[SnapshotMutation(key:key,expectedRevision:0,payload:Data("{}".utf8))])
    let repo=NotificationSettingsRepository(storage:store)
    #expect(try await repo.load() == nil)
    let settings=try NotificationSettings(visitsEnabled:true,eveningEnabled:true,eveningTime:LocalTime("21:17")),operation=UUID()
    let first=try await repo.commit(settings,revision:0,operationID:operation)
    #expect(try await repo.commit(settings,revision:0,operationID:operation) == first)
    await #expect(throws:StorageError.revisionConflict) {try await repo.commit(NotificationSettings(),revision:0,operationID:UUID())}
    #expect(try await store.read(key) == original.snapshots[0]);try await store.close()
    let reopened=try CoreDataSnapshotStore(url:url),reloaded=NotificationSettingsRepository(storage:reopened)
    #expect(try await reloaded.load()?.checkpoint == settings)
    #expect(try await reopened.read(key) == original.snapshots[0]);try await reopened.close()
}

private enum NotificationWriteFailure:Error {case injected}
@Test func notificationSettingsWriteFailureRetainsOldValueAndCanRetryAfterReopen() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let seed=try CoreDataSnapshotStore(url:url),off=try NotificationSettings()
    let before=try await NotificationSettingsRepository(storage:seed).commit(off,revision:0,operationID:UUID());try await seed.close()
    let broken=try CoreDataSnapshotStore(url:url,beforeSave:{throw NotificationWriteFailure.injected}),operation=UUID(),on=try NotificationSettings(visitsEnabled:true)
    let repo=NotificationSettingsRepository(storage:broken)
    await #expect(throws:NotificationWriteFailure.self) {try await repo.commit(on,revision:1,operationID:operation)}
    #expect(try await repo.load() == before);try await broken.close()
    let live=try CoreDataSnapshotStore(url:url),retry=NotificationSettingsRepository(storage:live)
    #expect(try await retry.commit(on,revision:1,operationID:operation).checkpoint == on)
    #expect(try await retry.commit(on,revision:1,operationID:operation).revision == 2)
    try await live.close()
}
