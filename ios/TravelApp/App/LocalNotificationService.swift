import Foundation
import UserNotifications
import TravelCore

actor LocalNotificationService:NotificationService {
    private let center:UNUserNotificationCenter
    init(center:UNUserNotificationCenter) {self.center=center}
    func authorization() async -> NotificationAuthorization {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized:return .authorized
        case .provisional,.ephemeral:return .provisional
        case .denied:return .denied
        default:return .notDetermined
        }
    }
    func requestAuthorization() async throws -> NotificationAuthorization {
        _ = try await center.requestAuthorization(options:[.alert,.sound]);return await authorization()
    }
    func pending() async throws -> NotificationInventory {
        let all=await center.pendingNotificationRequests(),owned=all.filter{$0.identifier.hasPrefix("kst.")}
        let requests=owned.compactMap {request -> ScheduledTripNotification? in
            guard let raw=request.content.userInfo["kst.intent"] as? String,let data=Data(base64Encoded:raw),
                  let intent=try? JSONDecoder().decode(TripNotificationIntent.self,from:data),intent.requestID == request.identifier,
                  let trigger=request.trigger as? UNCalendarNotificationTrigger,!trigger.repeats else {return nil}
            let components=trigger.dateComponents
            var calendar=Calendar(identifier:.gregorian);calendar.timeZone=components.timeZone ?? TimeZone(secondsFromGMT:0)!
            guard let date=calendar.date(from:components),let fire=try? Instant(date) else {return nil}
            return ScheduledTripNotification(intent:intent,fireAt:fire)
        }
        return NotificationInventory(ids:owned.map(\.identifier),requests:requests,foreignCount:all.count-owned.count)
    }
    func add(_ request:ScheduledTripNotification,locale:String) async throws {
        let content=UNMutableNotificationContent(),language=Locale(identifier:locale)
        let bundle=Bundle.main.path(forResource:locale,ofType:"lproj").flatMap(Bundle.init(path:)) ?? .main
        content.title=String(localized:"notifications.title",bundle:bundle,locale:language)
        content.body=request.intent.kind == .visit ? String(localized:"notifications.visitBody",bundle:bundle,locale:language):String(localized:"notifications.eveningBody",bundle:bundle,locale:language)
        content.sound = .default
        content.userInfo=["kst.intent":try JSONEncoder().encode(request.intent).base64EncodedString()]
        var calendar=Calendar(identifier:.gregorian);calendar.timeZone=TimeZone(secondsFromGMT:0)!
        var components=calendar.dateComponents([.year,.month,.day,.hour,.minute,.second],from:request.fireAt.date)
        components.calendar=calendar;components.timeZone=calendar.timeZone
        try await center.add(UNNotificationRequest(identifier:request.intent.requestID,content:content,trigger:UNCalendarNotificationTrigger(dateMatching:components,repeats:false)))
    }
    func remove(_ ids:[String]) async {
        center.removePendingNotificationRequests(withIdentifiers:ids)
    }
}

#if DEBUG
actor TestNotificationService:NotificationService {
    let mode:String
    private var requests:[String:ScheduledTripNotification]=[:]
    private var failed=false
    init(mode:String) {self.mode=mode}
    func authorization() async -> NotificationAuthorization {mode == "denied" ? .denied:.authorized}
    func requestAuthorization() async throws -> NotificationAuthorization {await authorization()}
    func pending() async throws -> NotificationInventory {NotificationInventory(ids:Array(requests.keys),requests:Array(requests.values),foreignCount:0)}
    func add(_ request:ScheduledTripNotification,locale:String) async throws {
        if mode == "fail",!failed {failed=true;throw StorageError.closed};requests[request.intent.requestID]=request
    }
    func remove(_ ids:[String]) async {for id in ids {requests.removeValue(forKey:id)}}
}
#endif
