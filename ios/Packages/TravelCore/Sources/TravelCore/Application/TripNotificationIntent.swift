import Foundation

public enum NotificationDestination: Sendable, Equatable {
    case visit(tripID:UUID,planID:UUID,date:LocalDate)
    case diary(tripID:UUID,date:LocalDate)
}

public struct TripNotificationIntent: Codable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable { case visit, evening }
    public let schemaVersion:Int
    public let kind:Kind
    public let tripID:UUID
    public let planID:UUID?
    public let localDate:LocalDate
    public let localTime:LocalTime
    public let timeZoneID:String
    public let targetRevision:Int64

    public init(kind:Kind,tripID:UUID,planID:UUID?,localDate:LocalDate,localTime:LocalTime,timeZoneID:String,targetRevision:Int64) throws {
        schemaVersion=1;self.kind=kind;self.tripID=tripID;self.planID=planID
        self.localDate=localDate;self.localTime=localTime;self.timeZoneID=timeZoneID;self.targetRevision=targetRevision
        try validate()
    }
    private func validate() throws {
        guard schemaVersion == 1 else {throw StorageError.unsupportedSchema}
        guard (kind == .visit) == (planID != nil),TimeZone(identifier:timeZoneID) != nil,targetRevision>0 else {throw StorageError.invalidRequest}
    }
    public var requestID:String {
        switch kind {
        case .visit:return "kst.visit.\(tripID.uuidString).\(planID!.uuidString)"
        case .evening:return "kst.evening.\(tripID.uuidString).\(localDate.description)"
        }
    }
    public func resolve(catalog:TripCatalog,plans:PlanBook) throws -> NotificationDestination {
        guard let trip=catalog.trips.first(where:{$0.id == tripID}),trip.timeZoneID == timeZoneID,
              try trip.calendar.contains(localDate) else {throw TripError.targetNotFound}
        switch kind {
        case .visit:
            guard let planID,let plan=plans.plans.first(where:{$0.id == planID && $0.tripID == tripID}),
                  plan.input.date == localDate,plan.input.time == localTime else {throw TripError.targetNotFound}
            return .visit(tripID:tripID,planID:planID,date:localDate)
        case .evening:return .diary(tripID:tripID,date:localDate)
        }
    }
    public init(from decoder:any Decoder) throws {
        try rejectUnknownTripFields(decoder,allowed:["schemaVersion","kind","tripID","planID","localDate","localTime","timeZoneID","targetRevision"])
        let c=try decoder.container(keyedBy:CodingKeys.self)
        schemaVersion=try c.decode(Int.self,forKey:.schemaVersion);kind=try c.decode(Kind.self,forKey:.kind)
        tripID=try c.decode(UUID.self,forKey:.tripID);planID=try c.decodeIfPresent(UUID.self,forKey:.planID)
        localDate=try c.decode(LocalDate.self,forKey:.localDate);localTime=try c.decode(LocalTime.self,forKey:.localTime)
        timeZoneID=try c.decode(String.self,forKey:.timeZoneID);targetRevision=try c.decode(Int64.self,forKey:.targetRevision)
        try validate()
    }
}
