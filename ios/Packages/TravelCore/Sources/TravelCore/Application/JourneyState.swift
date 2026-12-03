import Foundation

public struct JourneyState: Equatable, Sendable {
    public let tripID:UUID
    public let first:LocalDate
    public let last:LocalDate
    public private(set) var date:LocalDate
    public private(set) var selectedPlanID:UUID?
    public init(trip:Trip,date:LocalDate) throws {
        guard try trip.calendar.contains(date) else {throw DatePolicyError.outOfRange}
        tripID=trip.id;first=trip.startDate;last=trip.endDate;self.date=date
    }
    public func plans(in book:PlanBook) -> [VisitPlan] {
        book.plans.filter{$0.tripID == tripID && $0.input.date == date}.sorted(by:VisitPlan.displayOrder)
    }
    @discardableResult public mutating func select(_ id:UUID,in book:PlanBook) -> Bool {
        guard plans(in:book).contains(where:{$0.id == id}) else {return false}
        selectedPlanID=id;return true
    }
    public mutating func overview() {selectedPlanID=nil}
    public func canMove(_ step:Int) -> Bool {
        guard step == -1 || step == 1,let next=try? date.adding(days:step) else {return false}
        return next >= first && next <= last
    }
    @discardableResult public mutating func move(_ step:Int) -> Bool {
        guard canMove(step),let next=try? date.adding(days:step) else {return false}
        date=next;selectedPlanID=nil;return true
    }
}
