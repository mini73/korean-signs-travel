import Foundation
import Testing
@testable import TravelCore

@Test func calendarMonthPreservesLeapDaysAndYearBoundary() throws {
    let month=try CalendarMonth(containing:LocalDate("2024-02-29"))
    #expect(month.days.count == 29)
    #expect(month.days.first?.description == "2024-02-01")
    #expect(try month.moving(-1).days.last?.description == "2024-01-31")
    #expect(try CalendarMonth(containing:LocalDate("2024-12-02")).moving(1).first.description == "2025-01-01")
}

@Test func planDateEditPreservesIdentityAndSortsWithoutMovingRecords() throws {
    let day=try LocalDate("2026-11-02")
    let trip=try Trip.newKorean(id:UUID(),name:"Trip",start:day,end:day.adding(days:2),makeDayID:{UUID()})
    let input=PlanInput(kindID:"kind",date:day,time:nil,storeName:"",address:"",activity:"Walk",memo:"Keep")
    let first=try VisitPlan(id:UUID(),tripID:trip.id,sequence:1,input:input,trip:trip)
    var changed=input; changed.date=try day.adding(days:1); changed.time=try LocalTime("09:00")
    let edited=try first.editing(changed,trip:trip)
    #expect(edited.id == first.id && edited.sequence == first.sequence)
    #expect(edited.input.memo == "Keep" && first.input.date == day)
    changed.date=try day.adding(days:3)
    #expect(throws:(any Error).self) { try first.editing(changed,trip:trip) }
    let second=try VisitPlan(id:UUID(),tripID:trip.id,sequence:2,input:input,trip:trip)
    #expect([second,edited,first].sorted(by:VisitPlan.displayOrder).map(\.id) == [edited.id,first.id,second.id])
}

@Test func timezoneConfirmationPreservesTripDaysAndRejectsLaterZoneChange() throws {
    let day=try LocalDate("2026-11-02")
    let trip=try Trip.newKorean(id:UUID(),name:"A",start:day,end:day,makeDayID:{UUID()})
    var object=try #require(JSONSerialization.jsonObject(with:JSONEncoder().encode(trip)) as? [String:Any]);object.removeValue(forKey:"timeZoneID")
    let old=try JSONDecoder().decode(Trip.self,from:JSONSerialization.data(withJSONObject:object))
    let fixed=try old.confirmingTimeZone("Asia/Seoul")
    #expect(fixed.days == old.days && fixed.id == old.id && fixed.startDate == old.startDate)
    #expect(throws:(any Error).self) { try old.confirmingTimeZone("bad/zone") }
    #expect(throws:(any Error).self) { try fixed.confirmingTimeZone("America/Los_Angeles") }
}

@Test func planKindsRequireReviewedCurrentLocalizedNamesForDisplay() throws {
    let raw=Data(#"{"id":"kind","reviewed":true,"sourceVersion":2,"labels":[{"locale":"en","sourceVersion":2,"reviewed":true,"text":"Cafe"},{"locale":"ja","sourceVersion":1,"reviewed":true,"text":"Old"}]}"#.utf8)
    let kind=try JSONDecoder().decode(ContentManifest.Kind.self,from:raw)
    #expect(kind.label(locale:"en") == "Cafe")
    #expect(kind.label(locale:"ja") == nil)
}

@Test func invalidTimeTextCanRemainInDraftButCannotBecomeSavedPlan() throws {
    let day=try LocalDate("2026-11-02"),trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2026-11-02"),end:LocalDate("2026-11-02"),makeDayID:{UUID()})
    var input=PlanInput(kindID:"k",date:day,time:nil,storeName:"",address:"",activity:"",memo:"")
    input.timeText="12:"
    #expect(try JSONDecoder().decode(PlanInput.self,from:JSONEncoder().encode(input)).timeText == "12:")
    #expect(throws:(any Error).self) {try VisitPlan(id:UUID(),tripID:trip.id,sequence:1,input:input,trip:trip)}
}

@Test func monthWeekdayAlignmentUsesStableCalendarDate() throws {
    #expect(try CalendarMonth(containing:LocalDate("2024-02-29")).leadingBlankCount == 4)
    #expect(try CalendarMonth(containing:LocalDate("2024-03-01")).leadingBlankCount == 5)
}

@Test func equalVisitTimesUseCreationSequenceAndUnscheduledStayBelow() throws {
    let day=try LocalDate("2026-11-02")
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:day,end:day,makeDayID:{UUID()})
    var input=PlanInput(kindID:"k",date:day,time:try LocalTime("09:00"),storeName:"",address:"",activity:"",memo:"")
    let first=try VisitPlan(id:UUID(),tripID:trip.id,sequence:2,input:input,trip:trip)
    let second=try VisitPlan(id:UUID(),tripID:trip.id,sequence:3,input:input,trip:trip)
    input.time=nil
    let noTime=try VisitPlan(id:UUID(),tripID:trip.id,sequence:1,input:input,trip:trip)
    #expect([second,noTime,first].sorted(by:VisitPlan.displayOrder).map(\.id) == [first.id,second.id,noTime.id])
    #expect(noTime.input.time == nil && noTime.sequence == 1)
}
