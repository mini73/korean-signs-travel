import Foundation
import Testing
@testable import TravelCore

@Test func koreanTripCreatesInclusiveStableDaysAcrossLeapMonth() throws {
    let trip = try Trip.newKorean(id: UUID(), name: "서울", start: LocalDate("2024-02-28"), end: LocalDate("2024-03-01"), makeDayID: { UUID() })
    #expect(trip.timeZoneID == "Asia/Seoul")
    #expect(trip.days.map(\.localDate.description) == ["2024-02-28", "2024-02-29", "2024-03-01"])
    #expect(trip.days.allSatisfy { $0.tripID == trip.id })
    #expect(Set(trip.days.map(\.id)).count == 3)
    let one = try Trip.newKorean(id: UUID(), name: "끝날", start: LocalDate("9999-12-31"), end: LocalDate("9999-12-31"), makeDayID: { UUID() })
    #expect(one.days.count == 1)
    #expect(try JSONDecoder().decode(Trip.self, from: JSONEncoder().encode(trip)) == trip)
}

@Test func tripCreationRejectsInvalidRangeNameAndDuplicateDayIDs() throws {
    let day = try LocalDate("2024-02-29")
    #expect(throws: DatePolicyError.outOfRange) { try Trip.newKorean(id: UUID(), name: "Test", start: day, end: day.adding(days: -1), makeDayID: { UUID() }) }
    #expect(throws: StorageError.invalidRequest) { try Trip.newKorean(id: UUID(), name: " \n", start: day, end: day, makeDayID: { UUID() }) }
    let duplicate = UUID()
    #expect(throws: StorageError.invalidRequest) { try Trip.newKorean(id: UUID(), name: "Test", start: day, end: day.adding(days: 1), makeDayID: { duplicate }) }
}

@Test func overlappingTripsSelectByTripAndDateWithoutChangingCatalog() throws {
    let day = try LocalDate("2024-02-29")
    let first = try Trip.newKorean(id: UUID(), name: "A", start: day, end: day.adding(days: 1), makeDayID: { UUID() })
    let second = try Trip.newKorean(id: UUID(), name: "B", start: day, end: day, makeDayID: { UUID() })
    let catalog = try TripCatalog().adding(first).adding(second)
    let bytes = try JSONEncoder().encode(catalog)
    #expect(try catalog.select(tripID: first.id, date: day) == first.days[0])
    #expect(try catalog.select(tripID: second.id, date: day) == second.days[0])
    #expect(first.days[0].id != second.days[0].id)
    #expect(throws: TripError.targetNotFound) { try catalog.select(tripID: UUID(), date: day) }
    #expect(throws: TripError.targetNotFound) { try catalog.select(tripID: second.id, date: day.adding(days: 1)) }
    #expect(throws: StorageError.invalidRequest) { try catalog.adding(first) }
    #expect(try JSONDecoder().decode(TripCatalog.self, from: bytes) == catalog)
}

@Test func missingOrInvalidLegacyZoneIsPreservedDuringExplicitSelection() throws {
    let trip = try Trip.newKorean(id: UUID(), name: "Existing", start: LocalDate("2024-02-29"), end: LocalDate("2024-02-29"), makeDayID: { UUID() })
    for zone in [nil, "invalid/zone"] as [String?] {
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(trip)) as? [String: Any])
        json["timeZoneID"] = zone
        let restored = try JSONDecoder().decode(Trip.self, from: JSONSerialization.data(withJSONObject: json))
        let catalog = try TripCatalog().adding(restored)
        #expect(restored.timeZoneID == zone)
        #expect(try catalog.select(tripID: trip.id, date: trip.startDate) == trip.days[0])
        #expect(try restored.calendar.needsConfirmation(automaticToday: true))
        #expect(try !restored.calendar.needsConfirmation(automaticToday: false))
    }
}

@Test func malformedTripDaysAreRejectedOnDecode() throws {
    let trip = try Trip.newKorean(id: UUID(), name: "Test", start: LocalDate("2024-02-29"), end: LocalDate("2024-03-01"), makeDayID: { UUID() })
    let original = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(trip)) as? [String: Any])
    let days = try #require(original["days"] as? [[String: Any]])
    var wrongOwner = days; wrongOwner[0]["tripID"] = UUID().uuidString
    var wrongDate = days; wrongDate[1]["localDate"] = "2024-02-29"
    for badDays in [Array(days.prefix(1)), [days[0], days[0]], wrongOwner, wrongDate] {
        var json = original; json["days"] = badDays
        let data = try JSONSerialization.data(withJSONObject: json)
        #expect(throws: StorageError.invalidRequest) { try JSONDecoder().decode(Trip.self, from: data) }
    }
}

@Test func planningKindsNeedReviewButNotPhotosOrLearning() throws {
    let data = Data(#"{"schemaVersion":1,"id":"synthetic","version":1,"testOnly":true,"kinds":[{"id":"cafe","reviewed":true},{"id":"unreviewed","reviewed":false}],"signs":[],"questions":[]}"#.utf8)
    let manifest = try JSONDecoder().decode(ContentManifest.self, from: data)
    #expect(throws: ContentError.testOnly) { try manifest.planningKinds() }
    #expect(try manifest.planningKinds(allowTestFixtures: true).map(\.id) == ["cafe"])
}

@Test func futureOrUnknownGraphFieldsAndCrossTripDayIDsAreRejected() throws {
    let trip = try Trip.newKorean(id: UUID(), name: "A", start: LocalDate("2024-02-29"), end: LocalDate("2024-02-29"), makeDayID: { UUID() })
    let catalog = try TripCatalog().adding(trip)
    var future = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(catalog)) as? [String: Any])
    future["schemaVersion"] = 2
    #expect(throws: StorageError.unsupportedSchema) { try JSONDecoder().decode(TripCatalog.self, from: JSONSerialization.data(withJSONObject: future)) }
    let unknown = Data(#"{"schemaVersion":1,"trips":[],"dayDiary":{"text":"preserve"}}"#.utf8)
    #expect(throws: StorageError.unsupportedSchema) { try JSONDecoder().decode(TripCatalog.self, from: unknown) }
    var unknownTrip = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(trip)) as? [String: Any])
    unknownTrip["futureLifecycleField"] = 123
    #expect(throws: StorageError.unsupportedSchema) { try JSONDecoder().decode(Trip.self, from: JSONSerialization.data(withJSONObject: unknownTrip)) }
    let second = try Trip.newKorean(id: UUID(), name: "B", start: trip.startDate, end: trip.endDate, makeDayID: { trip.days[0].id })
    #expect(throws: StorageError.invalidRequest) { try catalog.adding(second) }
}
