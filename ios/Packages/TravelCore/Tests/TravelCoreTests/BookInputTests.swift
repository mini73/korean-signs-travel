import Foundation
import Testing
@testable import TravelCore

@Test func bookInputOrdersByRecordDayThenDayDiaryThenKnownCreationAndLegacyStoredOrder() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"Book",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-05"),makeDayID:{UUID()}).completing(at:Instant(Date(timeIntervalSince1970:1793650000)))
    let plans=try (1...4).map {n in try VisitPlan(id:UUID(),tripID:trip.id,sequence:Int64(n),input:PlanInput(kindID:"k",date:trip.endDate,time:nil,storeName:"",address:"",activity:"",memo:""),trip:trip)}
    let visits=try plans.map{try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,plan:$0,text:"Visit")}
    let day=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:"Day")
    let later=try DiaryRecord(id:UUID(),trip:trip,date:trip.endDate,text:"Later")
    let source=DeletedPlanSource(plan:plans[0],kindLabel:"K",locale:"en")
    let input=try BookInput(trip:trip,diaries:DiaryBook(records:[visits[3],later,visits[1],visits[2],visits[0],day],deletedPlans:[source]),plans:PlanBook(plans:[plans[1]]))
    #expect(input.entries.map(\.record.id) == [day.id,visits[0].id,visits[1].id,visits[3].id,visits[2].id,later.id])
    #expect(input.entries[3].orderUnknown && input.entries[4].orderUnknown)
    #expect(!input.entries[0].orderUnknown && !input.entries[1].orderUnknown)
    let original=try DiaryBook(records:[visits[3],visits[2]])
    let edited=try original.saving(visits[3].editing(text:"Edited legacy",photos:[]))
    #expect(edited.records.map(\.id) == original.records.map(\.id))
    #expect(try BookInput(trip:trip,diaries:edited,plans:PlanBook()).entries.map(\.record.id) == [visits[3].id,visits[2].id])
}

@Test func deletedBookContextKeepsCreationSequenceAndLegacyAbsenceIsNotGuessed() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"Book",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-05"),makeDayID:{UUID()})
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:17,input:PlanInput(kindID:"cafe",date:trip.startDate,time:nil,storeName:"",address:"",activity:"",memo:""),trip:trip)
    let source=DeletedPlanSource(plan:plan,kindLabel:"Cafe",locale:"en")
    #expect(source.creationSequence == 17)
    var object=try #require(JSONSerialization.jsonObject(with:JSONEncoder().encode(source)) as? [String:Any])
    object.removeValue(forKey:"creationSequence")
    let old=try JSONDecoder().decode(DeletedPlanSource.self,from:JSONSerialization.data(withJSONObject:object))
    #expect(old.creationSequence == nil)
    object["creationSequence"] = -1
    #expect(throws:StorageError.corruptRecord) {try JSONDecoder().decode(DeletedPlanSource.self,from:JSONSerialization.data(withJSONObject:object))}
}

@Test func bookInputRetainsHistoricalOutOfRangeDateAndRejectsWrongOwnerContext() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"Book",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-05"),makeDayID:{UUID()})
    let other=try Trip.newKorean(id:UUID(),name:"Other",start:trip.startDate,end:trip.endDate,makeDayID:{UUID()})
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:1,input:PlanInput(kindID:"cafe",date:trip.startDate,time:nil,storeName:"",address:"",activity:"",memo:""),trip:trip)
    let original=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,plan:plan,text:"Historical")
    var object=try #require(JSONSerialization.jsonObject(with:JSONEncoder().encode(original)) as? [String:Any])
    object["date"]="2026-11-01"
    let historical=try JSONDecoder().decode(DiaryRecord.self,from:JSONSerialization.data(withJSONObject:object))
    let diaries=try DiaryBook(records:[historical]),done=try trip.completing(at:Instant(Date(timeIntervalSince1970:1793650000)))
    #expect(try BookInput(trip:done,diaries:diaries,plans:PlanBook()).entries.first?.record.date == LocalDate("2026-11-01"))
    let wrong=try VisitPlan(id:plan.id,tripID:other.id,sequence:1,input:plan.input,trip:other)
    #expect(throws:StorageError.corruptRecord) {try BookInput(trip:done,diaries:diaries,plans:PlanBook(plans:[wrong]))}
}

@Test func bookInputRequiresCompletionAndDoesNotInventEmptyRecords() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"Book",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-05"),makeDayID:{UUID()})
    #expect(throws:BookInputError.incompleteTrip) {try BookInput(trip:trip,diaries:DiaryBook(),plans:PlanBook())}
    let done=try trip.completing(at:Instant(Date(timeIntervalSince1970:1793650000)))
    #expect(try BookInput(trip:done,diaries:DiaryBook(),plans:PlanBook()).entries.isEmpty)
}

@Test func bookInputIncludesDayAndDeletedVisitWithoutDependingOnPlans() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"Book",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-05"),makeDayID:{UUID()})
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:1,input:PlanInput(kindID:"cafe",date:trip.endDate,time:nil,storeName:"Cafe",address:"Private address",activity:"Tea",memo:"Private memo"),trip:trip)
    let photo=try MediaReference(relativePath:"media/"+UUID().uuidString,checksum:String(repeating:"a",count:64),byteCount:5,mediaType:"image/jpeg")
    let day=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:"Day")
    let visit=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,plan:plan,text:"Visit",photos:[photo]).rotatingPhoto(at:0)
    let other=try Trip.newKorean(id:UUID(),name:"Other",start:trip.startDate,end:trip.endDate,makeDayID:{UUID()})
    let source=DeletedPlanSource(plan:plan,kindLabel:"Cafe",locale:"en")
    let diaries=try DiaryBook(records:[day,visit,DiaryRecord(id:UUID(),trip:other,date:other.startDate,text:"Other")],deletedPlans:[source])
    let before=try JSONEncoder().encode(diaries)
    let done=try trip.completing(at:Instant(Date(timeIntervalSince1970:1793650000)))
    let input=try BookInput(trip:done,diaries:diaries,plans:PlanBook())
    #expect(input.entries.count == 2)
    #expect(input.entries.first{$0.record.id == visit.id}?.record == visit)
    #expect(input.entries.first{$0.record.id == visit.id}?.context == .deleted(source))
    #expect(input.entries.first{$0.record.id == day.id}?.context == .day)
    #expect(try JSONDecoder().decode(DiaryBook.self,from:before) == diaries)
    let edited=try diaries.saving(day.editing(text:"Latest",photos:[]))
    #expect(try BookInput(trip:done,diaries:edited,plans:PlanBook()).entries.first{$0.record.id == day.id}?.record.text == "Latest")
    #expect(input.entries.first{$0.record.id == day.id}?.record.text == "Day")
    let unknown=try BookInput(trip:done,diaries:DiaryBook(records:[visit]),plans:PlanBook())
    #expect(unknown.entries.first?.context == .unavailable(plan.id))
}
