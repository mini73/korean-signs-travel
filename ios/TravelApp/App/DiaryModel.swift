import Foundation
import Observation
import TravelCore

@MainActor @Observable
final class DiaryModel {
    var book=try! DiaryBook()
    var drafts:[DiaryEditor]=[]
    var editor:DiaryEditor?
    var readingRecord:DiaryRecord?
    var visible=false
    var busy=false
    var ready=false
    var error:String?
    var pendingSave=false
    private var photoWritePending=false
    private var version=0
    private var storedVersion=0
    private var writing:Task<Bool,Never>?
    var draftStored:Bool {editor != nil && version == storedVersion && error == nil}
    var saved:Bool {guard let editor else {return false};return book.records.contains(editor.record) && error == nil}
    func prepare(_ root:AppCompositionRoot) async {
        guard !ready,!busy else {return};busy=true;defer {busy=false}
        do {guard let engine=root.diaryEngine else {throw StorageError.closed};try await engine.restore();book=await engine.snapshot();drafts=await engine.activeDrafts();ready=true;self.error=nil}
        catch {self.error="diary.loadError"}
    }
    func open(_ root:AppCompositionRoot,trip:Trip,date:LocalDate,plan:VisitPlan?=nil,recordID:UUID?=nil,draftID:UUID?=nil) async {
        guard ready,!busy,!pendingSave,let engine=root.diaryEngine else {return};busy=true;defer {busy=false}
        guard await flush(root) else {return}
        do {
            if let draftID {editor=try await engine.openDraft(id:draftID)} else if let recordID {editor=try await engine.openSaved(id:recordID)} else {editor=try await engine.open(trip:trip,date:date,plan:plan)}
            readingRecord=nil;version=0;storedVersion=0;visible=true;self.error=nil
        } catch {self.error="diary.loadError"}
    }
    func read(_ record:DiaryRecord) {
        guard ready,!busy,!pendingSave,!visible else {return}
        readingRecord=record;editor=nil;visible=true;error=nil
    }
    func reload(_ root:AppCompositionRoot) async throws {
        guard !busy,!visible,let engine=root.diaryEngine else {throw StorageError.invalidRequest}
        try await engine.restore(reload:true);book=await engine.snapshot();drafts=await engine.activeDrafts();editor=nil;ready=true
    }
    func changeText(_ text:String,root:AppCompositionRoot) {
        guard !busy,!pendingSave,let old=editor,old.pendingMedia == nil else {return}
        do {editor?.record=try old.record.editing(text:text,photos:old.record.photos);version+=1;Task {_ = await flush(root)}}
        catch {self.error="diary.saveError"}
    }
    func changePhotos(_ root:AppCompositionRoot,index:Int,action:String) {
        guard !busy,!pendingSave,let old=editor,old.pendingMedia == nil,old.record.photos.indices.contains(index) else {return}
        do {
            if action == "rotate" {editor?.record=try old.record.rotatingPhoto(at:index)}
            else {
                var photos=old.record.photos
                if action == "remove" {photos.remove(at:index)}
                else if action == "up",index>0 {photos.swapAt(index,index-1)} else {return}
                editor?.record=try old.record.editing(text:old.record.text,photos:photos)
            }
            version+=1;Task {_ = await flush(root)}
        } catch {self.error="diary.saveError"}
    }
    func importPhoto(_ root:AppCompositionRoot,load:() async throws -> Data) async {
        guard !busy,!pendingSave,editor?.pendingMedia == nil,let engine=root.diaryEngine else {return}
        busy=true;defer {busy=false}
        guard await flush(root),let original=editor else {return}
        do {
            let waiting=try await engine.beginPhoto(original,token:UUID());editor=waiting
            let data=try await load()
            let prepared=try await root.prepareDiaryPhoto(data,editor:waiting)
            let complete=try await engine.finishPhoto(waiting,prepared:prepared)
            guard editor?.id == complete.id else {throw StorageError.staleDraftOperation}
            editor=complete;self.error=nil
        } catch {photoWritePending=await engine.hasPendingSave;self.error="diary.photoError"}
    }
    func cancelPhoto(_ root:AppCompositionRoot) async {
        guard !busy,!pendingSave,let engine=root.diaryEngine else {return};busy=true;defer {busy=false}
        guard await flush(root),let current=editor else {return}
        do {editor=try await engine.cancelPhoto(current);self.error=nil}
        catch {self.error="diary.photoError"}
    }
    func flush(_ root:AppCompositionRoot) async -> Bool {
        if let writing {return await writing.value}
        let task=Task { @MainActor in
            guard let engine=root.diaryEngine else {return false}
            do {
                if await engine.hasPendingSave {
                    let recovered=try await engine.retry()
                    if recovered.saved {
                        book=await engine.snapshot();editor=try await engine.openSaved(id:recovered.record.id);version=0;storedVersion=0;pendingSave=false;self.error=nil;return true
                    }
                    if photoWritePending {editor=recovered;photoWritePending=false}
                    else if let typed=editor?.record,editor?.id == recovered.id {editor=recovered;editor?.record=typed}
                }
                while storedVersion != version {
                    guard let candidate=editor else {return true}
                    let savingVersion=version
                    let value=try await engine.checkpoint(candidate)
                    guard let typed=editor?.record,editor?.id == value.id else {throw StorageError.staleDraftOperation}
                    editor=value;editor?.record=typed;storedVersion=savingVersion
                }
                self.error=nil;return true
            } catch {self.error="diary.draftError";return false}
        }
        writing=task;let result=await task.value;writing=nil;return result
    }
    func save(_ root:AppCompositionRoot) async {
        guard !busy,!pendingSave,let engine=root.diaryEngine else {return};busy=true;defer {busy=false}
        guard await flush(root),let current=editor else {return}
        do {
            let value=try await engine.save(current);book=await engine.snapshot()
            editor=try await engine.openSaved(id:value.record.id);version=0;storedVersion=0;self.error=nil
        } catch {pendingSave=await engine.hasPendingSave;self.error="diary.saveError"}
    }
    func retry(_ root:AppCompositionRoot) async {
        guard !busy else {return};busy=true
        _ = await flush(root);busy=false
    }
    func close(_ root:AppCompositionRoot) async {
        guard !busy,!pendingSave,editor?.pendingMedia == nil else {return};busy=true;defer {busy=false}
        if await flush(root) {if let engine=root.diaryEngine {drafts=await engine.activeDrafts()};visible=false;editor=nil;readingRecord=nil}
    }
}
