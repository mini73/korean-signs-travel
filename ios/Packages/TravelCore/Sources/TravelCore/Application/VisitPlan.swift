import Foundation

public struct PlanInput: Codable, Sendable, Equatable {
    public var kindID: String
    public var date: LocalDate
    public var time: LocalTime?
    public var timeText:String?
    public var storeName: String
    public var address: String
    public var activity: String
    public var memo: String
    public init(kindID:String,date:LocalDate,time:LocalTime?,storeName:String,address:String,activity:String,memo:String) {
        self.kindID=kindID; self.date=date; self.time=time; self.storeName=storeName; self.address=address; self.activity=activity; self.memo=memo
    }
    public init(from decoder:any Decoder) throws {
        try rejectUnknownTripFields(decoder,allowed:["kindID","date","time","timeText","storeName","address","activity","memo"])
        let c=try decoder.container(keyedBy:CodingKeys.self)
        self.init(kindID:try c.decode(String.self,forKey:.kindID),date:try c.decode(LocalDate.self,forKey:.date),time:try c.decodeIfPresent(LocalTime.self,forKey:.time),storeName:try c.decode(String.self,forKey:.storeName),address:try c.decode(String.self,forKey:.address),activity:try c.decode(String.self,forKey:.activity),memo:try c.decode(String.self,forKey:.memo))
        timeText=try c.decodeIfPresent(String.self,forKey:.timeText)
    }
}
public struct VisitPlan: Codable, Sendable, Equatable {
    public let id: UUID
    public let tripID: UUID
    public let sequence: Int64
    public let input: PlanInput
    public init(id:UUID,tripID:UUID,sequence:Int64,input:PlanInput,trip:Trip) throws {
        guard trip.id == tripID, sequence > 0, !input.kindID.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
              try trip.calendar.contains(input.date) else { throw StorageError.invalidRequest }
        if let raw=input.timeText {
            guard raw.isEmpty ? input.time == nil : (try? LocalTime(raw)) == input.time && input.time != nil else {throw DatePolicyError.invalidTime}
        }
        self.id=id; self.tripID=tripID; self.sequence=sequence; self.input=input
    }
    public func editing(_ input:PlanInput,trip:Trip) throws -> VisitPlan {
        try VisitPlan(id:id,tripID:tripID,sequence:sequence,input:input,trip:trip)
    }
    public static func displayOrder(_ lhs:VisitPlan,_ rhs:VisitPlan) -> Bool {
        switch (lhs.input.time,rhs.input.time) {
        case let (a?,b?) where a != b: return a.description < b.description
        case (_?,nil): return true
        case (nil,_?): return false
        default: return lhs.sequence == rhs.sequence ? lhs.id.uuidString < rhs.id.uuidString : lhs.sequence < rhs.sequence
        }
    }
    public init(from decoder:any Decoder) throws {
        try rejectUnknownTripFields(decoder,allowed:["id","tripID","sequence","input"])
        let c=try decoder.container(keyedBy:CodingKeys.self)
        id=try c.decode(UUID.self,forKey:.id); tripID=try c.decode(UUID.self,forKey:.tripID)
        sequence=try c.decode(Int64.self,forKey:.sequence); input=try c.decode(PlanInput.self,forKey:.input)
        if let raw=input.timeText {
            guard raw.isEmpty ? input.time == nil : (try? LocalTime(raw)) == input.time && input.time != nil else {throw DatePolicyError.invalidTime}
        }
        guard sequence > 0, !input.kindID.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { throw StorageError.invalidRequest }
    }
}
