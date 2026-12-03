import Foundation

public enum TripError: Error, Equatable { case targetNotFound }

public struct TripDay: Codable, Sendable, Equatable {
    public let id: UUID
    public let tripID: UUID
    public let localDate: LocalDate

    init(id: UUID, tripID: UUID, localDate: LocalDate) {
        self.id = id; self.tripID = tripID; self.localDate = localDate
    }

    public init(from decoder: any Decoder) throws {
        try rejectUnknownTripFields(decoder, allowed: ["id", "tripID", "localDate"])
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(UUID.self, forKey: .id), tripID: try c.decode(UUID.self, forKey: .tripID),
                  localDate: try c.decode(LocalDate.self, forKey: .localDate))
    }
}

public struct Trip: Codable, Sendable, Equatable {
    public let id: UUID
    public let name: String
    public let startDate: LocalDate
    public let endDate: LocalDate
    public let timeZoneID: String?
    public let days: [TripDay]
    public let completedAt: Instant?

    public var calendar: TripCalendar {
        get throws { try TripCalendar(start: startDate, end: endDate, timeZoneID: timeZoneID) }
    }

    private init(id: UUID, name: String, startDate: LocalDate, endDate: LocalDate, timeZoneID: String?, days: [TripDay], completedAt:Instant?=nil) throws {
        self.id = id; self.name = name; self.startDate = startDate; self.endDate = endDate
        self.timeZoneID = timeZoneID; self.days = days;self.completedAt=completedAt
        try validate()
    }

    public static func newKorean(id: UUID, name: String, start: LocalDate, end: LocalDate, makeDayID: () -> UUID) throws -> Trip {
        _ = try TripCalendar(start: start, end: end, timeZoneID: DatePolicy.koreanTimeZoneID)
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw StorageError.invalidRequest }
        var days: [TripDay] = [], date = start
        while true {
            days.append(TripDay(id: makeDayID(), tripID: id, localDate: date))
            if date == end { break }
            date = try date.adding(days: 1)
        }
        return try Trip(id: id, name: name, startDate: start, endDate: end, timeZoneID: DatePolicy.koreanTimeZoneID, days: days)
    }

    public func completing(at instant:Instant) throws -> Trip {
        guard completedAt == nil else {return self}
        return try Trip(id:id,name:name,startDate:startDate,endDate:endDate,timeZoneID:timeZoneID,days:days,completedAt:instant)
    }
    public func shouldOfferRecap(at instant:Instant) throws -> Bool {
        guard completedAt == nil,let zone=timeZoneID,TimeZone(identifier:zone) != nil else {return false}
        return try DatePolicy.localDate(instant,timeZoneID:zone) >= endDate
    }
    public func extending(to end:LocalDate,makeDayID:()->UUID) throws -> Trip {
        guard completedAt == nil,end>endDate else {throw StorageError.invalidRequest}
        var extended=days,date=endDate
        while date<end {date=try date.adding(days:1);extended.append(TripDay(id:makeDayID(),tripID:id,localDate:date))}
        return try Trip(id:id,name:name,startDate:startDate,endDate:end,timeZoneID:timeZoneID,days:extended)
    }
    func validate() throws {
        _ = try calendar
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              days.first?.localDate == startDate, days.last?.localDate == endDate,
              Set(days.map(\.id)).count == days.count,
              days.allSatisfy({ $0.tripID == id }) else { throw StorageError.invalidRequest }
        for (previous, next) in zip(days, days.dropFirst()) {
            guard try previous.localDate.adding(days: 1) == next.localDate else { throw StorageError.invalidRequest }
        }
    }

    public init(from decoder: any Decoder) throws {
        try rejectUnknownTripFields(decoder, allowed: ["id", "name", "startDate", "endDate", "timeZoneID", "days", "completedAt"])
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(id: c.decode(UUID.self, forKey: .id), name: c.decode(String.self, forKey: .name),
                      startDate: c.decode(LocalDate.self, forKey: .startDate), endDate: c.decode(LocalDate.self, forKey: .endDate),
                      timeZoneID: c.decodeIfPresent(String.self, forKey: .timeZoneID), days: c.decode([TripDay].self, forKey: .days),completedAt:c.decodeIfPresent(Instant.self,forKey:.completedAt))
    }
}

public struct TripCatalog: Codable, Sendable, Equatable {
    public let schemaVersion: Int
    public let trips: [Trip]

    public init() { schemaVersion = 1; trips = [] }

