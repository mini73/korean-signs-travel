import Foundation
import TravelCore
import TravelInfrastructure
import Observation
import UIKit
import UserNotifications
import ImageIO
import UniformTypeIdentifiers
#if DEBUG
import CryptoKit
#endif

@MainActor
@Observable
final class AppCompositionRoot: BackupSnapshotSource {
    private let clock:() throws -> Instant
    private let backgroundPreference: BackgroundPreference
    var backgroundMode: BackgroundMode { didSet { backgroundPreference.save(backgroundMode) } }
    init(clock:@escaping () throws -> Instant = {try Instant(Date())}, preferences: UserDefaults? = nil) {
        self.clock = clock
        var defaults = preferences ?? .standard
        #if DEBUG
        if preferences == nil, let raw = ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"],
           let id = UUID(uuidString: raw), let isolated = UserDefaults(suiteName: "KSTUITests." + id.uuidString) {
            defaults = isolated
        }
        #endif
        let preference = BackgroundPreference(defaults: defaults)
        backgroundPreference = preference
        backgroundMode = preference.load()
    }
    private var storage: RestoreStoreClient?
    private var restoreStore: LocalRestoreStore?
    private var restoring=false
    #if DEBUG
    private var testedPrivateRestore=false
    #endif
    private(set) var restoreNotificationError: Error?
    private var privateBackups: LocalBackupPackages?
    private(set) var backupPreparationError: Error?
    private(set) var learning: (any LearningStore)?
    private(set) var travel: (any TravelStore)?
    private(set) var trips: TripCatalogRepository?
    private(set) var quiz: (any QuizResultStore)?
    private(set) var studiedSigns: (any StudiedSignQuery)?
    private(set) var learningEngine: LearningEngine?
    var quizSession = QuizSessionModel()
    var travelSession = TravelModel()
    var diarySession = DiaryModel()
    var notificationSession = NotificationModel()
    var notificationNavigation = NotificationNavigation()
    private(set) var notifications:(any NotificationService)?
    private(set) var notificationSettings:NotificationSettingsRepository?
    private(set) var notificationPlans:PlanningRepository?
    private(set) var diaryEngine:DiaryEngine?
    private(set) var planDeletion:VisitPlanDeletion?
    private(set) var media:(any MediaFiles)?
    private(set) var bookFiles:(any BookExportFiles)?
    private(set) var planning: PlanningEngine?
    private var testContentRoot: URL?
    @ObservationIgnored private var bundledPackCache: LoadedContentPack?
    @ObservationIgnored private var bundledCardsCache: [String:[LearningCard]] = [:]
    @ObservationIgnored private let bundledImages: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>(); cache.totalCostLimit = 32 * 1024 * 1024; return cache
    }()
    @ObservationIgnored private var bundledAudio: [String: URL] = [:]
    private var contentIsImmutableBundle: Bool {
        guard let path=try? contentManifestURL().resolvingSymlinksInPath().path,
              let root=Bundle.main.resourceURL?.resolvingSymlinksInPath().path else {return false}
        return path.hasPrefix(root+"/")
    }
    var usesTestContent: Bool { testContentRoot != nil }
    private var bundledDevelopmentContent: URL? {
        #if DEBUG
        let env=ProcessInfo.processInfo.environment
        // Existing isolated tests keep their own fixtures unless this path is explicitly selected.
        guard UUID(uuidString:env["KST_UI_TEST_STORAGE_ID"] ?? "") == nil || env["KST_UI_TEST_BUNDLED_CONTENT"] == "1",
              let root=Bundle.main.resourceURL?.appendingPathComponent("DevelopmentContent"),
              FileManager.default.fileExists(atPath:root.appendingPathComponent("manifest.json").path) else {return nil}
        return root
        #else
        return nil
        #endif
    }
    var previewsCandidateContent: Bool {
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        return bundledDevelopmentContent != nil || (Bundle.main.bundleIdentifier?.hasSuffix(".contentreview") == true &&
                Bundle.main.object(forInfoDictionaryKey: "KSTCandidatePreview") as? Bool == true) ||
            (UUID(uuidString: environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil &&
             environment["KST_UI_TEST_CANDIDATE_PREVIEW"] == "1")
        #else
        return false
        #endif
    }
    var displayLocale = "en"

    func bookInput(tripID:UUID) async throws -> BookInput {
        guard let storage,let trips else {throw StorageError.closed}
        let planRepo=PlanningRepository(storage:storage,id:UUID(uuidString:"00000000-0000-0000-0000-000000000004")!)
        let diaryRepo=DiaryRepository(storage:storage,id:UUID(uuidString:"00000000-0000-0000-0000-000000000005")!)
        let catalog=try await trips.load(id:TravelModel.catalogID),plans=try await planRepo.load(),diaries=try await diaryRepo.load()
        guard let trip=catalog?.checkpoint.trips.first(where:{$0.id == tripID}) else {throw TripError.targetNotFound}
        guard try await trips.load(id:TravelModel.catalogID)?.revision == catalog?.revision,
              try await planRepo.load()?.revision == plans?.revision,
              try await diaryRepo.load()?.revision == diaries?.revision else {throw StorageError.revisionConflict}
        return try BookInput(trip:trip,diaries:diaries?.checkpoint ?? DiaryBook(),plans:plans?.checkpoint ?? PlanBook())
    }

    #if DEBUG
    func journeyRecordDigest() async throws -> String {
        guard UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,let storage else {throw StorageError.closed}
        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        let repo=PlanningRepository(storage:storage,id:UUID(uuidString:"00000000-0000-0000-0000-000000000004")!)
        var data=try encoder.encode(try await repo.load()?.checkpoint.plans ?? [])
        let diary=try await DiaryRepository(storage:storage,id:UUID(uuidString:"00000000-0000-0000-0000-000000000005")!).load()?.checkpoint
        data.append(try encoder.encode(diary?.records ?? []));data.append(try encoder.encode(diary?.deletedPlans ?? []))
        for (scope,id) in [(StorageScope.travel,3),(.learning,1),(.quiz,2)] {
            let key=SnapshotKey(scope:scope,id:UUID(uuidString:String(format:"00000000-0000-0000-0000-%012d",id))!)
            if let snapshot=try await storage.read(key) {data.append(snapshot.payload)}
        }
        return SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()
    }
    #endif
    func prepare() async throws {
        #if DEBUG
        if UUID(uuidString: ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,
           ProcessInfo.processInfo.environment["KST_UI_TEST_OFFLINE"] == "1" { try await OfflineTestProtocol.installAndVerify() }
        #endif

        if storage != nil { return }
        try Task.checkCancellation()
        let directory: URL
        #if DEBUG
        if let raw = ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"], let id = UUID(uuidString: raw) {
            directory = FileManager.default.temporaryDirectory.appendingPathComponent("KSTUITests/" + id.uuidString)
        } else {
            directory = try Self.dataDirectory()
        }
        #else
        directory = try Self.dataDirectory()
        #endif
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let owner = try LocalRestoreStore(root:directory)
        try await owner.recoverInterrupted()
        try await owner.cleanInterruptedStaging()
        let opened = await owner.client()
        do {
            _ = try await CheckStorage(storage: opened, now: { Date() }, makeID: { UUID() }).run()
            let mediaFiles=opened
            _ = try await mediaFiles.recoverPending()
            try await opened.removeUnreferencedPlanPhotos()
            media=mediaFiles
            bookFiles=LocalBookExportFiles(root:FileManager.default.temporaryDirectory.appendingPathComponent("BookExports",isDirectory:true))
            #if DEBUG
            if UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil {bookFiles=LocalBookExportFiles(root:directory.appendingPathComponent("BookExports",isDirectory:true))}
            #endif
            let backups=LocalBackupPackages(root:directory.appendingPathComponent("InternalBackups",isDirectory:true))
            privateBackups=backups
            do {try await backups.recoverInterrupted();backupPreparationError=nil}
            catch {backupPreparationError=error}
            storage = opened;restoreStore=owner
            notificationSettings=NotificationSettingsRepository(storage:opened)
            notificationPlans=PlanningRepository(storage:opened,id:UUID(uuidString:"00000000-0000-0000-0000-000000000004")!)
            notifications=LocalNotificationService(center:.current())
            #if DEBUG
            if UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil {
                if ProcessInfo.processInfo.environment["KST_UI_TEST_REAL_NOTIFICATIONS"] != "1" || Bundle.main.bundleIdentifier?.hasSuffix(".notificationtests") != true {
                    notifications=TestNotificationService(mode:ProcessInfo.processInfo.environment["KST_UI_TEST_NOTIFICATIONS"] ?? "denied")
                }
            }
            #endif
            var learningStore: any LearningStore = LearningRepository(storage: opened)
            #if DEBUG
            if UUID(uuidString: ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,
               ProcessInfo.processInfo.environment["KST_UI_TEST_MANIFEST"] != nil,
               let count = Int(ProcessInfo.processInfo.environment["KST_UI_TEST_FAIL_LEARNING_COMMIT"] ?? ""), count > 0 {
                learningStore = UITestLearningStore(base: learningStore, failAt: count)
            }
            #endif
            learning = learningStore
            learningEngine = LearningEngine(store: learningStore,
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
                now: { try Instant(Date()) }, makeID: { UUID() })
            let travelRepository = TravelRepository(storage: opened)
            var tripStore:any TravelStore=travelRepository
            var planningStore:any PlanningStore=PlanningRepository(storage:opened,id:UUID(uuidString:"00000000-0000-0000-0000-000000000004")!)
            #if DEBUG
            let testEnvironment=ProcessInfo.processInfo.environment
            if UUID(uuidString:testEnvironment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil {
                if let raw=testEnvironment["KST_UI_TEST_TRIPS"],let data=Data(base64Encoded:raw) {
                    let repository=TripCatalogRepository(travel:travelRepository)
                    if try await repository.load(id:TravelModel.catalogID) == nil {
                        let seed=try JSONDecoder().decode(TripCatalog.self,from:data)
                        _ = try await repository.commit(id:TravelModel.catalogID,expectedRevision:0,operationID:UUID(),catalog:seed)
                    }
                }
                if let raw=testEnvironment["KST_UI_TEST_PLANS"],let data=Data(base64Encoded:raw),try await planningStore.load() == nil {
                    _ = try await planningStore.commit(book:JSONDecoder().decode(PlanBook.self,from:data),revision:0,operationID:UUID(),draft:nil)
                }
                if let count=Int(testEnvironment["KST_UI_TEST_FAIL_TRIP_COMMIT"] ?? ""),count>0 {tripStore=UITestTravelStore(base:tripStore,failAt:count)}
                if let count=Int(testEnvironment["KST_UI_TEST_FAIL_PLAN_COMMIT"] ?? ""),count>0 {planningStore=UITestPlanningStore(base:planningStore,failAt:count)}
                if testEnvironment["KST_UI_TEST_PLAN_DELAY"] == "1" {planningStore=UITestPlanningStore(base:planningStore,failAt:0,delay:300_000_000)}
                if let memo=testEnvironment["KST_UI_TEST_BLOCK_DRAFT_MEMO"] {planningStore=UITestPlanningStore(base:planningStore,failAt:0,blockedMemo:memo)}
                if testEnvironment["KST_UI_TEST_FAIL_PLAN_SAVE"] == "1" {planningStore=UITestPlanningStore(base:planningStore,failAt:1,onlyPlans:true)}
            }
            #endif
            travel = tripStore
            trips = TripCatalogRepository(travel: tripStore)
            planning = PlanningEngine(store:planningStore,makeID:{UUID()})
            var diaryStore:any DiaryStore=DiaryRepository(storage:opened,id:UUID(uuidString:"00000000-0000-0000-0000-000000000005")!)
            #if DEBUG
            if UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,ProcessInfo.processInfo.environment["KST_UI_TEST_BOOK"] == "1" {
                try await seedBookTest(storage:opened,media:mediaFiles,directory:directory)
            }
            #endif
            #if DEBUG
            if UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,let count=Int(ProcessInfo.processInfo.environment["KST_UI_TEST_FAIL_DIARY_COMMIT"] ?? ""),count>0 {diaryStore=UITestDiaryStore(base:diaryStore,failAt:count)}
            if UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,ProcessInfo.processInfo.environment["KST_UI_TEST_FAIL_PREPARED_PHOTO"] == "1" {diaryStore=UITestDiaryStore(base:diaryStore,failAt:1,preparedPhotoOnly:true)}
            #endif
            #if DEBUG
            if UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,ProcessInfo.processInfo.environment["KST_UI_TEST_FAIL_DIARY_LOAD"] == "1" {diaryStore=UITestDiaryStore(base:diaryStore,failAt:0,failLoad:true)}
            #endif
            diaryEngine=DiaryEngine(store:diaryStore,makeID:{UUID()})
            var deletionStorage:any SnapshotStore=opened
            #if DEBUG
            if UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,ProcessInfo.processInfo.environment["KST_UI_TEST_FAIL_DELETION"] == "1" {deletionStorage=UITestDeletionStorage(base:opened)}
            #endif
            planDeletion=VisitPlanDeletion(storage:deletionStorage,planBookID:UUID(uuidString:"00000000-0000-0000-0000-000000000004")!,diaryBookID:UUID(uuidString:"00000000-0000-0000-0000-000000000005")!)
            quiz = QuizRepository(storage: opened)
            studiedSigns = LearningHistoryQuery(storage: opened)
            #if DEBUG
            let environment = ProcessInfo.processInfo.environment
            if UUID(uuidString: environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,
               let raw = environment["KST_UI_TEST_MANIFEST"], let manifestData = Data(base64Encoded: raw),
               let rawPhoto = environment["KST_UI_TEST_PHOTO"], let photo = Data(base64Encoded: rawPhoto) {
                let manifest = try JSONDecoder().decode(ContentManifest.self, from: manifestData)
                try manifest.validate(allowTestFixtures: true)
                guard manifest.testOnly, manifest.signs.allSatisfy({ $0.photo.path == "fixture.png" }) else { throw ContentError.invalidManifest }
                let fixture = directory.appendingPathComponent("synthetic-content")
                try FileManager.default.createDirectory(at: fixture, withIntermediateDirectories: true)
                try manifestData.write(to: fixture.appendingPathComponent("manifest.json"), options: .atomic)
                try photo.write(to: fixture.appendingPathComponent("fixture.png"), options: .atomic)
                testContentRoot = fixture
            }
            #endif
            #if DEBUG
            if UUID(uuidString: environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,
               let path = environment["KST_UI_TEST_CONTENT_PATH"] {
                let source = URL(fileURLWithPath: path)
                let pack = try ContentPackLoader.load(manifestURL: source.appendingPathComponent("manifest.json"), allowTestFixtures: true)
                guard pack.manifest.testOnly else { throw ContentError.testOnly }
                let fixture = directory.appendingPathComponent("candidate-content")
                try FileManager.default.createDirectory(at: fixture, withIntermediateDirectories: true)
                for sign in pack.manifest.signs {
                    for asset in [sign.photo.path, sign.pronunciation?.path].compactMap({ $0 }) {
                        guard (try? ContentPackLoader.assetDigest(path: asset, root: source)) != nil else { continue }
                        let target = fixture.appendingPathComponent(asset)
                        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                        try Data(contentsOf: source.appendingPathComponent(asset)).write(to: target, options: .atomic)
                    }
                }
                try JSONEncoder().encode(pack.manifest).write(to: fixture.appendingPathComponent("manifest.json"), options: .atomic)
                testContentRoot = fixture
            }
            #endif
            #if DEBUG
            if previewsCandidateContent && testContentRoot == nil {
                guard let root = bundledDevelopmentContent ?? Bundle.main.resourceURL?.appendingPathComponent("ReviewContent"),
                      FileManager.default.fileExists(atPath: root.appendingPathComponent("manifest.json").path) else { throw ContentError.invalidManifest }
                _ = try ContentPackLoader.loadCandidatePreview(manifestURL: root.appendingPathComponent("manifest.json"))
                testContentRoot = root
            }
            #endif
            displayLocale="en"
            if let state = try await learningEngine?.restore() { displayLocale = state.document.locale }
            await retryRestoreNotifications()
            #if DEBUG
            if !testedPrivateRestore,UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,ProcessInfo.processInfo.environment["KST_UI_TEST_PRIVATE_RESTORE"] == "1" {
                testedPrivateRestore=true
                let package=try await preparePrivateBackup()
                let preview=try await previewPrivateRestore(package.directory)
                _ = try await restorePrivatePackage(preview,confirmed:true)
            }
            #endif
        } catch {
            try? await owner.close()
            storage = nil; restoreStore=nil; learningEngine = nil
            throw error
        }
    }

    // Internal preparation only. No share route or user-facing completion state exists.
    func preparePrivateBackup() async throws -> PreparedBackupPackage {
        guard let privateBackups,let media else {throw StorageError.closed}
        let pack=try JSONDecoder().decode(ContentManifest.self,from:Data(contentsOf:contentManifestURL()))
        try pack.validate(allowTestFixtures:usesTestContent)
        do {
            let package=try await privateBackups.prepare(source:self,media:media,contentReferences:try await restoreStore?.restoredContentReferences() ?? [.init(id:pack.id,version:pack.version)])
            backupPreparationError=nil
            return package
        } catch {backupPreparationError=error;throw error}
    }
    // Private, validated packages only; no Files/import/share UI until encryption is decided.
    func previewPrivateRestore(_ package:URL) async throws -> PrivateRestorePreview {
        try await requireBackupReady()
        guard let restoreStore else {throw StorageError.closed}
        return try await restoreStore.preview(package)
    }
    func restorePrivatePackage(_ preview:PrivateRestorePreview,confirmed:Bool) async throws -> PrivateRestoreReceipt {
        guard confirmed else {throw RestoreError.confirmationRequired}
        try await requireBackupReady()
        guard let owner=restoreStore else {throw StorageError.closed}
        restoring=true;defer{restoring=false}
        let result:Result<PrivateRestoreReceipt,Error>
        do {result = .success(try await owner.restore(preview,confirmed:true))}
        catch {result = .failure(error)}
        try await owner.close()
        storage=nil;restoreStore=nil
        quizSession=QuizSessionModel();travelSession=TravelModel();diarySession=DiaryModel()
        notificationSession=NotificationModel();notificationNavigation=NotificationNavigation()
        try await prepare()
        return try result.get()
    }
    func retryRestoreNotifications() async {
        guard let owner=restoreStore,let notifications else {return}
        do {
            _ = try await owner.reconcileRestoredNotifications(service:notifications,now:now(),locale:displayLocale)
            restoreNotificationError=nil
        } catch {restoreNotificationError=error}
    }
    func captureForBackup() async throws -> [StoredSnapshot] {
        guard let storage else {throw StorageError.closed}
        try await requireBackupReady()
        let records=try await storage.captureForBackup()
        try await requireBackupReady()
        return records
    }
    private func requireBackupReady() async throws {
        let learningPending=await learningEngine?.hasPendingSave ?? false
        let planPending=await planning?.hasPendingSave ?? false
        guard !restoring,!learningPending,!planPending,
              !diarySession.busy,!diarySession.pendingSave,diarySession.error == nil,
              diarySession.editor == nil || diarySession.draftStored,
              !travelSession.busy,!travelSession.pendingPlanSave,!travelSession.hasPendingCatalog,travelSession.error == nil,
              travelSession.editor == nil || travelSession.draftStored,
              !quizSession.busy,!quizSession.pendingCompletion,quizSession.pendingLanguage == nil,quizSession.error == nil,
              !notificationSession.refreshing,!notificationSession.saving,!notificationSession.hasPendingSave,notificationSession.saveError == nil else {throw BackupCaptureError.unsavedChanges}
    }

    #if DEBUG
    var testImportPhoto: Data? {
        let env = ProcessInfo.processInfo.environment
        guard UUID(uuidString: env["KST_UI_TEST_STORAGE_ID"] ?? "") != nil else { return nil }
        if let path = env["KST_UI_TEST_IMPORT_PHOTO_PATH"] { return try? Data(contentsOf: URL(fileURLWithPath: path)) }
        return env["KST_UI_TEST_PHOTO"].flatMap { Data(base64Encoded: $0) }
    }
    #endif

    func prepareDiaryPhoto(_ data:Data,editor:DiaryEditor) async throws -> PreparedMedia {
        guard let media,let pending=editor.pendingMedia,let source=CGImageSourceCreateWithData(data as CFData,nil),
              let rawType=CGImageSourceGetType(source),let type=UTType(rawType as String),type.conforms(to:.image),
              CGImageSourceCreateImageAtIndex(source,0,nil) != nil else {throw MediaError.sourceUnavailable}
        let file=FileManager.default.temporaryDirectory.appendingPathComponent("diary-import-"+UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:file)}
        try data.write(to:file,options:.atomic)
        let request=MediaPreparationRequest(tripID:editor.record.tripID,draftID:editor.id,revision:editor.revision,token:pending.token,mediaType:type.preferredMIMEType ?? "image/unknown")
        return try await media.prepare(source:file,request:request)
    }

    func preparePlanPhoto(_ data:Data,plan:VisitPlan,revision:Int64) async throws -> PreparedMedia {
        guard let restoreStore,let source=CGImageSourceCreateWithData(data as CFData,nil),
              let raw=CGImageSourceGetType(source),let type=UTType(raw as String),type.conforms(to:.image),
              CGImageSourceCreateImageAtIndex(source,0,nil) != nil else {throw MediaError.sourceUnavailable}
        let file=FileManager.default.temporaryDirectory.appendingPathComponent("plan-import-"+UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:file)}
        try data.write(to:file,options:.atomic)
        return try await restoreStore.client().preparePlanPhoto(source:file,request:MediaPreparationRequest(tripID:plan.tripID,draftID:plan.id,revision:revision,token:UUID(),mediaType:type.preferredMIMEType ?? "image/unknown"))
    }
    func cleanPlanPhotos() async throws {try await restoreStore?.client().removeUnreferencedPlanPhotos()}
    func unavailableLearningCount(locale:String,available:[LearningCard]) throws -> Int {
        let pack=try loadedContent()
        return Set(pack.manifest.signs.map(\.id)).subtracting(available.map(\.signID)).count
    }

    func learningCards(locale: String) throws -> [LearningCard] {
        let url = try contentManifestURL()
        if contentIsImmutableBundle,let cached=bundledCardsCache[locale] {return cached}
        let pack = try loadedContent()
        switch try LearningSessionBuilder(manifest: pack.manifest, locale: locale, assets: pack.assetDigests, allowTestFixtures: usesTestContent).start() {
        case .ready(let cards):
            let available=cards.filter { card in
                let file = url.deletingLastPathComponent().appendingPathComponent(card.photoPath)
                guard let image = UIImage(contentsOfFile: file.path) else { return false }
                return image.cgImage != nil && image.size.width > 0 && image.size.height > 0
            }
            if contentIsImmutableBundle {bundledCardsCache[locale]=available}
            return available
        case .unavailable: return []
        }
    }

    func photoCredits(signID: String) -> ContentCredits? {
        guard let url=try? contentManifestURL().deletingLastPathComponent().appendingPathComponent("attribution.json"),
              let data=try? Data(contentsOf:url),let credits=try? ContentCredits.decode(data) else {return nil}
        return credits.first {$0.signID == signID}
    }

    func photoURL(for card: LearningCard) throws -> URL {
        guard ContentManifest.safeAssetPath(card.photoPath) else { throw ContentError.invalidManifest }
        return try contentManifestURL().deletingLastPathComponent().appendingPathComponent(card.photoPath)
    }

    func photoImage(for card: LearningCard) -> UIImage? {
        guard let url = try? photoURL(for: card) else { return nil }
        // Mutable imports must be read afresh; only signed app-bundle assets are cached.
        guard contentIsImmutableBundle else { return UIImage(contentsOfFile: url.path) }
        if let image = bundledImages.object(forKey: url as NSURL) { return image }
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        let decoded = image.preparingForDisplay() ?? image
        let cost = decoded.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
        bundledImages.setObject(decoded, forKey: url as NSURL, cost: cost)
        return decoded
    }

    func pronunciationURL(signID: String) throws -> URL? {
        if contentIsImmutableBundle, let cached = bundledAudio[signID] { return cached }
        let result = try validatedPronunciationURL(signID: signID)
        if contentIsImmutableBundle, let result { bundledAudio[signID] = result }
        return result
    }

    private func validatedPronunciationURL(signID: String) throws -> URL? {
        let manifestURL = try contentManifestURL()
        let manifest = try JSONDecoder().decode(ContentManifest.self, from: Data(contentsOf: manifestURL))
        try manifest.validate(allowTestFixtures: usesTestContent)
        #if DEBUG
        if previewsCandidateContent {
            return try ContentPackLoader.candidatePronunciationURL(manifest: manifest, root: manifestURL.deletingLastPathComponent(), signID: signID)
        }
        #endif
        guard let audio = manifest.signs.first(where: { $0.id == signID })?.pronunciation else { return nil }
        let root = manifestURL.deletingLastPathComponent()
        guard let digest = try? ContentPackLoader.assetDigest(path: audio.path, root: root),
              try manifest.pronunciation(signID: signID, assets: [audio.path: digest], allowTestFixtures: usesTestContent) != nil else { return nil }
        return root.appendingPathComponent(audio.path)
    }

    func selectableLearningLocales() throws -> Set<String> {
        if usesTestContent { return Set(ContentLocale.targets) }
        guard let url = Bundle.main.url(forResource: "locale-registry", withExtension: "json") else { throw ContentError.invalidManifest }
        struct Registry: Decodable {
            struct Target: Decodable { let id: String; let uiState: String; let selectable: Bool }
            let targets: [Target]
        }
        let registry = try JSONDecoder().decode(Registry.self, from: Data(contentsOf: url))
        return Set(registry.targets.filter { $0.selectable && $0.uiState == "reviewed" && ContentLocale.targets.contains($0.id) }.map(\.id))
    }

    func quizCandidates(learnedOnly: Bool) async throws -> QuizCandidates {
        let pack = try loadedContent()
        let studied = try await studiedSigns?.studiedSignIDs(learningID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!) ?? []
        let usablePaths = Set(try learningCards(locale: displayLocale).map(\.photoPath))
        let assets = pack.assetDigests.filter { usablePaths.contains($0.key) }
        return try QuizCandidates(manifest: pack.manifest, locale: displayLocale, assets: assets,
            studiedIDs: studied, learnedOnly: learnedOnly, allowTestFixtures: usesTestContent)
    }

    func now() throws -> Instant {
        #if DEBUG
        let env=ProcessInfo.processInfo.environment
        if UUID(uuidString:env["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,
           let value=env["KST_UI_TEST_NOW"],let seconds=Double(value) {return try Instant(Date(timeIntervalSince1970:seconds))}
        #endif
        return try clock()
    }
    func planningKinds() throws -> [ContentManifest.Kind] {
        let pack=try loadedContent()
        return try pack.manifest.planningKinds(allowTestFixtures:usesTestContent).filter {$0.label(locale:displayLocale) != nil}
    }
    func planSource(signID:String) throws -> LearningPlanSource {
        let pack=try loadedContent()
        guard let sign=pack.manifest.signs.first(where:{$0.id == signID && $0.reviewed}),
              try pack.manifest.planningKinds(allowTestFixtures:usesTestContent).contains(where:{$0.id == sign.kindID}) else {throw ContentError.invalidManifest}
        return LearningPlanSource(signID:sign.id,kindID:sign.kindID)
    }
    private func loadedContent() throws -> LoadedContentPack {
        // Installed bundle bytes cannot change during this process. Mutable imports remain revalidated.
        if contentIsImmutableBundle,let cached=bundledPackCache {return cached}
        let pack:LoadedContentPack
        #if DEBUG
        if previewsCandidateContent {pack=try ContentPackLoader.loadCandidatePreview(manifestURL:contentManifestURL())}
        else {pack=try ContentPackLoader.load(manifestURL:contentManifestURL(),allowTestFixtures:usesTestContent)}
        #else
        pack=try ContentPackLoader.load(manifestURL:contentManifestURL(),allowTestFixtures:usesTestContent)
        #endif
        if contentIsImmutableBundle {bundledPackCache=pack}
        return pack
    }

    private func contentManifestURL() throws -> URL {
        if let testContentRoot { return testContentRoot.appendingPathComponent("manifest.json") }
        guard let url = Bundle.main.url(forResource: "manifest", withExtension: "json") else { throw ContentError.invalidManifest }
        return url
    }

    private static func dataDirectory() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent(Bundle.main.bundleIdentifier?.hasSuffix(".contentreview") == true ? "CandidateReview" : "KoreanSignsTravel")
    }
}
