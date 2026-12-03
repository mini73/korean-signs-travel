import Foundation
import Observation
import TravelCore

struct LearningPlanSource: Equatable { let signID:String; let kindID:String }

@MainActor @Observable
final class TravelModel {
    private let makeID:()->UUID
    init(makeID:@escaping ()->UUID = {UUID()}) {self.makeID=makeID}
    var catalog=TripCatalog()
    var book=try! PlanBook()
    var drafts:[PlanEditor]=[]
    var selectedTripID:UUID?
    var selectedDate:LocalDate?
    var journey:JourneyState?
    var month:CalendarMonth?
    var photoProcessing=false
    var photoCancelled=false
    var cleanupPending=false
    var busy=false
    var ready=false
    var error:String?
    var editor:PlanEditor?
    var editorVisible=false
    var savedPlan:VisitPlan?
    var pendingPlanSave=false
    var draftStored:Bool {editor != nil && editVersion == storedVersion && error == nil}
    var zoneVisible=false
    var pendingToday:UUID?
    var targetNeedingDate:UUID?
    var zone="Asia/Seoul"
    var source:LearningPlanSource?
    var dateNotice=false
    private var revision:Int64=0
    private var catalogPending:(UUID,TripCatalog)?
    private var pendingCreation:UUID?
    private var photoReturnID:UUID?
    private var deletionPending:VisitPlanDeletion.Command?
    var hasPendingCatalog:Bool {catalogPending != nil || deletionPending != nil || cleanupPending}
    private var writeTask:Task<Bool,Never>?
    private var editVersion=0
    private var storedVersion=0
    private var loading=false
    static let catalogID=UUID(uuidString:"00000000-0000-0000-0000-000000000003")!
    var selectedTrip:Trip? { catalog.trips.first{$0.id == selectedTripID} }
    func prepare(_ root:AppCompositionRoot) async {
        guard !ready,!loading else { return }; loading=true; defer {loading=false}
        do {
            guard let repository=root.trips,let engine=root.planning else { throw StorageError.closed }
            if let loaded=try await repository.load(id:Self.catalogID) { catalog=loaded.checkpoint; revision=loaded.revision }
            try await engine.restore(); await refresh(root)
            for plan in book.plans {
                guard let trip=catalog.trips.first(where:{$0.id == plan.tripID}) else {throw StorageError.corruptRecord}
                _ = try plan.editing(plan.input,trip:trip)
            }
            if month == nil { month=try CalendarMonth(containing:DatePolicy.koreaToday(root.now())) }
            ready=true; error=nil
        } catch { self.error="trip.loadError" }
    }
    func refresh(_ root:AppCompositionRoot) async {
        if let engine=root.planning { book=await engine.snapshot(); drafts=await engine.activeDrafts() }
    }
    func create(name:String,start:LocalDate,end:LocalDate,root:AppCompositionRoot) async -> Bool {
        guard !busy,ready,catalogPending == nil else { return false }
        do {
            let trip=try Trip.newKorean(id:makeID(),name:name,start:start,end:end,makeDayID:makeID)
            let candidate=try catalog.adding(trip)
            pendingCreation=trip.id
            guard await saveCatalog(candidate,root:root) else { return false }
            finishCreation(); return true
        } catch { self.error="trip.invalid"; return false }
    }
    private func finishCreation() {
        guard let id=pendingCreation,let trip=catalog.trips.first(where:{$0.id == id}) else {return}
        journey=try? JourneyState(trip:trip,date:trip.startDate)
        selectedTripID=id;selectedDate=trip.startDate;month=try? CalendarMonth(containing:trip.startDate);pendingCreation=nil
    }
    private func saveCatalog(_ candidate:TripCatalog,root:AppCompositionRoot) async -> Bool {
        guard !busy,let repository=root.trips else { return false }
        busy=true; defer {busy=false}
        if catalogPending == nil {catalogPending=(makeID(),candidate)}
        guard let command=catalogPending else {return false}
        do {
            let result=try await repository.commit(id:Self.catalogID,expectedRevision:revision,operationID:command.0,catalog:command.1)
            guard result.checkpoint == command.1, result.revision == revision+1 else {throw StorageError.corruptRecord}
            catalog=result.checkpoint; revision=result.revision; catalogPending=nil; error=nil
            if let previous=journey,let trip=catalog.trips.first(where:{$0.id == previous.tripID}) {
                var next=try JourneyState(trip:trip,date:previous.date)
                if let id=previous.selectedPlanID {next.select(id,in:book)};journey=next
            }
            return true
        } catch { self.error="trip.saveError"; return false }
    }
    func completeTrip(_ id:UUID,root:AppCompositionRoot) async {
        guard ready,!busy,!hasPendingCatalog,!root.diarySession.busy else {return}
        busy=true;let preserved=await flush(root) && root.diarySession.editor == nil;busy=false
        guard preserved else {self.error="trip.saveError";return}
        do {_ = await saveCatalog(try catalog.completing(tripID:id,at:root.now()),root:root)} catch {self.error="trip.invalid"}
    }
    func extendTrip(_ id:UUID,to date:LocalDate,root:AppCompositionRoot) async -> Bool {
        guard ready,!busy,!hasPendingCatalog else {return false}
        do {return await saveCatalog(try catalog.extending(tripID:id,to:date,makeDayID:makeID),root:root)} catch {self.error="trip.invalid";return false}
    }
    func retry(_ root:AppCompositionRoot) async {
        if cleanupPending {
            do {try await root.cleanPlanPhotos();try await root.planning?.restore(reload:true);await refresh(root);cleanupPending=false;error=nil} catch {self.error="trip.photoCleanupError"}
            return
        }
        if deletionPending != nil {await finishDeletion(root);return}
        if let command=catalogPending {
            if await saveCatalog(command.1,root:root) {
                finishCreation()
                if let id=pendingToday {
                    if targetNeedingDate == id {await changeTarget(id,root:root)} else {await requestToday(id,root:root)}
                }
            }
        } else if pendingToday != nil {zoneVisible=true
        } else if editor != nil { _ = await flush(root) }
        else { await prepare(root) }
    }
    func deletePlan(_ plan:VisitPlan,root:AppCompositionRoot,kindLabel:String) async {
        guard ready,!busy,!hasPendingCatalog,!pendingPlanSave,!root.diarySession.busy,!root.diarySession.visible,let deletion=root.planDeletion else {return}
        busy=true
        guard await flush(root),await root.diarySession.flush(root) else {busy=false;return}
        do {deletionPending=try await deletion.prepare(planID:plan.id,operationID:makeID(),kindLabel:kindLabel,locale:root.displayLocale)}
        catch {self.error="trip.deleteError";busy=false;return}
        busy=false;await finishDeletion(root)
    }
    private func finishDeletion(_ root:AppCompositionRoot) async {
        guard !busy,let command=deletionPending,let deletion=root.planDeletion,let planning=root.planning else {return}
        busy=true;defer {busy=false}
        do {
            try await deletion.apply(command)
            // Finish exclusive cleanup before publishing photos that start asynchronous thumbnail reads.
            do {try await root.cleanPlanPhotos()}
            catch {cleanupPending=true;self.error="trip.photoCleanupError"
#if DEBUG
if ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] != nil {self.error="trip.photoCleanupError: \(String(reflecting:error))"}
#endif
}
            try await planning.restore(reload:true);try await root.diarySession.reload(root);await refresh(root)
            editor=nil;savedPlan=nil;editVersion=0;storedVersion=0;journey?.overview();deletionPending=nil
            if !cleanupPending {self.error=nil}
            if let id=photoReturnID,let plan=book.plans.first(where:{$0.id == id}),!cleanupPending {
                photoReturnID=nil;busy=false;await selectJourneyPlan(plan,root:root)
            }
        } catch {self.error="trip.deleteError"}
    }
    func restorePlan(_ plan:VisitPlan,root:AppCompositionRoot) async {
        guard ready,!busy,!hasPendingCatalog,!pendingPlanSave,let service=root.planDeletion else {return}
        busy=true
        guard await flush(root),await root.diarySession.flush(root) else {busy=false;return}
        do {deletionPending=try await service.prepareRestore(planID:plan.id,trip:catalog.trips.first{$0.id == plan.tripID},operationID:makeID())}
        catch {self.error="trip.restoreError";busy=false;return}
        busy=false;await finishDeletion(root)
    }
    func permanentlyDelete(_ plan:VisitPlan,root:AppCompositionRoot) async {
        guard ready,!busy,!hasPendingCatalog,!pendingPlanSave,let service=root.planDeletion else {return}
        busy=true
        guard await flush(root),await root.diarySession.flush(root) else {busy=false;return}
        do {deletionPending=try await service.preparePermanentDeletion(planID:plan.id,operationID:makeID())}
        catch {self.error="trip.deleteError";busy=false;return}
        busy=false;await finishDeletion(root)
    }
    func replacePhoto(_ plan:VisitPlan,root:AppCompositionRoot,load:@escaping @MainActor () async throws -> Data) async {
        guard ready,!busy,!hasPendingCatalog,!pendingPlanSave,let service=root.planDeletion,let repository=root.notificationPlans else {return}
        busy=true;photoProcessing=true;photoCancelled=false
        defer {busy=false;photoProcessing=false}
        guard await flush(root) else {return}
        do {
            guard let saved=try await repository.load(),saved.checkpoint.plans.contains(plan) else {throw TripError.targetNotFound}
            let data=try await load();try Task.checkCancellation()
            guard !photoCancelled else {throw CancellationError()}
            let photo=try await root.preparePlanPhoto(data,plan:plan,revision:saved.revision)
            try Task.checkCancellation();guard !photoCancelled else {throw CancellationError()}
            deletionPending=try await service.preparePhoto(photo,planID:plan.id,operationID:makeID())
            photoReturnID=plan.id
            // Once a save is submitted its outcome must be resolved; cancellation no longer discards it.
            photoProcessing=false;busy=false;await finishDeletion(root)
        } catch {
            self.error=error is CancellationError ? nil:"trip.photoError"
            do {try await root.cleanPlanPhotos()} catch {cleanupPending=true;self.error="trip.photoCleanupError"
#if DEBUG
if ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] != nil {self.error="trip.photoCleanupError: \(String(reflecting:error))"}
#endif
}
        }
    }
    func followNotification(_ intent:TripNotificationIntent,root:AppCompositionRoot,stillCurrent:()->Bool) async throws -> NotificationDestination? {
        guard ready,root.diarySession.ready,!busy,!pendingPlanSave,!hasPendingCatalog,!zoneVisible,
              !root.diarySession.busy,!root.diarySession.pendingSave,root.diarySession.editor?.pendingMedia == nil else {return nil}
        _ = try intent.resolve(catalog:catalog,plans:book)
        busy=true;defer {busy=false}
        guard await flush(root),await root.diarySession.flush(root),stillCurrent() else {return nil}
        let target=try intent.resolve(catalog:catalog,plans:book)
        guard let trip=catalog.trips.first(where:{$0.id == intent.tripID}) else {throw TripError.targetNotFound}
        var candidateEditor:PlanEditor?
        if case .visit(_,let planID,let date)=target {
            guard let engine=root.planning,let plan=book.plans.first(where:{$0.id == planID}) else {throw TripError.targetNotFound}
            candidateEditor=try await engine.open(target:DraftTarget(context:.tripPlan,tripID:trip.id,localDate:date,sourceSignID:nil,targetID:planID),kindID:plan.input.kindID)
        }
        guard stillCurrent() else {return nil}
        await root.diarySession.close(root)
        guard !root.diarySession.visible,stillCurrent() else {return nil}
        var next=try JourneyState(trip:trip,date:intent.localDate)
        if let planID=intent.planID {guard next.select(planID,in:book) else {throw TripError.targetNotFound}}
        editor=candidateEditor;editVersion=0;storedVersion=0;editorVisible=false;savedPlan=nil;source=nil
        selectedTripID=trip.id;selectedDate=intent.localDate;month=try CalendarMonth(containing:intent.localDate);journey=next;error=nil
        return target
    }
    func browse(_ trip:Trip) {
        guard ready,!busy,!hasPendingCatalog else {return}; journey=nil;selectedTripID=trip.id; selectedDate=nil; month=try? CalendarMonth(containing:trip.startDate)
    }
    func openTrip(_ id:UUID,root:AppCompositionRoot) async {
        guard ready,!busy,!hasPendingCatalog,let trip=catalog.trips.first(where:{$0.id == id}),let calendar=try? trip.calendar else {return}
        if source == nil,calendar.needsConfirmation(automaticToday:true) {
            browse(trip)
            await select(calendar.browseDate(scheduled:book.plans.filter{$0.tripID == id}.map{$0.input.date}),root:root)
        } else {await requestToday(id,root:root)}
    }
    func requestToday(_ id:UUID,root:AppCompositionRoot) async {
        guard ready,!busy,!hasPendingCatalog,let trip=catalog.trips.first(where:{$0.id == id}) else {return}
        if editor != nil {
            busy=true;let kept=await flush(root);busy=false
            guard kept else {return}
        }
        do {
            let calendar=try trip.calendar
            let choice=try source == nil ? calendar.entryDate(root.now(),scheduled:book.plans.filter{$0.tripID == id}.map{$0.input.date}) : calendar.learnDate(root.now())
            switch choice {
            case .needsTimeZoneConfirmation: pendingToday=id;zoneVisible=true
            case .selected(let day):
                journey=try JourneyState(trip:trip,date:day);editor=nil;savedPlan=nil
                pendingToday=nil; selectedTripID=id; selectedDate=day; month=try CalendarMonth(containing:day)
                if source != nil { await openPlan(root) }
            }
        } catch {self.error="trip.invalid"}
    }
    func confirmDiaryZone(_ id:UUID,zone:String,root:AppCompositionRoot) async -> Bool {
        do {return await saveCatalog(try catalog.confirmingTimeZone(tripID:id,zone:zone),root:root)}
        catch {self.error="trip.invalidZone";return false}
    }
    func confirmZone(_ root:AppCompositionRoot) async {
        guard let id=pendingToday else {return}
        do { if await saveCatalog(try catalog.confirmingTimeZone(tripID:id,zone:zone),root:root) {
                pendingToday=nil
                if targetNeedingDate == id {await changeTarget(id,root:root)} else {await requestToday(id,root:root)}
            } }
        catch {self.error="trip.invalidZone"}
    }
    func select(_ day:LocalDate,root:AppCompositionRoot) async {
        guard ready,!busy,!hasPendingCatalog,let trip=selectedTrip else {return}
        do { _ = try catalog.select(tripID:trip.id,date:day); selectedDate=day; journey=try JourneyState(trip:trip,date:day); if source != nil {await openPlan(root)} }
        catch {self.error="trip.outside"}
    }
    func openPlan(_ root:AppCompositionRoot,plan:VisitPlan? = nil,presentSheet:Bool=true) async {
        guard ready,!busy,!hasPendingCatalog,let trip=selectedTrip,let day=plan?.input.date ?? selectedDate,let engine=root.planning else {return}
        busy=true;defer {busy=false}
        if editor != nil, !(await flush(root)) {return}
        do {
            let target=try DraftTarget(context:plan != nil || source == nil ? .tripPlan:.learnPlan,tripID:trip.id,localDate:day,sourceSignID:plan == nil ? source?.signID:nil,targetID:plan?.id)
            editor=try await engine.open(target:target,kindID:source?.kindID ?? "")
            editVersion=1; storedVersion=0; editorVisible=presentSheet; savedPlan=nil; error=nil
            _ = await flush(root)
        } catch {self.error="trip.loadError"}
    }
    func selectJourneyPlan(_ plan:VisitPlan,root:AppCompositionRoot) async {
        guard !busy,!pendingPlanSave,!hasPendingCatalog,!editorVisible,
              journey?.plans(in:book).contains(where:{$0.id == plan.id}) == true else {return}
        busy=true
        let kept=await flush(root)
        busy=false
        guard kept else {return}
        await openPlan(root,plan:plan,presentSheet:false)
        if editor?.target.targetID == plan.id {journey?.select(plan.id,in:book)}
    }
    func leaveJourney(_ root:AppCompositionRoot,step:Int?=nil,calendar:Bool=false) async {
        guard !busy,!pendingPlanSave,!hasPendingCatalog,!editorVisible,var next=journey else {return}
        if let step, !next.canMove(step) {return}
        busy=true;defer {busy=false}
        guard await flush(root) else {return}
        if let step {_ = next.move(step)} else {next.overview()}
        journey=calendar ? nil:next;selectedDate=next.date
        month=try? CalendarMonth(containing:next.date)
        editor=nil;savedPlan=nil;editVersion=0;storedVersion=0
    }
    func saveJourneyMemo(_ root:AppCompositionRoot,retrying:Bool=false) async {
        if retrying {await retry(root)} else {await savePlan(root)}
        if let saved=savedPlan {await openPlan(root,plan:saved,presentSheet:false)}
    }
    func changeInput(_ input:PlanInput,root:AppCompositionRoot) {
        guard editor != nil,!busy,!pendingPlanSave,!hasPendingCatalog else {return}; editor?.input=input; editVersion+=1
        Task { _ = await flush(root) }
    }
    func flush(_ root:AppCompositionRoot) async -> Bool {
        if let writeTask {return await writeTask.value}
        let task=Task { @MainActor in
            guard let engine=root.planning else {return false}
            do {
                if await engine.hasPendingSave {
                    let saved=try await engine.retry()
                    if saved.savedPlanID != nil {
                        await refresh(root); savedPlan=book.plans.first{$0.id == saved.savedPlanID}; editor=saved; storedVersion=editVersion; pendingPlanSave=false;error=nil;return true
                    }
                    if var current=editor, current.id == saved.id {
                        let typed=current.input; current=saved; current.input=typed; editor=current
                    }
                    await refresh(root)
                }
                while storedVersion != editVersion {
                    guard let candidate=editor else {return true}
                    let version=editVersion
                    let saved=try await engine.saveDraft(candidate)
                    guard var current=editor,current.id == saved.id else {throw StorageError.staleDraftOperation}
                    let typed=current.input; current=saved; current.input=typed; editor=current; storedVersion=version
                    await refresh(root)
                }
                error=nil; return true
            } catch {self.error="trip.draftError"; return false}
        }
        writeTask=task
        let result=await task.value; writeTask=nil; return result
    }
    func closeEditor(_ root:AppCompositionRoot) async {
        guard !busy,!pendingPlanSave,!hasPendingCatalog else {return};busy=true;defer {busy=false}
        if await flush(root) {
            if let trip=selectedTrip,let day=selectedDate {journey=try? JourneyState(trip:trip,date:day)}
            editorVisible=false; editor=nil
        }
    }
    func continueDraft(_ draft:PlanEditor,root:AppCompositionRoot) async {
        guard !busy,!pendingPlanSave,!hasPendingCatalog else {return};busy=true;defer {busy=false}
        guard await flush(root) else {return}
        guard let trip=catalog.trips.first(where:{$0.id == draft.target.tripID}), (try? trip.calendar.contains(draft.input.date)) == true else {error="trip.targetMissing";return}
        editor=draft; editVersion=0;storedVersion=0;selectedTripID=draft.target.tripID;selectedDate=draft.input.date
        month=try? CalendarMonth(containing:draft.input.date);savedPlan=nil;editorVisible=true
    }
    func changeTarget(_ id:UUID,date:LocalDate? = nil,root:AppCompositionRoot) async {
        guard !busy,!pendingPlanSave,!hasPendingCatalog else {return};busy=true;defer {busy=false}
        guard await flush(root),let original=editor,let trip=catalog.trips.first(where:{$0.id == id}),let engine=root.planning else {return}
        do {
            let choice:DateChoice
            if let date {guard try trip.calendar.contains(date) else {throw DatePolicyError.outOfRange};choice = .selected(date)}
            else {choice=try trip.calendar.changingTarget(selected:original.input.date,now:root.now())}
            guard case .selected(let day)=choice else {targetNeedingDate=id;pendingToday=id;zoneVisible=true;return}
            let target=try DraftTarget(context:original.target.context,tripID:id,localDate:day,sourceSignID:original.target.sourceSignID,targetID:original.target.targetID)
            if original.target.targetID != nil {
                guard id == original.target.tripID else {throw StorageError.invalidRequest}
                editor=try await engine.retargetEditingDraft(original,target:target)
            } else {editor=try await engine.fork(original,target:target)}
            targetNeedingDate=nil;pendingToday=nil;selectedTripID=id;selectedDate=day;dateNotice=day != original.input.date;editVersion+=1;storedVersion=0
            _ = await flush(root)
        } catch {self.error="trip.outside"}
    }
    func savePlan(_ root:AppCompositionRoot) async {
        guard !busy,!hasPendingCatalog,let engine=root.planning else {return}
        busy=true;defer {busy=false}
        guard await flush(root),let current=editor,let trip=catalog.trips.first(where:{$0.id == current.target.tripID}) else {return}
        do {
            guard try root.planningKinds().contains(where:{$0.id == current.input.kindID}) else {throw StorageError.invalidRequest}
            if let signID=current.target.sourceSignID {
                guard try root.planSource(signID:signID).kindID == current.input.kindID else {throw StorageError.invalidRequest}
            }
            pendingPlanSave=true
            savedPlan=try await engine.savePlan(draftID:current.id,trip:trip);pendingPlanSave=false;await refresh(root);error=nil
        } catch StorageError.revisionConflict {pendingPlanSave=false;self.error="trip.conflict"}
        catch {pendingPlanSave=await engine.hasPendingSave;self.error="trip.saveError"}
    }
}
