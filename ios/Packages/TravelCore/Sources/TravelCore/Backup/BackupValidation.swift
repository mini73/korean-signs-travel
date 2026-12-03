import Foundation

public enum BackupValidationError: Error, Equatable { case limitExceeded, invalidPackage, invalidReference }

/// Temporary defensive ceilings, not a supported-volume or performance guarantee.
public enum BackupValidation {
    public static let packageBytes:Int64 = 1_073_741_824
    public static let photoBytes:Int64 = 67_108_864
    public static let dataBytes:Int64 = 33_554_432
    public static let manifestBytes:Int64 = 2_097_152
    public static let photoCount = 10_000
    public static let recordCount = 100_000
    public static let jsonDepth = 64

    /// Inspect encoded checkpoint JSON as well as the outer envelope before domain decoding.
    public static func checkJSON(_ bytes:Data) throws -> Int {
        var count=0
        try inspect(bytes,level:0,count:&count)
        return count
    }
    private static func inspect(_ bytes:Data,level:Int,count:inout Int) throws {
        guard bytes.count<=dataBytes,level<jsonDepth else {throw BackupValidationError.limitExceeded}
        var depth=level,quoted=false,escaped=false
        for byte in bytes {
            if quoted {
                if escaped {escaped=false} else if byte==92 {escaped=true} else if byte==34 {quoted=false}
            } else if byte==34 {quoted=true}
            else if byte==123 || byte==91 {depth+=1;guard depth<=jsonDepth else {throw BackupValidationError.limitExceeded}}
            else if byte==125 || byte==93 {depth-=1}
        }
        let object=try JSONSerialization.jsonObject(with:bytes,options:[.fragmentsAllowed])
        try walk(object,level:level,count:&count)
    }
    private static func walk(_ value:Any,level:Int,count:inout Int) throws {
        guard level<=jsonDepth else {throw BackupValidationError.limitExceeded}
        if let object=value as? [String:Any] {
            if object["id"] != nil || object["signID"] != nil || object["streak"] != nil && object["due"] != nil || object["scheduledDate"] != nil && object["planID"] != nil {
                count+=1;guard count<=recordCount else {throw BackupValidationError.limitExceeded}
            }
            for (key,value) in object {
                // These are the existing Codable Data fields; never inspect user text as base64.
                if ["payload","graph","events","progress","queue","session","undo","completedResults","_0"].contains(key),let text=value as? String {
                    guard let nested=Data(base64Encoded:text) else {throw BackupValidationError.invalidPackage}
                    try inspect(nested,level:level+1,count:&count)
                } else {try walk(value,level:level+1,count:&count)}
            }
        } else if let array=value as? [Any] {for item in array {try walk(item,level:level+1,count:&count)}}
    }
    public static func validate(files:[BackupManifest.Category:Data],media:[MediaReference]) throws -> BackupSnapshot {
        guard Set(files.keys)==Set(BackupManifest.Category.allCases),media.count<=photoCount else {throw BackupValidationError.invalidPackage}
        var records:[StoredSnapshot]=[],count=0
        for category in BackupManifest.Category.allCases {
            let bytes=files[category]!
            count += try checkJSON(bytes)
            guard count<=recordCount else {throw BackupValidationError.limitExceeded}
            let envelope=try JSONDecoder().decode(Envelope.self,from:bytes)
            guard envelope.schemaVersion==1 else {throw BackupContractError.unsupportedVersion}
            if category != .deletedPlanSources {
                guard let snapshots=envelope.snapshots else {throw BackupValidationError.invalidPackage}
                records += snapshots
            }
        }
        let snapshot=try BackupSnapshot(records:records)
        let canonical=try BackupPayload(snapshot:snapshot)
        for category in BackupManifest.Category.allCases {
            let actual=try JSONSerialization.jsonObject(with:files[category]!) as? NSDictionary
            let expected=try JSONSerialization.jsonObject(with:canonical.files[category]!) as? NSDictionary
            guard actual==expected else {throw BackupValidationError.invalidPackage}
        }
        guard media.sorted(by:{$0.relativePath<$1.relativePath})==canonical.media else {throw BackupValidationError.invalidReference}
        try relationships(snapshot)
        return snapshot
    }
    private struct Envelope:Decodable {let schemaVersion:Int;let snapshots:[StoredSnapshot]?}
    private static func relationships(_ snapshot:BackupSnapshot) throws {
        let decoder=JSONDecoder()
        func graph<T:Decodable>(_ suffix:String,_ type:T.Type) throws -> T? {
            guard let row=snapshot.records.first(where:{$0.key.storageKey=="travel:00000000-0000-0000-0000-00000000000"+suffix}) else {return nil}
            return try decoder.decode(type,from:decoder.decode(TravelCheckpoint.self,from:row.payload).graph)
        }
        let trips=try graph("3",TripCatalog.self) ?? TripCatalog()
        let plans=try graph("4",PlanBook.self) ?? PlanBook()
        let diaries=try graph("5",DiaryBook.self) ?? DiaryBook()
        let tripMap=Dictionary(uniqueKeysWithValues:trips.trips.map{($0.id,$0)})
        let planMap=Dictionary(uniqueKeysWithValues:plans.plans.map{($0.id,$0)})
        let deleted=Dictionary(uniqueKeysWithValues:diaries.deletedPlans.map{($0.planID,$0)})
        let savedDiaries=Dictionary(uniqueKeysWithValues:diaries.records.map{($0.id,$0)})
        for plan in plans.plans {
            guard let trip=tripMap[plan.tripID],deleted[plan.id]==nil,try trip.calendar.contains(plan.input.date) else {throw BackupValidationError.invalidReference}
        }
        for plan in plans.trashedPlans {
            guard let source=deleted[plan.id],source.tripID == plan.tripID,source.kindID == plan.input.kindID,
                  source.storeName == plan.input.storeName,source.activity == plan.input.activity,
                  source.scheduledDate == plan.input.date,source.scheduledTime == plan.input.time,source.creationSequence == plan.sequence else {throw BackupValidationError.invalidReference}
        }
        for source in diaries.deletedPlans {
            guard tripMap[source.tripID] != nil,planMap[source.planID]==nil else {throw BackupValidationError.invalidReference}
        }
        func checkDiary(_ record:DiaryRecord) throws {
            guard tripMap[record.tripID] != nil else {throw BackupValidationError.invalidReference}
            if let saved=savedDiaries[record.id],saved.owner != record.owner || saved.date != record.date {throw BackupValidationError.invalidReference}
            if let id=record.planID {
                if let plan=planMap[id],plan.tripID != record.tripID {throw BackupValidationError.invalidReference}
                if let source=deleted[id],source.tripID != record.tripID {throw BackupValidationError.invalidReference}
                // B-09: missing live/deleted plan context does not invalidate a preserved visit diary.
            }
        }
        try diaries.records.forEach(checkDiary)
        let planDrafts=Set(plans.draftIDs),diaryDrafts=Set(diaries.draftIDs)
        guard planDrafts.isDisjoint(with:diaryDrafts) else {throw BackupValidationError.invalidReference}
        for row in snapshot.records where row.key.scope == .draft {
            let draft=try decoder.decode(DraftCheckpoint.self,from:row.payload)
            if let tripID=draft.target.tripID,tripMap[tripID]==nil {throw BackupValidationError.invalidReference}
            let value=VersionedCheckpoint(revision:row.revision,checkpoint:draft)
            switch draft.target.context {
            case .dayDiary,.visitDiary:
                guard !planDrafts.contains(row.key.id) else {throw BackupValidationError.invalidReference}
                let editor=try DiaryEditor.decode(id:row.key.id,value:value)
                try checkDiary(editor.record)
                if let base=editor.base {try checkDiary(base)}
            case .tripPlan,.learnPlan:
                guard !diaryDrafts.contains(row.key.id) else {throw BackupValidationError.invalidReference}
                let editor=try PlanEditor.decode(id:row.key.id,value:value)
                for id in [editor.savedPlanID,editor.target.targetID].compactMap({$0}) {
                    if let plan=planMap[id],plan.tripID != editor.target.tripID {throw BackupValidationError.invalidReference}
                    if let source=deleted[id],source.tripID != editor.target.tripID {throw BackupValidationError.invalidReference}
                }
            }
        }
    }
}
