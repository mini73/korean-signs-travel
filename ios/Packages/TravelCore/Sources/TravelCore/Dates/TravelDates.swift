import Foundation

public enum DatePolicyError: Error { case invalidDate, invalidTime, invalidInstant, invalidTimeZone, outOfRange }

public struct LocalDate: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    public let description: String
    public init(_ value: String) throws {
        guard value.range(of: "^[0-9]{4}-[0-9]{2}-[0-9]{2}$", options: .regularExpression) != nil else { throw DatePolicyError.invalidDate }
        let parts = value.split(separator: "-").compactMap { Int($0) }
        let calendar = DatePolicy.utcCalendar
        guard parts[0] >= 1, let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)),
              calendar.component(.year, from: date) == parts[0], calendar.component(.month, from: date) == parts[1],
              calendar.component(.day, from: date) == parts[2] else { throw DatePolicyError.invalidDate }
        description = value
    }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.description < rhs.description }
    public func adding(days: Int) throws -> Self {
        let parts = description.split(separator: "-").compactMap { Int($0) }
        let calendar = DatePolicy.utcCalendar
        guard let start = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)),
              let result = calendar.date(byAdding: .day, value: days, to: start) else { throw DatePolicyError.invalidDate }
        return try DatePolicy.localDate(Instant(result), timeZoneID: "UTC")
    }
    public init(from decoder: any Decoder) throws { try self.init(decoder.singleValueContainer().decode(String.self)) }
    public func encode(to encoder: any Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(description) }
}

public struct LocalTime: Hashable, Codable, Sendable, CustomStringConvertible {
    public let description: String
    public init(_ value: String) throws {
        guard value.range(of: "^([01][0-9]|2[0-3]):[0-5][0-9]$", options: .regularExpression) != nil else { throw DatePolicyError.invalidTime }
        description = value
    }
    public init(from decoder: any Decoder) throws { try self.init(decoder.singleValueContainer().decode(String.self)) }
    public func encode(to encoder: any Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(description) }
}

public struct Instant: Hashable, Codable, Sendable {
    public let date: Date
    public init(_ date: Date) throws {
        guard date.timeIntervalSince1970.isFinite else { throw DatePolicyError.invalidInstant }
        self.date = date
    }
    public init(from decoder: any Decoder) throws { try self.init(Date(timeIntervalSince1970: decoder.singleValueContainer().decode(Double.self))) }
    public func encode(to encoder: any Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(date.timeIntervalSince1970) }
}

public enum DatePolicy {
    public static let koreanTimeZoneID = "Asia/Seoul"
    static var utcCalendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: 0)!; return c }
    public static func localDate(_ instant: Instant, timeZoneID: String) throws -> LocalDate {
        guard let zone = TimeZone(identifier: timeZoneID) else { throw DatePolicyError.invalidTimeZone }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let c = calendar.dateComponents([.era, .year, .month, .day], from: instant.date)
        guard c.era == 1, let y = c.year, (1...9999).contains(y), let m = c.month, let d = c.day else { throw DatePolicyError.invalidDate }
        return try LocalDate(String(format: "%04d-%02d-%02d", y, m, d))
    }
    public static func koreaToday(_ instant: Instant) throws -> LocalDate { try localDate(instant, timeZoneID: koreanTimeZoneID) }
    public static func deviceDate(_ instant: Instant, deviceTimeZoneID: String) throws -> LocalDate { try localDate(instant, timeZoneID: deviceTimeZoneID) }
}

public enum DateChoice: Equatable, Sendable { case selected(LocalDate), needsTimeZoneConfirmation }

public struct TripCalendar: Sendable {
    public let start: LocalDate
    public let end: LocalDate
    public let timeZoneID: String?
    public init(start: LocalDate, end: LocalDate, timeZoneID: String?) throws {
        guard start <= end else { throw DatePolicyError.outOfRange }
        self.start = start; self.end = end; self.timeZoneID = timeZoneID
    }
    public func contains(_ date: LocalDate) -> Bool { (start...end).contains(date) }
    public func needsConfirmation(automaticToday: Bool) -> Bool { automaticToday && timeZoneID.flatMap(TimeZone.init(identifier:)) == nil }
    public func planDate(displayed: LocalDate, explicit: LocalDate? = nil) throws -> LocalDate {
        let date = explicit ?? displayed
        guard contains(date) else { throw DatePolicyError.outOfRange }
        return date
    }
    public func browseDate(scheduled: [LocalDate]) -> LocalDate { scheduled.filter(contains).min() ?? start }
    public func learnDate(_ now: Instant) throws -> DateChoice { try todayOrFallback(now, fallback: start) }
    public func diaryDate(_ now: Instant) throws -> DateChoice { try todayOrFallback(now, fallback: start) }
    public func entryDate(_ now: Instant, scheduled: [LocalDate]) throws -> DateChoice { try todayOrFallback(now, fallback: browseDate(scheduled: scheduled)) }
    public func changingTarget(selected: LocalDate?, now: Instant) throws -> DateChoice {
        if let selected, contains(selected) { return .selected(selected) }
        return try learnDate(now)
    }
    public func adjacent(to date: LocalDate, offset: Int) throws -> LocalDate? {
        guard contains(date), offset == -1 || offset == 1 else { throw DatePolicyError.outOfRange }
        if (offset == -1 && date == start) || (offset == 1 && date == end) { return nil }
        let next = try date.adding(days: offset)
        return contains(next) ? next : nil
    }
    private func todayOrFallback(_ now: Instant, fallback: LocalDate) throws -> DateChoice {
        guard let zone = timeZoneID, TimeZone(identifier: zone) != nil else { return .needsTimeZoneConfirmation }
        let today = try DatePolicy.localDate(now, timeZoneID: zone)
        return .selected(contains(today) ? today : fallback)
    }
}
