import Foundation
import UIKit
import Observation
import TravelCore
#if DEBUG
import CryptoKit
import ImageIO
#endif

@MainActor @Observable
final class BookModel {
    var trips:[Trip]=[]
    var ready=false
    var input:BookInput?
    var pages:[BookRecordPage]=[]
    var index=0
    var revision=0
    var format:BookOutputFormat = .original
    var options=BookSharingOptions()
    var image:UIImage?
    var busy=false
    var error:String?
    var urls:[URL]=[]
    var exportVerified=""
    var digest=""
    var previewDigest=""
    var exportEvidence=""
    private var testFailed=false
    var total:Int {pages.isEmpty ? 0:pages.count+1}
    var current:BookRecordPage? {index>0 && pages.indices.contains(index-1) ? pages[index-1]:nil}
    func prepare(_ root:AppCompositionRoot) async {
        do {guard let repository=root.trips else {throw StorageError.closed};trips=try await repository.load(id:TravelModel.catalogID)?.checkpoint.trips.filter{$0.completedAt != nil} ?? [];ready=true;error=nil}
        catch {self.error="book.loadError"}
    }
    func open(_ id:UUID,root:AppCompositionRoot) async {
        guard !Task.isCancelled,!busy else {return};busy=true;image=nil;defer {busy=false}
        do {
            let latest=try await root.bookInput(tripID:id),next=try BookRenderer.paginate(latest,format:format,options:options,locale:root.displayLocale)
            try Task.checkCancellation();input=latest;pages=next;index=0;revision+=1;image=nil;urls=[];exportVerified="";error=nil
            #if DEBUG
            if UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil {digest=try await root.journeyRecordDigest()}
            #endif
        } catch is CancellationError {} catch is BookRenderError {self.error="book.renderError"}
        catch is BookPaginationError {self.error="book.renderError"} catch {self.error="book.loadError"}
    }
    func move(_ step:Int) {guard !busy,total>0 else {return};index=min(total-1,max(0,index+step))}
    func render(_ root:AppCompositionRoot) async {
        image=nil;previewDigest=""
        guard let input,total>0,let media=root.media else {image=nil;return}
        do {let data=try await BookRenderer.png(trip:input.trip,page:current,format:format,media:media,locale:root.displayLocale,index:index,total:total);try Task.checkCancellation();image=UIImage(data:data)
            #if DEBUG
            if UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil {previewDigest=SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()}
            #endif
        }
        catch is CancellationError {} catch {image=nil;self.error="book.renderError"}
    }
    func export(_ root:AppCompositionRoot) async -> Bool {
        guard !busy,let id=input?.trip.id,let media=root.media,let files=root.bookFiles else {return false}
        busy=true;urls=[];exportVerified="";exportEvidence="";defer {busy=false}
        do {
            let latest=try await root.bookInput(tripID:id),format=self.format
            let next=try BookRenderer.paginate(latest,format:format,options:options,locale:root.displayLocale)
            guard !next.isEmpty else {throw BookRenderError.invalidOutput}
            let generated=try await files.write(pageCount:next.count+1) {number in
                try await self.exportPage(number,trip:latest.trip,page:number == 0 ? nil:next[number-1],format:format,media:media,locale:root.displayLocale,total:next.count+1)
            }
            #if DEBUG
            if UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil {
                digest=try await root.journeyRecordDigest()
                let manifest:[String:Any]=["tripID":id.uuidString,"width":format.width,"height":format.height,"files":generated.map(\.path),"pages":next.map{["recordID":$0.recordID.uuidString,"date":$0.date.description,"text":$0.text,"store":$0.storeName,"address":$0.address,"deleted":$0.deleted,"photos":$0.photos.map(\.relativePath)] as [String:Any]}]
                // Read the written files inside the app sandbox; the physical UI runner cannot.
                let checks = try generated.map { url -> [String:Any] in
                    let data = try Data(contentsOf:url)
                    guard let source=CGImageSourceCreateWithData(data as CFData,nil),
                          CGImageSourceCreateImageAtIndex(source,0,nil) != nil,
                          let properties=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
                          let width=properties[kCGImagePropertyPixelWidth] as? Int,
                          let height=properties[kCGImagePropertyPixelHeight] as? Int else {throw BookRenderError.invalidOutput}
                    return ["sha256":SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined(),
                            "width":width,"height":height]
                }
                exportEvidence=String(decoding:try JSONSerialization.data(withJSONObject:["manifest":manifest,"checks":checks],options:.sortedKeys),as:UTF8.self)
                try JSONSerialization.data(withJSONObject:manifest,options:.sortedKeys).write(to:generated[0].deletingLastPathComponent().appendingPathComponent("test-manifest.json"))
            }
            #endif
            input=latest;pages=next;index=min(index,next.count);revision+=1;urls=generated;error=nil
            exportVerified="\(generated.count) PNG · \(format.width)×\(format.height)"
            return true
        } catch {
            self.error=error is CancellationError ? "book.cancelled":"book.exportError"
            return false
        }
    }
    private func exportPage(_ number:Int,trip:Trip,page:BookRecordPage?,format:BookOutputFormat,media:any MediaFiles,locale:String,total:Int) async throws -> Data {
        #if DEBUG
        if UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil {
            if ProcessInfo.processInfo.environment["KST_UI_TEST_BOOK_DELAY"] == "1" {try await Task.sleep(for:.seconds(1))}
            if ProcessInfo.processInfo.environment["KST_UI_TEST_BOOK_FAIL"] == "1",number == 1,!testFailed {testFailed=true;throw BookRenderError.invalidOutput}
        }
        #endif
        return try await BookRenderer.png(trip:trip,page:page,format:format,media:media,locale:locale,index:number,total:total)
    }
    func sharingSummary(locale:String)->String {
        let photos=pages.reduce(0){$0+$1.photos.count},text=pages.filter{!$0.text.isEmpty}.count,stores=pages.filter{!$0.storeName.isEmpty}.count,addresses=pages.filter{!$0.address.isEmpty}.count
        return String.localizedStringWithFormat(BookRenderer.localized("book.summary %lld %lld %lld %lld %lld",locale:locale),Int64(urls.count),Int64(photos),Int64(text),Int64(stores),Int64(addresses))
    }
}
