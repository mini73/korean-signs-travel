import Foundation
import Observation
import TravelCore

@MainActor @Observable
final class NotificationModel {
    var settings=try! NotificationSettings()
    var ready=false
    var saving=false
    var refreshing=false
    var authorization:NotificationAuthorization = .notDetermined
    var result:NotificationReconciliation?
    var issues:[NotificationScheduleIssue]=[]
    var error:String?
    var saveError:String?
    private var revision:Int64=0
    private var pending:(UUID,NotificationSettings)?
    private var again=false
    var hasPendingSave:Bool {pending != nil}
    func prepare(_ root:AppCompositionRoot) async {
        guard !ready,!saving,let repo=root.notificationSettings else {return}
        saving=true;defer {saving=false}
        do {if let stored=try await repo.load() {settings=stored.checkpoint;revision=stored.revision};ready=true;saveError=nil}
        catch {saveError="notifications.loadError"}
    }
    func save(_ candidate:NotificationSettings,root:AppCompositionRoot) async -> Bool {
        guard ready,!saving,let repo=root.notificationSettings else {return false}
        saving=true
        if pending == nil {pending=(UUID(),candidate)}
        guard let command=pending else {saving=false;return false}
        do {
            let saved=try await repo.commit(command.1,revision:revision,operationID:command.0)
            settings=saved.checkpoint;revision=saved.revision;pending=nil;saveError=nil;saving=false
            await refresh(root);return true
        } catch {saveError="notifications.saveError";saving=false;return false}
    }
    func requestPermission(_ root:AppCompositionRoot) async {
        guard !saving,let service=root.notifications else {return}
        saving=true
        do {authorization=try await service.requestAuthorization();saveError=nil} catch {saveError="notifications.permissionError"}
        saving=false;await refresh(root)
    }
    func refresh(_ root:AppCompositionRoot) async {
        if refreshing {again=true;return}
        refreshing=true;defer {refreshing=false}
        await root.retryRestoreNotifications()
        repeat {
            again=false
            await prepare(root)
            guard ready,let service=root.notifications,let trips=root.trips,let planStore=root.notificationPlans else {return}
            do {
                let catalog=try await trips.load(id:TravelModel.catalogID),plans=try await planStore.load()
                let schedule=try NotificationSchedule.build(catalog:catalog?.checkpoint ?? TripCatalog(),plans:plans?.checkpoint ?? PlanBook(),settings:settings,now:root.now(),revision:max(1,max(catalog?.revision ?? 0,plans?.revision ?? 0)))
                issues=schedule.issues
                authorization=await service.authorization()
                result=try await NotificationReconciler(service:service).apply(schedule,locale:root.displayLocale);error=nil
            } catch {result=nil;self.error="notifications.scheduleError"}
        } while again
    }
}
