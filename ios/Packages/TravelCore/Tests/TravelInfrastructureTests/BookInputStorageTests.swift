import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

@Test func bookInputReadsSavedRecordsAfterReopenWithoutSavingDraftOrMutatingStore() async throws {
    let url=try temporaryStoreURL();defer {try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
    let store=try CoreDataSnapshotStore(url:url),id=UUID(),repo=DiaryRepository(storage:store,id:id)
    let trip=try Trip.newKorean(id:UUID(),name:"Book",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-05"),makeDayID:{UUID()})
    let engine=DiaryEngine(store:repo,makeID:{UUID()});try await engine.restore()
    var editor=try await engine.open(trip:trip,date:trip.startDate)
    editor.record=try editor.record.editing(text:"Saved",photos:[])
    _ = try await engine.save(editor)
    var draft=try await engine.open(trip:trip,date:trip.endDate)
    draft.record=try draft.record.editing(text:"Not saved",photos:[])
    let kept=try await engine.checkpoint(draft)
    let before=try #require(await repo.load());try await store.close()
    let reopened=try CoreDataSnapshotStore(url:url),reader=DiaryRepository(storage:reopened,id:id)
    let loaded=try #require(await reader.load()),draftBefore=try await reader.draft(id:kept.id)
    let done=try trip.completing(at:Instant(Date(timeIntervalSince1970:1793650000)))
    let input=try BookInput(trip:done,diaries:loaded.checkpoint,plans:PlanBook())
    #expect(input.entries.map(\.record.text) == ["Saved"])
    #expect(try await reader.load() == before)
    #expect(try await reader.draft(id:kept.id) == draftBefore)
    try await reopened.close()
}
