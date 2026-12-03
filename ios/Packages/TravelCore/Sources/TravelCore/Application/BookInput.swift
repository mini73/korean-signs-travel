import Foundation

public enum BookInputError:Error,Equatable {case incompleteTrip}

/// A read-only capture of saved records. Pagination and sharing never edit this source.
public struct BookInput:Sendable,Equatable {
    public enum Context:Sendable,Equatable {
        case day
        case visit(VisitPlan)
        case deleted(DeletedPlanSource)
        case unavailable(UUID)
    }
    public struct Entry:Sendable,Equatable {
        public let record:DiaryRecord
        public let context:Context
        public var creationSequence:Int64? {
            switch context {case .visit(let plan):plan.sequence;case .deleted(let source):source.creationSequence;default:nil}
        }
        public var orderUnknown:Bool {record.planID != nil && creationSequence == nil}
    }
    public let trip:Trip
    public let entries:[Entry]
    public init(trip:Trip,diaries:DiaryBook,plans:PlanBook) throws {
        guard trip.completedAt != nil else {throw BookInputError.incompleteTrip}
        self.trip=trip
        let captured=try diaries.records.filter{$0.tripID == trip.id}.map {record in
            guard let planID=record.planID else {return Entry(record:record,context:.day)}
            let plan=plans.plans.first{$0.id == planID}
            let deleted=diaries.deletedPlans.first{$0.planID == planID}
            guard plan == nil || deleted == nil,plan == nil || plan?.tripID == trip.id,
                  deleted == nil || deleted?.tripID == trip.id else {throw StorageError.corruptRecord}
            if let plan {return Entry(record:record,context:.visit(plan))}
            if let deleted {return Entry(record:record,context:.deleted(deleted))}
            // Missing context must not silently discard a saved diary or imply a known deletion.
            return Entry(record:record,context:.unavailable(planID))
        }
        entries=captured.enumerated().sorted {a,b in
            if a.element.record.date != b.element.record.date {return a.element.record.date.description<b.element.record.date.description}
            if (a.element.record.planID == nil) != (b.element.record.planID == nil) {return a.element.record.planID == nil}
            if let left=a.element.creationSequence,let right=b.element.creationSequence,left != right {return left<right}
            if (a.element.creationSequence == nil) != (b.element.creationSequence == nil) {return a.element.creationSequence != nil}
            return a.offset<b.offset
        }.map(\.element)
    }
}
