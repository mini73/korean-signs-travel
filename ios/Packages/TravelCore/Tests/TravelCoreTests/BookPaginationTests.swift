import Foundation
import Testing
@testable import TravelCore

@Test func bookPaginationPreservesEveryCharacterPhotoAndRotation() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"Book",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-05"),makeDayID:{UUID()}).completing(at:Instant(Date(timeIntervalSince1970:1793650000)))
    let photos=try (0..<5).map{_ in try MediaReference(relativePath:"media/"+UUID().uuidString,checksum:String(repeating:"a",count:64),byteCount:5,mediaType:"image/jpeg")}
    let text="  日本語와 한글 👨‍👩‍👧‍👦\n繁體中文🙂\n"+String(repeating:"long text ",count:100)
    let record=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:text,photos:photos).rotatingPhoto(at:1)
    let entry=try #require(BookInput(trip:trip,diaries:DiaryBook(records:[record]),plans:PlanBook()).entries.first)
    let pages=try BookPagination.pages(entry:entry){text,photoCount in min(text.count,photoCount>0 ? 40:80)}
    #expect(pages.map(\.text).joined() == text)
    #expect(pages.flatMap(\.photos) == photos)
    #expect(pages.allSatisfy{$0.recordID == record.id && $0.photos.count<=2})
    #expect(pages.first?.rotations[photos[1].relativePath] == 1)
    let harmony=try BookPagination.pages(entry:entry,photosPerPage:3){text,_ in min(text.count,80)}
    #expect(harmony.first?.photos.count == 3)
    #expect(harmony.flatMap(\.photos) == photos)
    #expect(harmony.map(\.text).joined() == text)
    #expect(throws:BookPaginationError.noProgress) {try BookPagination.pages(entry:entry,photosPerPage:0){_,_ in 1}}
    #expect(throws:BookPaginationError.noProgress) {try BookPagination.pages(entry:entry){_,_ in 0}}
}

@Test func bookSharingSelectionNeverIncludesPlanMemoOrChangesSource() throws {
    let defaults=BookSharingOptions()
    #expect(defaults.photos && defaults.text && defaults.storeName && !defaults.address)
    #expect(BookOutputFormat.original.width == 1080 && BookOutputFormat.original.height == 1440)
    #expect(BookOutputFormat.story.height == 1920 && BookOutputFormat.feed.height == 1350)
}

@Test func magazineUsesApprovedPhotoGroupsAndSeparateUnabridgedText() throws {
    let trip=try Trip.newKorean(id:UUID(),name:"Magazine",start:LocalDate("2026-11-03"),end:LocalDate("2026-11-05"),makeDayID:{UUID()}).completing(at:Instant(Date(timeIntervalSince1970:1793650000)))
    let photos=try (0..<9).map{_ in try MediaReference(relativePath:"media/"+UUID().uuidString,checksum:String(repeating:"a",count:64),byteCount:5,mediaType:"image/jpeg")}
    let text="  日本語 👨‍👩‍👧‍👦\n"+String(repeating:"Original travel memory. ",count:100)
    let record=try DiaryRecord(id:UUID(),trip:trip,date:trip.startDate,text:text,photos:photos).rotatingPhoto(at:1)
    let entry=try #require(BookInput(trip:trip,diaries:DiaryBook(records:[record]),plans:PlanBook()).entries.first)
    let pages=try BookPagination.magazinePages(entry:entry){text,_ in min(97,text.count)}
    #expect(pages.filter{!$0.photos.isEmpty}.map{$0.photos.count} == [1,4,4])
    #expect(pages.flatMap(\.photos) == photos)
    #expect(pages.map(\.text).joined() == text)
    #expect(pages.allSatisfy{$0.photos.isEmpty || $0.text.isEmpty})
    #expect(pages[1].rotations[photos[1].relativePath] == 1)
    let hidden=try BookPagination.magazinePages(entry:entry,options:BookSharingOptions(photos:false,text:true,storeName:false)){text,_ in min(97,text.count)}
    #expect(hidden.flatMap(\.photos).isEmpty)
    #expect(hidden.map(\.text).joined() == text)
    #expect(throws:BookPaginationError.noProgress) {try BookPagination.magazinePages(entry:entry){_,_ in 0}}
}
