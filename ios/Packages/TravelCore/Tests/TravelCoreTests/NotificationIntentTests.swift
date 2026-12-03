import Foundation
import Testing
@testable import TravelCore

private func notificationFixture() throws -> (Trip,VisitPlan) {
    let trip=try Trip.newKorean(id:UUID(),name:"Trip",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-05"),makeDayID:{UUID()})
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:1,input:PlanInput(kindID:"cafe",date:trip.startDate,time:LocalTime("15:00"),storeName:"Cafe",address:"",activity:"",memo:""),trip:trip)
    return (trip,plan)
}
@Test func notificationIntentRoundTripAndStableRequestIdentity() throws {
    let (trip,plan)=try notificationFixture()
    let first=try TripNotificationIntent(kind:.visit,tripID:trip.id,planID:plan.id,localDate:trip.startDate,localTime:LocalTime("15:00"),timeZoneID:"Asia/Seoul",targetRevision:1)
    let changed=try TripNotificationIntent(kind:.visit,tripID:trip.id,planID:plan.id,localDate:trip.endDate,localTime:LocalTime("16:00"),timeZoneID:"Asia/Seoul",targetRevision:2)
    #expect(first.requestID == changed.requestID)
    #expect(try JSONDecoder().decode(TripNotificationIntent.self,from:JSONEncoder().encode(first)) == first)
    let target=try first.resolve(catalog:TripCatalog().adding(trip),plans:PlanBook(plans:[plan]))
    #expect(target == .visit(tripID:trip.id,planID:plan.id,date:trip.startDate))
}
@Test func notificationDoesNotSubstituteOtherTripPlanOrDate() throws {
    let (trip,plan)=try notificationFixture(),(other,otherPlan)=try notificationFixture()
    let payload=try TripNotificationIntent(kind:.visit,tripID:trip.id,planID:plan.id,localDate:trip.startDate,localTime:LocalTime("15:00"),timeZoneID:"Asia/Seoul",targetRevision:1)
    #expect(throws:TripError.targetNotFound) {try payload.resolve(catalog:TripCatalog().adding(other),plans:PlanBook(plans:[otherPlan]))}
    #expect(throws:TripError.targetNotFound) {try payload.resolve(catalog:TripCatalog().adding(trip),plans:PlanBook())}
    let wrong=try TripNotificationIntent(kind:.visit,tripID:other.id,planID:plan.id,localDate:trip.startDate,localTime:LocalTime("15:00"),timeZoneID:"Asia/Seoul",targetRevision:1)
    #expect(throws:TripError.targetNotFound) {try wrong.resolve(catalog:TripCatalog().adding(trip).adding(other),plans:PlanBook(plans:[plan]))}
    let edited=try plan.editing(PlanInput(kindID:"cafe",date:trip.endDate,time:LocalTime("15:00"),storeName:"Cafe",address:"",activity:"",memo:""),trip:trip)
    #expect(throws:TripError.targetNotFound) {try payload.resolve(catalog:TripCatalog().adding(trip),plans:PlanBook(plans:[edited]))}
}
@Test func eveningIntentOpensOriginalEmptyDateAndDoesNotMutateRecords() throws {
    let (trip,_)=try notificationFixture(),catalog=try TripCatalog().adding(trip),plans=try PlanBook()
    let before=try JSONEncoder().encode(catalog)
    let payload=try TripNotificationIntent(kind:.evening,tripID:trip.id,planID:nil,localDate:trip.startDate,localTime:LocalTime("20:00"),timeZoneID:"Asia/Seoul",targetRevision:1)
    #expect(try payload.resolve(catalog:catalog,plans:plans) == .diary(tripID:trip.id,date:trip.startDate))
    #expect(try JSONDecoder().decode(TripCatalog.self,from:before) == catalog)
    let next=try TripNotificationIntent(kind:.evening,tripID:trip.id,planID:nil,localDate:trip.endDate,localTime:LocalTime("20:00"),timeZoneID:"Asia/Seoul",targetRevision:2)
    #expect(payload.requestID != next.requestID)
}
@Test func notificationBoundaryRejectsMalformedFutureAndMixedPayloads() throws {
    let (trip,plan)=try notificationFixture()
    for (kind,id) in [(TripNotificationIntent.Kind.visit,nil),(.evening,plan.id)] {
        #expect(throws:StorageError.invalidRequest) {try TripNotificationIntent(kind:kind,tripID:trip.id,planID:id,localDate:trip.startDate,localTime:LocalTime("15:00"),timeZoneID:"Asia/Seoul",targetRevision:1)}
    }
    #expect(throws:StorageError.invalidRequest) {try TripNotificationIntent(kind:.evening,tripID:trip.id,planID:nil,localDate:trip.startDate,localTime:LocalTime("20:00"),timeZoneID:"unknown/zone",targetRevision:1)}
    let payload=try TripNotificationIntent(kind:.evening,tripID:trip.id,planID:nil,localDate:trip.startDate,localTime:LocalTime("20:00"),timeZoneID:"Asia/Seoul",targetRevision:1)
    var json=try #require(JSONSerialization.jsonObject(with:JSONEncoder().encode(payload)) as? [String:Any])
    json["schemaVersion"]=99
    #expect(throws:StorageError.unsupportedSchema) {try JSONDecoder().decode(TripNotificationIntent.self,from:JSONSerialization.data(withJSONObject:json))}
    json["schemaVersion"]=1;json["targetRevision"] = -1
    #expect(throws:StorageError.invalidRequest) {try JSONDecoder().decode(TripNotificationIntent.self,from:JSONSerialization.data(withJSONObject:json))}
}
