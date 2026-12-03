import Foundation

/// Current native storage mapping. Unknown records fail instead of silently disappearing.
public struct BackupPayload: Sendable {
    public let files:[BackupManifest.Category:Data]
    public let media:[MediaReference]
    public init(snapshot:BackupSnapshot) throws {
        let decoder=JSONDecoder(),encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        var grouped:[BackupManifest.Category:[StoredSnapshot]]=[:]
        var photos:[String:MediaReference]=[:],deleted:[DeletedPlanSource]=[]
        var locale="en",requiredDraftIDs=Set<UUID>()
        func add(_ references:[MediaReference]) throws {
            for reference in references {
                try reference.validate()
                if let prior=photos[reference.relativePath],prior != reference {throw StorageError.corruptRecord}
                photos[reference.relativePath]=reference
            }
        }
        for record in snapshot.records {
            let category:BackupManifest.Category
            if record.key.scope == .draft {
                let value=try decoder.decode(DraftCheckpoint.self,from:record.payload)
                try value.validate()
                let versioned=VersionedCheckpoint(revision:record.revision,checkpoint:value)
                switch value.target.context {
                case .dayDiary,.visitDiary:
                    let editor=try DiaryEditor.decode(id:record.key.id,value:versioned)
                    try add(editor.base?.photos ?? [])
                case .tripPlan,.learnPlan:
                    _ = try PlanEditor.decode(id:record.key.id,value:versioned)
                }
                try add(value.attachments);category = .drafts
            } else {
                switch record.key.storageKey {
                case "learning:00000000-0000-0000-0000-000000000001":
                    let value=try decoder.decode(LearningCheckpoint.self,from:record.payload)
                    try value.validate();locale=try LearningDocument.decode(value).locale;category = .learning
                case "quiz:00000000-0000-0000-0000-000000000002":
                    let value=try decoder.decode(QuizCheckpoint.self,from:record.payload);try value.validate()
                    let results=try decoder.decode([QuizCompletion].self,from:value.completedResults)
                    guard results.count<=20,Set(results.map{$0.run.id}).count==results.count,results.allSatisfy({$0.run.complete}) else {throw StorageError.corruptRecord}
                    try results.forEach{try $0.run.validateCompletion()};category = .completedQuizzes
                case "travel:00000000-0000-0000-0000-000000000003":
                    let value=try decoder.decode(TravelCheckpoint.self,from:record.payload);try value.validate()
                    _ = try decoder.decode(TripCatalog.self,from:value.graph);category = .trips
                case "travel:00000000-0000-0000-0000-000000000004":
                    let value=try decoder.decode(TravelCheckpoint.self,from:record.payload);try value.validate()
                    let plans=try decoder.decode(PlanBook.self,from:value.graph);try add(Array(plans.representativePhotos.values));requiredDraftIDs.formUnion(plans.draftIDs);category = .plans
                case "travel:00000000-0000-0000-0000-000000000005":
                    let value=try decoder.decode(TravelCheckpoint.self,from:record.payload);try value.validate()
                    let diaries=try decoder.decode(DiaryBook.self,from:value.graph)
                    try diaries.records.forEach{try add($0.photos)};requiredDraftIDs.formUnion(diaries.draftIDs);deleted=diaries.deletedPlans;category = .diaries
                case "travel:00000000-0000-0000-0000-000000000006":
                    let value=try decoder.decode(TravelCheckpoint.self,from:record.payload);try value.validate()
                    _ = try decoder.decode(NotificationSettings.self,from:value.graph);category = .settings
                default:throw StorageError.unsupportedSchema
                }
            }
            grouped[category,default:[]].append(record)
        }
        guard requiredDraftIDs.isSubset(of:Set(snapshot.records.filter{$0.key.scope == .draft}.map{$0.key.id})) else {throw StorageError.corruptRecord}
        var files:[BackupManifest.Category:Data]=[:]
        for category in BackupManifest.Category.allCases {
            files[category]=try encoder.encode(RecordFile(schemaVersion:1,snapshots:grouped[category] ?? []))
        }
        files[.deletedPlanSources]=try encoder.encode(DeletedFile(schemaVersion:1,records:deleted))
        files[.settings]=try encoder.encode(SettingsFile(schemaVersion:1,locale:locale,snapshots:grouped[.settings] ?? []))
        self.files=files;self.media=photos.values.sorted{$0.relativePath<$1.relativePath}
    }
}
private struct RecordFile:Encodable {let schemaVersion:Int;let snapshots:[StoredSnapshot]}
private struct DeletedFile:Encodable {let schemaVersion:Int;let records:[DeletedPlanSource]}
private struct SettingsFile:Encodable {let schemaVersion:Int;let locale:String;let snapshots:[StoredSnapshot]}