    private init(trips: [Trip]) throws {
        schemaVersion = 1; self.trips = trips
        try validate()
    }

    public func adding(_ trip: Trip) throws -> TripCatalog {
        try TripCatalog(trips: trips + [trip])
    }

    public func completing(tripID:UUID,at instant:Instant) throws -> TripCatalog {
        guard trips.contains(where:{$0.id == tripID}) else {throw TripError.targetNotFound}
        return try TripCatalog(trips:trips.map{$0.id == tripID ? try $0.completing(at:instant):$0})
    }
    public func extending(tripID:UUID,to date:LocalDate,makeDayID:()->UUID) throws -> TripCatalog {
        guard trips.contains(where:{$0.id == tripID}) else {throw TripError.targetNotFound}
        return try TripCatalog(trips:trips.map{$0.id == tripID ? try $0.extending(to:date,makeDayID:makeDayID):$0})
    }
    // Selection is read-only: it does not save a date, choose a plan, or request today's timezone.
    public func select(tripID: UUID, date: LocalDate) throws -> TripDay {
        guard let trip = trips.first(where: { $0.id == tripID }),
              let day = trip.days.first(where: { $0.localDate == date }) else { throw TripError.targetNotFound }
        return day
    }

    func validate() throws {
        guard schemaVersion == 1 else { throw StorageError.unsupportedSchema }
        guard Set(trips.map(\.id)).count == trips.count else { throw StorageError.invalidRequest }
        try trips.forEach { try $0.validate() }
        let dayIDs = trips.flatMap { $0.days.map(\.id) }
        guard Set(dayIDs).count == dayIDs.count else { throw StorageError.invalidRequest }
    }

    public init(from decoder: any Decoder) throws {
        try rejectUnknownTripFields(decoder, allowed: ["schemaVersion", "trips"])
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        guard schemaVersion == 1 else { throw StorageError.unsupportedSchema }
        trips = try c.decode([Trip].self, forKey: .trips)
        try validate()
    }
}

// Reject newer fields rather than silently dropping them in the next whole-checkpoint save.
func rejectUnknownTripFields(_ decoder: any Decoder, allowed: Set<String>) throws {
    let keys = try decoder.container(keyedBy: TripField.self).allKeys.map(\.stringValue)
    guard Set(keys).isSubset(of: allowed) else { throw StorageError.unsupportedSchema }
}

private struct TripField: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { return nil }
}

public struct TripCatalogRepository: Sendable {
    private let travel: any TravelStore
    public init(travel: any TravelStore) { self.travel = travel }

    public func load(id: UUID) async throws -> VersionedCheckpoint<TripCatalog>? {
        guard let stored = try await travel.load(id: id) else { return nil }
        return try decode(stored)
    }

    // Retry the same candidate, revision and operation ID; do not regenerate trip/day IDs.
    public func commit(id: UUID, expectedRevision: Int64, operationID: UUID, catalog: TripCatalog) async throws -> VersionedCheckpoint<TripCatalog> {
        try catalog.validate()
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let stored = try await travel.commit(id: id, expectedRevision: expectedRevision, operationID: operationID,
                                            checkpoint: TravelCheckpoint(graph: encoder.encode(catalog)))
        return try decode(stored)
    }

    private func decode(_ stored: VersionedCheckpoint<TravelCheckpoint>) throws -> VersionedCheckpoint<TripCatalog> {
        VersionedCheckpoint(revision: stored.revision, checkpoint: try JSONDecoder().decode(TripCatalog.self, from: stored.checkpoint.graph))
    }
}

extension Trip {
    public func confirmingTimeZone(_ zone:String) throws -> Trip {
        guard TimeZone(identifier:zone) != nil else { throw DatePolicyError.invalidTimeZone }
        if let current=timeZoneID, TimeZone(identifier:current) != nil {
            guard current == zone else { throw StorageError.invalidRequest }
            return self
        }
        return try Trip(id:id,name:name,startDate:startDate,endDate:endDate,timeZoneID:zone,days:days,completedAt:completedAt)
    }
}
extension TripCatalog {
    public func confirmingTimeZone(tripID:UUID,zone:String) throws -> TripCatalog {
        guard trips.contains(where:{$0.id == tripID}) else { throw TripError.targetNotFound }
        return try TripCatalog(trips:trips.map { $0.id == tripID ? try $0.confirmingTimeZone(zone) : $0 })
    }
}
