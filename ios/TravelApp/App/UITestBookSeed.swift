#if DEBUG
import Foundation
import TravelCore
import ImageIO
import UniformTypeIdentifiers

func seedBookTest(storage:any SnapshotStore,media:any MediaFiles,directory:URL) async throws {
    let diaryRepo=DiaryRepository(storage:storage,id:UUID(uuidString:"00000000-0000-0000-0000-000000000005")!)
    guard try await diaryRepo.load() == nil,
          let trip=try await TripCatalogRepository(travel:TravelRepository(storage:storage)).load(id:UUID(uuidString:"00000000-0000-0000-0000-000000000003")!)?.checkpoint.trips.first else {return}
    let planRepo=PlanningRepository(storage:storage,id:UUID(uuidString:"00000000-0000-0000-0000-000000000004")!)
    guard let plans=try await planRepo.load(),plans.checkpoint.plans.count>=2 else {throw StorageError.invalidRequest}
    let environment=ProcessInfo.processInfo.environment
    let bytes:Data
    if let path=environment["KST_UI_TEST_IMPORT_PHOTO_PATH"] {bytes=try Data(contentsOf:URL(fileURLWithPath:path))}
    else if let raw=environment["KST_UI_TEST_PHOTO"],let decoded=Data(base64Encoded:raw) {bytes=decoded}
    else {throw StorageError.invalidRequest}
    guard let source=CGImageSourceCreateWithData(bytes as CFData,nil),let identifier=CGImageSourceGetType(source),
          let type=UTType(identifier as String),let mime=type.preferredMIMEType else {throw StorageError.invalidRequest}
    let file=directory.appendingPathComponent("book-fixture."+(type.preferredFilenameExtension ?? "image"));try bytes.write(to:file)
    var photos:[MediaReference]=[]
    let count=Int(environment["KST_UI_TEST_BOOK_PHOTO_COUNT"] ?? "3") ?? 3
    guard (0...100).contains(count) else {throw StorageError.invalidRequest}
    for _ in 0..<count {photos.append(try await media.prepare(source:file,request:MediaPreparationRequest(tripID:trip.id,draftID:UUID(),revision:0,token:UUID(),mediaType:mime)).reference)}
    let text=environment["KST_UI_TEST_BOOK_TEXT"] ?? "Day record 日本語 中文 繁體 한국어 🙂\n"+String(repeating:"A saved travel memory. ",count:30)
    var day=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:text,photos:photos)
    if !photos.isEmpty {day=try day.rotatingPhoto(at:0)}
    let live=plans.checkpoint.plans[0],deleted=plans.checkpoint.plans[1]
    let records=try [day,DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,plan:live,text:"Live record"),DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,plan:deleted,text:"Deleted record")]
    _ = try await diaryRepo.commit(DiaryBook(records:records,deletedPlans:[DeletedPlanSource(plan:deleted,kindLabel:"Synthetic",locale:"en")]),revision:0,operationID:UUID())
    _ = try await planRepo.commit(book:PlanBook(plans:plans.checkpoint.plans.filter{$0.id != deleted.id}),revision:plans.revision,operationID:UUID(),draft:nil)
}
#endif
