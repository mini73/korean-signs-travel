import Foundation
import Testing
@testable import TravelCore

private func place(_ id:String,address:String="") -> PlaceSearchResult {
    PlaceSearchResult(id:id,name:"Same name",address:address)
}
@Test func searchCancellationAndNewTargetRejectLateResponsesAndSelections() throws {
    var state=PlaceSearchSession()
    let editor=UUID(),other=UUID(),first=UUID(),second=UUID()
    try state.begin(id:first,editorID:editor,query:"  cafe  ")
    #expect(state.query=="cafe")
    state.cancel()
    state.receive(id:first,editorID:editor,result:.success([place("1")]))
    #expect(state.phase == .idle)
    try state.begin(id:second,editorID:other,query:"cafe")
    state.receive(id:first,editorID:editor,result:.success([place("1")]))
    #expect(state.phase == .loading)
    state.receive(id:second,editorID:other,result:.success([place("2")]))
    #expect(throws:PlaceSearchError.staleSelection) {try state.select(id:"2",requestID:second,editorID:editor)}
    #expect(throws:PlaceSearchError.staleSelection) {try state.select(id:"1",requestID:first,editorID:other)}
    #expect(try state.select(id:"2",requestID:second,editorID:other).id=="2")
}
@Test func searchEmptyInputMalformedResultsAndRetryHaveExplicitStates() throws {
    var state=PlaceSearchSession();let editor=UUID(),request=UUID()
    #expect(throws:PlaceSearchError.emptyQuery) {try state.begin(id:request,editorID:editor,query:" \n ")}
    try state.begin(id:request,editorID:editor,query:"shop")
    state.receive(id:request,editorID:editor,result:.success([place("1"),place("1")]))
    #expect(state.phase == .failed(.invalidResponse))
    for error in [PlaceSearchError.offline,.timedOut,.rateLimited,.unauthorized,.unavailable] {
        let request=UUID()
        try state.begin(id:request,editorID:editor,query:"shop")
        state.receive(id:request,editorID:editor,result:.failure(error))
        #expect(state.phase == .failed(error))
        #expect(throws:PlaceSearchError.staleSelection) {try state.select(id:"1",requestID:request,editorID:editor)}
    }
    try state.begin(id:UUID(),editorID:editor,query:"shop")
    #expect(state.phase == .loading)
}
@Test func searchSameNamesMissingAddressesAndEmptyResultsDoNotImplySavedRecords() throws {
    var state=PlaceSearchSession();let editor=UUID(),request=UUID()
    try state.begin(id:request,editorID:editor,query:"shop")
    state.receive(id:request,editorID:editor,result:.success([place("1"),place("2",address:"Address")]))
    #expect(state.results.count==2)
    #expect(try state.select(id:"1",requestID:request,editorID:editor).address.isEmpty)
    #expect(state.results.count==2)
    let next=UUID();try state.begin(id:next,editorID:editor,query:"nothing")
    #expect(state.results.isEmpty)
    state.receive(id:next,editorID:editor,result:.success([]))
    #expect(state.phase == .results)
    #expect(state.results.isEmpty)
}
