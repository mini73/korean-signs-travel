import Foundation

public enum RestoreError: Error, Equatable {
    case confirmationRequired, busy, staleGeneration, invalidGeneration, recoveryRequired
}

/// A comparison of whole stores, never a merge or permission to write.
public struct RestorePreview: Sendable {
    public struct Summary: Sendable, Equatable {
        public let recordCount:Int
        public let tripCount:Int
        public let planCount:Int
        public let dayDiaryCount:Int
        public let visitDiaryCount:Int
        public let deletedPlanCount:Int
        public let draftCount:Int
        public let photoCount:Int
        public let photoBytes:Int64
        public let completedQuizCount:Int
        public let learningIncluded:Bool
        public let settingsIncluded:Bool

        init(_ snapshot:BackupSnapshot) throws {
            let payload=try BackupPayload(snapshot:snapshot)
            _ = try BackupValidation.validate(files:payload.files,media:payload.media)
            let decoder=JSONDecoder()
            func graph<T:Decodable>(_ suffix:Int,_ type:T.Type) throws -> T? {
                let key=String(format:"travel:00000000-0000-0000-0000-%012d",suffix)
                guard let record=snapshot.records.first(where:{$0.key.storageKey==key}) else {return nil}
                return try decoder.decode(type,from:decoder.decode(TravelCheckpoint.self,from:record.payload).graph)
            }
            let diaries=try graph(5,DiaryBook.self)
            recordCount=snapshot.records.count
            tripCount=try graph(3,TripCatalog.self)?.trips.count ?? 0
            planCount=try graph(4,PlanBook.self)?.plans.count ?? 0
            dayDiaryCount=diaries?.records.filter{$0.planID==nil}.count ?? 0
            visitDiaryCount=diaries?.records.filter{$0.planID != nil}.count ?? 0
            deletedPlanCount=diaries?.deletedPlans.count ?? 0
            draftCount=snapshot.records.filter{$0.key.scope == .draft}.count
            photoCount=payload.media.count
            photoBytes=try payload.media.reduce(Int64(0)) {sum,photo in
                let result=sum.addingReportingOverflow(photo.byteCount)
                guard !result.overflow else {throw BackupValidationError.limitExceeded}
                return result.partialValue
            }
            if let quiz=snapshot.records.first(where:{$0.key.scope == .quiz}) {
                let checkpoint=try decoder.decode(QuizCheckpoint.self,from:quiz.payload)
                completedQuizCount=try decoder.decode([QuizCompletion].self,from:checkpoint.completedResults).count
            } else {completedQuizCount=0}
            learningIncluded=snapshot.records.contains{$0.key.scope == .learning}
            settingsIncluded=try graph(6,NotificationSettings.self) != nil || learningIncluded
        }
    }
    public let current:Summary
    public let incoming:Summary
    public let contentReferences:[BackupManifest.ContentReference]
    public let contentAssetsIncluded=false
    private let baseline:BackupSnapshot
    private let incomingBaseline:BackupSnapshot

    public init(current:BackupSnapshot,incoming:BackupSnapshot,contentReferences:[BackupManifest.ContentReference]) throws {
        self.current=try Summary(current)
        self.incoming=try Summary(incoming)
        self.contentReferences=contentReferences
        baseline=current
        incomingBaseline=incoming
    }
    public func authorize(current:BackupSnapshot,incoming:BackupSnapshot,confirmed:Bool) throws {
        guard confirmed else {throw RestoreError.confirmationRequired}
        try baseline.requireUnchanged(current.records)
        try incomingBaseline.requireUnchanged(incoming.records)
    }
}
