import Foundation
import Testing
@testable import TravelCore

private func instant(_ iso: String) throws -> Instant {
    try Instant(#require(ISO8601DateFormatter().date(from: iso)))
}
private func day(_ value: String) throws -> LocalDate { try LocalDate(value) }

@Test func dateAndTimeRejectInvalidOrNormalizedInputs() throws {
    for value in ["2023-02-29", "2024-02-30", "2024-13-01", "0000-01-01", "2024-2-01", "2024-01-01Z"] {
        #expect(throws: DatePolicyError.self) { try LocalDate(value) }
        #expect(throws: (any Error).self) { try JSONDecoder().decode(LocalDate.self, from: Data("\"\(value)\"".utf8)) }
    }
    for value in ["24:00", "12:60", "1:30", "12:30:00"] { #expect(throws: DatePolicyError.self) { try LocalTime(value) } }
    #expect(try LocalTime("00:00").description == "00:00")
    #expect(try JSONDecoder().decode(LocalDate.self, from: JSONEncoder().encode(day("2024-02-29"))) == day("2024-02-29"))
    #expect(throws: DatePolicyError.self) { try Instant(Date(timeIntervalSince1970: .infinity)) }
}

@Test(arguments: [
    ("2024-02-28", "2024-02-29"), ("2024-02-29", "2024-03-01"),
    ("2023-12-31", "2024-01-01"), ("2024-03-10", "2024-03-11"), ("2024-11-03", "2024-11-04")
]) func calendarDayAdditionDoesNotUseDeviceTimeZone(pair: (String, String)) throws {
    #expect(try day(pair.0).adding(days: 1) == day(pair.1))
    #expect(try day(pair.1).adding(days: -1) == day(pair.0))
}

@Test(arguments: [
    ("2024-02-29T14:59:59Z", "2024-02-29", "2024-02-29"),
    ("2024-02-29T15:00:00Z", "2024-03-01", "2024-02-29"),
    ("2024-03-10T09:59:59Z", "2024-03-10", "2024-03-10"),
    ("2024-03-10T10:00:00Z", "2024-03-10", "2024-03-10"),
    ("2024-11-03T08:59:59Z", "2024-11-03", "2024-11-03"),
    ("2024-11-03T09:00:00Z", "2024-11-03", "2024-11-03")
]) func koreaAndDestinationDatesAreExplicit(row: (String, String, String)) throws {
    let now = try instant(row.0)
    #expect(try DatePolicy.koreaToday(now) == day(row.1))
    #expect(try DatePolicy.localDate(now, timeZoneID: "America/Los_Angeles") == day(row.2))
    for device in ["Asia/Seoul", "America/Los_Angeles", "UTC"] {
        _ = try DatePolicy.deviceDate(now, deviceTimeZoneID: device)
        #expect(try DatePolicy.koreaToday(now) == day(row.1))
    }
}

@Test func defaultDatesRespectEntryReasonAndPreserveExplicitDates() throws {
    let trip = try TripCalendar(start: day("2024-03-01"), end: day("2024-03-05"), timeZoneID: "Asia/Seoul")
    let now = try instant("2024-03-02T15:01:00Z")
    #expect(try trip.learnDate(now) == .selected(day("2024-03-03")))
    #expect(try trip.planDate(displayed: day("2024-03-02"), explicit: day("2024-03-04")) == day("2024-03-04"))
    #expect(try trip.changingTarget(selected: day("2024-03-02"), now: now) == .selected(day("2024-03-02")))
    #expect(try trip.changingTarget(selected: day("2024-02-29"), now: now) == .selected(day("2024-03-03")))
    let outside = try instant("2024-04-01T00:00:00Z")
    #expect(try trip.learnDate(outside) == .selected(day("2024-03-01")))
    #expect(try trip.entryDate(outside, scheduled: [day("2024-03-04"), day("2024-03-02")]) == .selected(day("2024-03-02")))
    #expect(try trip.diaryDate(outside) == .selected(day("2024-03-01")))
}

@Test func missingZoneNeverFallsBackToDeviceOrBlocksExplicitDates() throws {
    for zone in [nil, "bad-zone"] as [String?] {
        let trip = try TripCalendar(start: day("2024-03-01"), end: day("2024-03-05"), timeZoneID: zone)
        let now = try instant("2024-03-02T15:00:00Z")
        #expect(try trip.learnDate(now) == .needsTimeZoneConfirmation)
        #expect(trip.needsConfirmation(automaticToday: true))
        #expect(!trip.needsConfirmation(automaticToday: false))
        #expect(try trip.planDate(displayed: day("2024-03-04")) == day("2024-03-04"))
        #expect(try trip.changingTarget(selected: day("2024-03-02"), now: now) == .selected(day("2024-03-02")))
        #expect(try trip.browseDate(scheduled: [day("2024-03-03")]) == day("2024-03-03"))
    }
}

@Test func boundsAndInstantRoundTripArePreserved() throws {
    #expect(throws: DatePolicyError.self) { try TripCalendar(start: day("2024-03-02"), end: day("2024-03-01"), timeZoneID: nil) }
    let trip = try TripCalendar(start: day("2024-03-01"), end: day("2024-03-01"), timeZoneID: "Asia/Seoul")
    #expect(try trip.adjacent(to: day("2024-03-01"), offset: 1) == nil)
    #expect(try trip.adjacent(to: day("2024-03-01"), offset: -1) == nil)
    #expect(throws: DatePolicyError.self) { try trip.planDate(displayed: day("2024-02-29")) }
    let now = try instant("2024-03-02T15:00:00Z")
    #expect(try JSONDecoder().decode(Instant.self, from: JSONEncoder().encode(now)) == now)
}

@Test func deviceOnlyDisplayDateMayDifferWithoutChangingStoredDate() throws {
    let now = try instant("2024-02-29T15:00:00Z")
    let stored = try day("2024-02-29")
    #expect(try DatePolicy.deviceDate(now, deviceTimeZoneID: "Asia/Seoul") == day("2024-03-01"))
    #expect(try DatePolicy.deviceDate(now, deviceTimeZoneID: "America/Los_Angeles") == stored)
    #expect(try DatePolicy.deviceDate(now, deviceTimeZoneID: "UTC") == stored)
    #expect(stored.description == "2024-02-29")
    #expect(DatePolicy.koreanTimeZoneID == "Asia/Seoul")
}
