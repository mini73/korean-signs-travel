import Foundation
import Testing
@testable import TravelCore

@Test func journeyShowsOnlySelectedTripDayAndSelectsOnlyExplicitIDs() throws {
    let day=try LocalDate("2026-11-02")
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:day,end:day.adding(days:2),makeDayID:{UUID()})
    let input=PlanInput(kindID:"k",date:day,time:nil,storeName:"",address:"",activity:"",memo:"")
    let plan=try VisitPlan(id:UUID(),tripID:trip.id,sequence:1,input:input,trip:trip)
    var next=input;next.date=try day.adding(days:1)
    let other=try VisitPlan(id:UUID(),tripID:trip.id,sequence:2,input:next,trip:trip)
    let foreignTrip=try Trip.newKorean(id:UUID(),name:"Other",start:day,end:day,makeDayID:{UUID()})
    let foreign=try VisitPlan(id:UUID(),tripID:foreignTrip.id,sequence:3,input:input,trip:foreignTrip)
    let book=try PlanBook(plans:[other,plan,foreign])
    var journey=try JourneyState(trip:trip,date:day)
    #expect(journey.plans(in:book).map(\.id) == [plan.id])
    #expect(journey.selectedPlanID == nil)
    let result1 = !journey.select(other.id,in:book); #expect(result1)
    let result2 = journey.select(plan.id,in:book); #expect(result2)
    #expect(journey.selectedPlanID == plan.id)
    let result3 = journey.move(1); #expect(result3);#expect(journey.selectedPlanID == nil)
    #expect(journey.plans(in:book).map(\.id) == [other.id])
    #expect(book.plans == [other,plan,foreign])
}

@Test func journeyBoundariesNeverExtendTripOrKeepSelectionOnAnotherDate() throws {
    let day=try LocalDate("2026-11-02")
    let trip=try Trip.newKorean(id:UUID(),name:"T",start:day,end:day,makeDayID:{UUID()})
    var journey=try JourneyState(trip:trip,date:day)
    let result4 = !journey.move(-1); #expect(result4);let result5 = !journey.move(1); #expect(result5);let result6 = !journey.move(2); #expect(result6)
    #expect(journey.date == day)
    #expect(throws:(any Error).self) {try JourneyState(trip:trip,date:day.adding(days:1))}
}

@Test func journeyGestureNeedsIntentAndSeparateBottomStart() {
    var gesture=JourneyGesture()
    gesture.begin(atBottom:false)
    let result101 = gesture.end(dx:0,dy:-300,velocityX:0) == nil; #expect(result101)
    gesture.begin(atBottom:true)
    let result102 = gesture.end(dx:0,dy:-109,velocityX:0) == nil; #expect(result102)
    gesture.begin(atBottom:true)
    let result103 = gesture.end(dx:0,dy:-111,velocityX:0) == .pullNext; #expect(result103)
    let result104 = gesture.end(dx:0,dy:-200,velocityX:0) == nil; #expect(result104)
    gesture.begin(atBottom:false)
    let result105 = gesture.end(dx:-85,dy:4,velocityX:0) == .next; #expect(result105)
    gesture.begin(atBottom:false)
    let result106 = gesture.end(dx:45,dy:0,velocityX:600) == .previous; #expect(result106)
    gesture.begin(atBottom:false)
    let result107 = gesture.end(dx:50,dy:90,velocityX:900) == nil; #expect(result107)
}

@Test func journeyGestureCancellationAndMultipleTouchesNeverCommit() {
    var gesture=JourneyGesture()
    gesture.begin(atBottom:true);gesture.update(dx:0,dy:-200)
    gesture.cancel()
    let result108 = gesture.end(dx:0,dy:-200,velocityX:0) == nil; #expect(result108)
    gesture.begin(atBottom:true);gesture.update(dx:0,dy:-200,touches:2)
    let result109 = gesture.end(dx:0,dy:-200,velocityX:0) == nil; #expect(result109)
    gesture.begin(atBottom:false);gesture.update(dx:20,dy:70)
    let result110 = gesture.end(dx:-300,dy:80,velocityX:-900) == nil; #expect(result110)
    gesture.begin(atBottom:false)
    let result111 = gesture.end(dx:-100,dy:0,velocityX:0) == .next; #expect(result111)
}
