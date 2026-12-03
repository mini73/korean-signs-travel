import Foundation
import Testing
@testable import TravelCore

@Test func strictNotificationInstantRejectsDSTGapOverlapAndKeepsKoreaTime() throws {
    #expect(try NotificationSchedule.instant(date:LocalDate("2026-11-03"),time:LocalTime("00:30"),zone:"Asia/Seoul").date == Date(timeIntervalSince1970:1793633400))
    for (date,time) in [("2026-03-08","02:30"),("2026-11-01","01:30")] {
        #expect(throws:NotificationScheduleError.ambiguousLocalTime) {try NotificationSchedule.instant(date:LocalDate(date),time:LocalTime(time),zone:"America/Los_Angeles")}
    }
    #expect(try NotificationSchedule.instant(date:LocalDate("2026-03-08"),time:LocalTime("03:30"),zone:"America/Los_Angeles").date == Date(timeIntervalSince1970:1772965800))
}
@Test func visitScheduleExcludesUnknownPastUnscheduledAndCompletedWithoutChangingPlans() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-04"),makeDayID:{UUID()})
    let plans=try [nil,"00:30","15:00"].enumerated().map {index,time in try VisitPlan(id:UUID(),tripID:trip.id,sequence:Int64(index+1),input:PlanInput(kindID:"cafe",date:trip.startDate,time:time.map{try LocalTime($0)},storeName:"",address:"",activity:"",memo:""),trip:trip)}
    let book=try PlanBook(plans:plans),settings=try NotificationSettings(visitsEnabled:true),now=try Instant(Date(timeIntervalSince1970:1793650000))
    let schedule=try NotificationSchedule.build(catalog:TripCatalog().adding(trip),plans:book,settings:settings,now:now)
    #expect(schedule.requests.count == 1);#expect(schedule.requests[0].intent.planID == plans[2].id)
    let done=try trip.completing(at:now)
    #expect(try NotificationSchedule.build(catalog:TripCatalog().adding(done),plans:book,settings:settings,now:now).requests.isEmpty)
    var json=try #require(JSONSerialization.jsonObject(with:JSONEncoder().encode(trip)) as? [String:Any]);json.removeValue(forKey:"timeZoneID")
    let unknown=try JSONDecoder().decode(Trip.self,from:JSONSerialization.data(withJSONObject:json))
    let deferred=try NotificationSchedule.build(catalog:TripCatalog().adding(unknown),plans:book,settings:settings,now:now)
    #expect(deferred.requests.isEmpty);#expect(deferred.issues.contains(.missingTimeZone(trip.id)))
    #expect(book.plans == plans)
}

@Test func eveningScheduleIncludesEmptyDaysAndUsesExplicitTimeOnly() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-05"),makeDayID:{UUID()}),catalog=try TripCatalog().adding(trip),book=try PlanBook()
    let now=try Instant(Date(timeIntervalSince1970:1793650000))
    #expect(try NotificationSchedule.build(catalog:catalog,plans:book,settings:NotificationSettings(),now:now).requests.isEmpty)
    let settings=try NotificationSettings(eveningEnabled:true,eveningTime:LocalTime("21:17"))
    let result=try NotificationSchedule.build(catalog:catalog,plans:book,settings:settings,now:now)
    try #require(result.requests.count == 3)
    #expect(result.requests.map(\.intent.localDate) == trip.days.map(\.localDate))
    #expect(result.requests.allSatisfy{$0.intent.planID == nil && $0.intent.localTime.description == "21:17"})
    #expect(try result.requests[0].intent.resolve(catalog:catalog,plans:book) == .diary(tripID:trip.id,date:trip.startDate))
    let extended=try trip.extending(to:LocalDate("2026-11-06"),makeDayID:{UUID()})
    #expect(try NotificationSchedule.build(catalog:TripCatalog().adding(extended),plans:book,settings:settings,now:now).requests.count == 4)
}
