import Foundation
import Testing
@testable import TravelCore

@Test func localeApplyPreservesProgressAndExpiresUndoOnlyOnSuccessfulSave() async throws {
    let store = TestLearningStore(), engine = try newLearningEngine(store: store)
    _ = try await engine.restore()
    var before = try await engine.start(eligibleIDs: ["a", "b", "c"], locale: "en")
    before = try await engine.reveal(token: #require(before.token))
    before = try await engine.rate(.know, token: #require(before.token))
    before = try await engine.reveal(token: #require(before.token))
    await store.setFailure(true)
    await #expect(throws: LearningTestFailure.self) { try await engine.applyLanguage("ja", eligibleIDs: ["a", "b", "c"], availableLocales: ["en", "ja"]) }
    #expect(await engine.snapshot() == before)
    await store.setFailure(false)
    let after = try await engine.retry()
    #expect(after.document.events == before.document.events && after.document.progress == before.document.progress)
    #expect(after.document.run?.currentID == "b" && after.document.run?.revealed == true)
    #expect(after.document.locale == "ja" && after.document.undo == nil)
    let reopened = try newLearningEngine(store: store)
    #expect(try await reopened.restore() == after)
    #expect(try await reopened.resetLearning().document.locale == "ja")
}

@Test func missingTranslationsAreExcludedWithoutChangingHistoryOrInventingFallback() async throws {
    let store = TestLearningStore(), engine = try newLearningEngine(store: store)
    _ = try await engine.restore()
    var state = try await engine.start(eligibleIDs: ["a", "b", "c"], locale: "en")
    state = try await engine.reveal(token: #require(state.token))
    state = try await engine.rate(.again, token: #require(state.token))
    let before = state
    state = try await engine.applyLanguage("ja", eligibleIDs: ["c"], availableLocales: ["en", "ja"])
    #expect(state.document.run?.queue == ["c"] && state.document.run?.revealed == false)
    #expect(state.document.events == before.document.events && state.document.progress == before.document.progress)
    await #expect(throws: LearningError.unavailable) { try await engine.applyLanguage("ko", eligibleIDs: ["c"], availableLocales: ["ko"]) }
    await #expect(throws: LearningError.unavailable) { try await engine.applyLanguage("zh-Hans", eligibleIDs: ["c"], availableLocales: ["en", "ja"]) }
    #expect(await engine.snapshot() == state)
}
