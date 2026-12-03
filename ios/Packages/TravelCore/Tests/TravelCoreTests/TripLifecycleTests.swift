import Foundation
import Testing
@testable import TravelCore

@Test func tripCompletionIsExplicitAndKeepsPlannedDatesAndDays() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2026-11-02"),end:LocalDate("2026-11-04"),makeDayID:{UUID()})
    let early=try Instant(Date(timeIntervalSince1970:1793628000))
    #expect(trip.completedAt == nil)
    #expect(try trip.shouldOfferRecap(at:early) == false)
    #expect(try trip.shouldOfferRecap(at:Instant(Date(timeIntervalSince1970:1793719800))) == true)
    #expect(trip.completedAt == nil)
    let done=try trip.completing(at:early)
    #expect(done.id == trip.id && done.days == trip.days && done.endDate == trip.endDate)
    #expect(done.completedAt == early)
    #expect(try done.completing(at:Instant(Date())).completedAt == early)
    #expect(try JSONDecoder().decode(Trip.self,from:JSONEncoder().encode(done)) == done)
    #expect(try done.confirmingTimeZone("Asia/Seoul").completedAt == early)
}

@Test func extendingIncompleteTripOnlyAppendsDaysAndPreservesRecords() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2024-02-28"),end:LocalDate("2024-02-29"),makeDayID:{UUID()})
    let diary=try DiaryRecord(id:UUID(),trip:trip,date:trip.endDate,text:"Keep")
    let book=try DiaryBook(records:[diary])
    let longer=try trip.extending(to:LocalDate("2024-03-02"),makeDayID:{UUID()})
    #expect(Array(longer.days.prefix(trip.days.count)) == trip.days)
    #expect(longer.days.map(\.localDate.description) == ["2024-02-28","2024-02-29","2024-03-01","2024-03-02"])
    #expect(book.records == [diary])
    #expect(throws:StorageError.invalidRequest) {try trip.extending(to:trip.startDate,makeDayID:{UUID()})}
    let done=try trip.completing(at:Instant(Date()))
    #expect(throws:StorageError.invalidRequest) {try done.extending(to:longer.endDate,makeDayID:{UUID()})}
    let lateDiary=try DiaryRecord(id:UUID(),trip:done,date:done.startDate,text:"Added after completion")
    #expect(try book.saving(lateDiary).records.count == 2)
    #expect(done.completedAt != nil)
}
