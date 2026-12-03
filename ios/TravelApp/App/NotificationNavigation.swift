import Foundation
import Observation
import UIKit
import UserNotifications
import TravelCore

@MainActor @Observable
final class NotificationNavigation {
    private(set) var pending:TripNotificationIntent?
    private(set) var generation=0
    private(set) var routeVersion=0
    private(set) var destination:NotificationDestination?
    var error:String?
    private var opening=false
    func receive(_ data:Data) {
        do {pending=try JSONDecoder().decode(TripNotificationIntent.self,from:data);error=nil;generation+=1}
        catch {pending=nil;generation+=1;self.error="notifications.targetMissing"}
    }
    func open(_ root:AppCompositionRoot) async {
        guard !opening,let intent=pending else {return}
        opening=true;defer {opening=false}
        let received=generation
        await root.travelSession.prepare(root);await root.diarySession.prepare(root)
        do {
            guard let target=try await root.travelSession.followNotification(intent,root:root,stillCurrent:{self.generation == received && !Task.isCancelled}) else {if received == generation {error="notifications.navigationHeld"};return}
            guard received == generation else {return}
            destination=target;pending=nil;error=nil;routeVersion+=1
        } catch {if received == generation {self.error="notifications.targetMissing";pending=nil}}
    }
}

@MainActor
final class TravelNotificationDelegate:NSObject,UIApplicationDelegate,UNUserNotificationCenterDelegate {
    private var buffered:[Data]=[]
    private var receiver:((Data)->Void)?
    func application(_ application:UIApplication,didFinishLaunchingWithOptions launchOptions:[UIApplication.LaunchOptionsKey:Any]?=nil)->Bool {
        UNUserNotificationCenter.current().delegate=self;return true
    }
    func connect(_ receiver:@escaping (Data)->Void) {
        self.receiver=receiver;for data in buffered {receiver(data)};buffered=[]
    }
    private func deliver(_ data:Data) {if let receiver {receiver(data)} else {buffered.append(data)}}
    nonisolated func userNotificationCenter(_ center:UNUserNotificationCenter,didReceive response:UNNotificationResponse,withCompletionHandler completionHandler:@escaping @Sendable ()->Void) {
        let data:Data?
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,let raw=response.notification.request.content.userInfo["kst.intent"] as? String {data=Data(base64Encoded:raw)} else {data=nil}
        // UIKit's response completion also restores the scene; finish it on the main queue.
        DispatchQueue.main.async {
            if let data {self.deliver(data)}
            completionHandler()
        }
    }
    nonisolated func userNotificationCenter(_ center:UNUserNotificationCenter,willPresent notification:UNNotification,withCompletionHandler completionHandler:@escaping @Sendable (UNNotificationPresentationOptions)->Void) {
        DispatchQueue.main.async {completionHandler([.banner,.sound])}
    }
}
