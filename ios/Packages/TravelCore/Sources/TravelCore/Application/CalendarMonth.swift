import Foundation

public struct CalendarMonth: Equatable, Sendable {
    public let first: LocalDate
    public let days: [LocalDate]
    public init(containing date: LocalDate) throws {
        first=try LocalDate(String(date.description.prefix(7))+"-01")
        var values=[first], next=first
        while next.description.suffix(2) != "31" {
            guard let candidate=try? next.adding(days:1), candidate.description.prefix(7)==first.description.prefix(7) else { break }
            values.append(candidate); next=candidate
        }
        days=values
    }
    public var leadingBlankCount:Int {
        let parts=first.description.split(separator:"-").compactMap {Int($0)}
        let calendar=DatePolicy.utcCalendar
        let date=calendar.date(from:DateComponents(year:parts[0],month:parts[1],day:1,hour:12))!
        return calendar.component(.weekday,from:date)-1
    }
    public func moving(_ offset: Int) throws -> CalendarMonth {
        guard offset == -1 || offset == 1 else { throw DatePolicyError.outOfRange }
        return try CalendarMonth(containing: offset == -1 ? first.adding(days:-1) : days.last!.adding(days:1))
    }
}
