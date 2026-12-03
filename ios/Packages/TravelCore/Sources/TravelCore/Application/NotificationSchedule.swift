import Foundation

public enum NotificationScheduleError:Error,Equatable {case ambiguousLocalTime}
public enum NotificationScheduleIssue:Sendable,Equatable {
    case missingTimeZone(UUID)
    case invalidLocalTime(UUID,LocalDate,LocalTime)
}
public struct ScheduledTripNotification:Sendable,Equatable {
    public let intent:TripNotificationIntent
    public let fireAt:Instant
    public init(intent:TripNotificationIntent,fireAt:Instant) {self.intent=intent;self.fireAt=fireAt}
}
public struct NotificationSchedule:Sendable,Equatable {
    public let requests:[ScheduledTripNotification]
    public let issues:[NotificationScheduleIssue]
    public static func instant(date:LocalDate,time:LocalTime,zone:String) throws -> Instant {
        guard let zone=TimeZone(identifier:zone) else {throw DatePolicyError.invalidTimeZone}
        var calendar=Calendar(identifier:.gregorian);calendar.timeZone=zone
        let d=date.description.split(separator:"-").compactMap{Int($0)},t=time.description.split(separator:":").compactMap{Int($0)}
        let components=DateComponents(year:d[0],month:d[1],day:d[2],hour:t[0],minute:t[1],second:0)
        guard let anchor=DatePolicy.utcCalendar.date(from:DateComponents(year:d[0],month:d[1],day:d[2])),
              let first=calendar.nextDate(after:anchor.addingTimeInterval(-172800),matching:components,matchingPolicy:.strict,repeatedTimePolicy:.first),
              let last=calendar.nextDate(after:anchor.addingTimeInterval(-172800),matching:components,matchingPolicy:.strict,repeatedTimePolicy:.last),first == last,
              calendar.dateComponents([.year,.month,.day,.hour,.minute,.second],from:first) == components else {throw NotificationScheduleError.ambiguousLocalTime}
        return try Instant(first)
    }
    public static func build(catalog:TripCatalog,plans:PlanBook,settings:NotificationSettings,now:Instant,revision:Int64=1) throws -> Self {
        var requests:[ScheduledTripNotification]=[],issues:[NotificationScheduleIssue]=[]
        guard settings.visitsEnabled || settings.eveningEnabled else {return Self(requests:[],issues:[])}
        for trip in catalog.trips where trip.completedAt == nil {
            guard let zone=trip.timeZoneID,TimeZone(identifier:zone) != nil else {issues.append(.missingTimeZone(trip.id));continue}
            func append(kind:TripNotificationIntent.Kind,planID:UUID?,date:LocalDate,time:LocalTime) throws {
                do {
                    let fire=try instant(date:date,time:time,zone:zone)
                    guard fire.date>now.date else {return}
                    requests.append(ScheduledTripNotification(intent:try TripNotificationIntent(kind:kind,tripID:trip.id,planID:planID,localDate:date,localTime:time,timeZoneID:zone,targetRevision:revision),fireAt:fire))
                } catch NotificationScheduleError.ambiguousLocalTime {issues.append(.invalidLocalTime(trip.id,date,time))}
            }
            if settings.eveningEnabled,let time=settings.eveningTime {
                for day in trip.days {try append(kind:.evening,planID:nil,date:day.localDate,time:time)}
            }
            if settings.visitsEnabled {
                for plan in plans.plans where plan.tripID == trip.id {
                    guard try trip.calendar.contains(plan.input.date) else {throw StorageError.corruptRecord}
                    if let time=plan.input.time {try append(kind:.visit,planID:plan.id,date:plan.input.date,time:time)}
                }
            }
        }
        return Self(requests:requests.sorted{if $0.fireAt != $1.fireAt {return $0.fireAt.date<$1.fireAt.date};return $0.intent.requestID<$1.intent.requestID},issues:issues)
    }
}
