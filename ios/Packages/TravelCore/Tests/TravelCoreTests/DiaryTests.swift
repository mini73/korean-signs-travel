import Foundation
import Testing
@testable import TravelCore

private func diaryTrip() throws -> Trip {
    try Trip.newKorean(id:UUID(),name:"Diary",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-05"),makeDayID:{UUID()})
}
@Test func twoDiaryKindsRemainIndependentAndUniquePerOwner() throws {
    let trip=try diaryTrip(),date=trip.startDate
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:1,input:PlanInput(kindID:"k",date:date,time:nil,storeName:"Cafe",address:"",activity:"",memo:""),trip:trip)
    let day=try DiaryRecord(id:UUID(),trip:trip,date:date,text:"Day")
    let visit=try DiaryRecord(id:UUID(),trip:trip,date:date,plan:plan,text:"Visit")
    let book=try DiaryBook(records:[day,visit])
    #expect(book.records(tripID:trip.id,date:date).count == 2)
    #expect(book.records(tripID:UUID(),date:date).isEmpty)
    #expect(try book.records(tripID:trip.id,date:date.adding(days:1)).isEmpty)
    #expect(throws:(any Error).self) {try DiaryBook(records:[day,DiaryRecord(id:UUID(),trip:trip,date:date)])}
    #expect(throws:(any Error).self) {try DiaryBook(records:[visit,DiaryRecord(id:UUID(),trip:trip,date:date.adding(days:1),plan:plan)])}
    let changed=try book.saving(day.editing(text:"Edited",photos:[]))
    #expect(changed.records.first{$0.id == visit.id} == visit)
    #expect(changed.records.first{$0.id == day.id}?.text == "Edited")
    #expect(book.records.first{$0.id == day.id}?.text == "Day")
}
@Test func diaryRecordDateDoesNotFollowPlanDateAndNewRecordsValidateTrip() throws {
    let trip=try diaryTrip(),date=trip.startDate
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:1,input:PlanInput(kindID:"k",date:date.adding(days:1),time:nil,storeName:"",address:"",activity:"",memo:""),trip:trip)
    let record=try DiaryRecord(id:UUID(),trip:trip,date:date,plan:plan,text:"Recorded today")
    #expect(record.date == date && record.planID == plan.id)
    #expect(throws:(any Error).self) {try DiaryRecord(id:UUID(),trip:diaryTrip(),date:date,plan:plan)}
    #expect(throws:(any Error).self) {try DiaryRecord(id:UUID(),trip:trip,date:date.adding(days:-1))}
    let other=try diaryTrip()
    #expect(try DiaryBook(records:[record,DiaryRecord(id:UUID(),trip:other,date:date,text:"Other")]).records.count == 2)
}
@Test func diaryRoundTripKeepsPhotoOrderAndRejectsIdentityChangesAndNewFields() throws {
    let trip=try diaryTrip()
    let photo=try MediaReference(relativePath:"media/"+UUID().uuidString,checksum:String(repeating:"a",count:64),byteCount:5,mediaType:"image/jpeg")
    let record=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:"Text",photos:[photo])
    let book=try DiaryBook(records:[record])
    #expect(try JSONDecoder().decode(DiaryBook.self,from:JSONEncoder().encode(book)) == book)
    #expect(throws:(any Error).self) {try record.editing(text:"",photos:[photo,photo])}
    #expect(throws:(any Error).self) {try book.saving(DiaryRecord(id:record.id,trip:trip,date:trip.endDate))}
    var object=try #require(JSONSerialization.jsonObject(with:JSONEncoder().encode(book)) as? [String:Any])
    object["newField"]=true
    #expect(throws:StorageError.unsupportedSchema) {try JSONDecoder().decode(DiaryBook.self,from:JSONSerialization.data(withJSONObject:object))}
}

@Test func emptyDiaryCanBeADraftButNotASavedRecord() throws {
    let trip=try diaryTrip()
    let empty=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:" \n ")
    #expect(throws:StorageError.invalidRequest) {try DiaryBook(records:[empty])}
}

@Test func diaryPhotoRotationAndRemovalDoNotRewriteOriginalReference() throws {
    let trip=try diaryTrip()
    let photo=try MediaReference(relativePath:"media/"+UUID().uuidString,checksum:String(repeating:"a",count:64),byteCount:4,mediaType:"image/png")
    let record=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,photos:[photo])
    let rotated=try record.rotatingPhoto(at:0)
    #expect(rotated.photos == [photo] && rotated.rotations[photo.relativePath] == 1)
    #expect(try rotated.editing(text:"keep",photos:[]).rotations.isEmpty)
    #expect(try JSONDecoder().decode(DiaryRecord.self,from:JSONEncoder().encode(rotated)) == rotated)
}

@Test func deletedPlanSourceRejectsFutureFieldsInsteadOfDiscardingThem() throws {
    let trip=try diaryTrip()
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:1,input:PlanInput(kindID:"k",date:trip.startDate,time:nil,storeName:"",address:"",activity:"",memo:""),trip:trip)
    let source=DeletedPlanSource(plan:plan,kindLabel:"Kind",locale:"en")
    var object=try #require(JSONSerialization.jsonObject(with:JSONEncoder().encode(source)) as? [String:Any])
    object["futureField"]="preserve"
    #expect(throws:StorageError.unsupportedSchema) {try JSONDecoder().decode(DeletedPlanSource.self,from:JSONSerialization.data(withJSONObject:object))}
}

@Test func deletedSourceCannotClaimAnotherTripsDiary() throws {
    let trip=try diaryTrip(),other=try diaryTrip(),planID=UUID()
    let input=PlanInput(kindID:"k",date:trip.startDate,time:nil,storeName:"",address:"",activity:"",memo:"")
    let original=try VisitPlan(id:planID,tripID:trip.id,sequence:1,input:input,trip:trip)
    let wrong=try VisitPlan(id:planID,tripID:other.id,sequence:1,input:input,trip:other)
    let record=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,plan:original,text:"Keep owner")
    #expect(throws:StorageError.corruptRecord) {try DiaryBook(records:[record],deletedPlans:[DeletedPlanSource(plan:wrong,kindLabel:"K",locale:"en")])}
}
