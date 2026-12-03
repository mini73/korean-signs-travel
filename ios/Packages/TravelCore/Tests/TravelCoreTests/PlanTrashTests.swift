import Foundation
import Testing
@testable import TravelCore

@Test func trashRetainsFullPlanAndRejectsInvalidRestore() throws {
    let trip = try Trip.newKorean(id: UUID(), name: "T", start: LocalDate("2026-11-03"), end: LocalDate("2026-11-04"), makeDayID: { UUID() })
    let plan = try VisitPlan(id: UUID(), tripID: trip.id, sequence: 1, input: PlanInput(kindID: "cafe", date: trip.startDate, time: nil, storeName: "Cafe", address: "Address", activity: "Tea", memo: "Memo"), trip: trip)
    let book = try PlanBook(plans: [plan])
    let trash = try book.movingToTrash(plan.id)
    #expect(trash.plans.isEmpty)
    #expect(trash.trashedPlans == [plan])
    #expect(throws: (any Error).self) { try trash.restoring(plan.id, trip: nil) }
    let restored = try trash.restoring(plan.id, trip: trip)
    #expect(restored.plans == [plan])
    #expect(restored.trashedPlans.isEmpty)
    #expect(throws: (any Error).self) { try restored.restoring(plan.id, trip: trip) }
    #expect(try JSONDecoder().decode(PlanBook.self, from: JSONEncoder().encode(trash)) == trash)
}

@Test func trashRestoreKeepsOriginalScheduleAndCompletedTripDoesNotNotify() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-04"),makeDayID:{UUID()})
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:7,input:PlanInput(kindID:"cafe",date:trip.startDate,time:LocalTime("15:00"),storeName:"Cafe",address:"A",activity:"Tea",memo:"M"),trip:trip)
    let trash=try PlanBook(plans:[plan]).movingToTrash(plan.id)
    let narrowed=try Trip.newKorean(id:trip.id,name:"T",start:trip.endDate,end:trip.endDate,makeDayID:{UUID()})
    #expect(throws:(any Error).self) {try trash.restoring(plan.id,trip:narrowed)}
    let wrong=try Trip.newKorean(id:UUID(),name:"Other",start:trip.startDate,end:trip.endDate,makeDayID:{UUID()})
    #expect(throws:(any Error).self) {try trash.restoring(plan.id,trip:wrong)}
    #expect(trash.trashedPlans == [plan])
    let now=try Instant(Date(timeIntervalSince1970:1793650000)),done=try trip.completing(at:now)
    let restored=try trash.restoring(plan.id,trip:done)
    #expect(restored.plans == [plan])
    let settings=try NotificationSettings(visitsEnabled:true)
    #expect(try NotificationSchedule.build(catalog:TripCatalog().adding(trip),plans:trash,settings:settings,now:now).requests.isEmpty)
    #expect(try NotificationSchedule.build(catalog:TripCatalog().adding(done),plans:restored,settings:settings,now:now).requests.isEmpty)
    #expect(try NotificationSchedule.build(catalog:TripCatalog().adding(trip),plans:restored,settings:settings,now:now).requests.first?.intent.planID == plan.id)
}

@Test func permanentRemovalDoesNotReuseCreationOrderAfterReload() throws {
    let day=try LocalDate("2026-11-03"),trip=try Trip.newKorean(id:UUID(),name:"T",start:day,end:day,makeDayID:{UUID()})
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:9,input:PlanInput(kindID:"cafe",date:day,time:nil,storeName:"Cafe",address:"",activity:"",memo:""),trip:trip)
    let removed=try PlanBook(plans:[plan]).movingToTrash(plan.id).permanentlyDeleting(plan.id)
    let loaded=try JSONDecoder().decode(PlanBook.self,from:JSONEncoder().encode(removed))
    #expect(loaded.lastSequence == 9)
    #expect(loaded.plans.isEmpty && loaded.trashedPlans.isEmpty)
}
