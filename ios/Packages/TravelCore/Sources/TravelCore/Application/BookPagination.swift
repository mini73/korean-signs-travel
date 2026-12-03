import Foundation

public enum BookOutputFormat:String,CaseIterable,Sendable {case original,story,feed
    public var width:Int {1080}
    public var height:Int {switch self {case .original:1440;case .story:1920;case .feed:1350}}
}
public struct BookSharingOptions:Sendable,Equatable {
    public var photos:Bool
    public var text:Bool
    public var storeName:Bool
    public var address:Bool
    public init(photos:Bool=true,text:Bool=true,storeName:Bool=true,address:Bool=false) {
        self.photos=photos;self.text=text;self.storeName=storeName;self.address=address
    }
}
public enum BookPaginationError:Error,Equatable {case noProgress}
public struct BookRecordPage:Sendable,Equatable {
    public let recordID:UUID
    public let date:LocalDate
    public let isDay:Bool
    public let deleted:Bool
    public let orderUnknown:Bool
    public let storeName:String
    public let address:String
    public let text:String
    public let photos:[MediaReference]
    public let rotations:[String:Int]
}
public enum BookPagination {
    // The renderer supplies how many complete Characters fit; Core never guesses font metrics.
    public static func pages(entry:BookInput.Entry,options:BookSharingOptions=BookSharingOptions(),photosPerPage:Int=2,fitting:(String,Int)throws->Int) throws -> [BookRecordPage] {
        guard (1...4).contains(photosPerPage) else {throw BookPaginationError.noProgress}
        var remaining=options.text ? entry.record.text:"",offset=0,result:[BookRecordPage]=[]
        let photos=options.photos ? entry.record.photos:[]
        var store="",address="",deleted=false,isDay=false
        switch entry.context {
        case .day:isDay=true
        case .visit(let plan):store=plan.input.storeName;address=plan.input.address
        case .deleted(let source):store=source.storeName;deleted=true
        case .unavailable:break
        }
        if !options.storeName {store=""};if !options.address {address=""}
        repeat {
            let end=min(offset+photosPerPage,photos.count),group=Array(photos[offset..<end])
            let count=remaining.isEmpty ? 0:try fitting(remaining,group.count)
            guard remaining.isEmpty || count>0 && count<=remaining.count else {throw BookPaginationError.noProgress}
            let cut=remaining.index(remaining.startIndex,offsetBy:count),text=String(remaining[..<cut])
            result.append(BookRecordPage(recordID:entry.record.id,date:entry.record.date,isDay:isDay,deleted:deleted,orderUnknown:entry.orderUnknown,storeName:store,address:address,text:text,photos:group,rotations:entry.record.rotations.filter{key,_ in group.contains{$0.relativePath == key}}))
            remaining=String(remaining[cut...]);offset=end
        } while !remaining.isEmpty || offset<photos.count
        return result
    }
    public static func magazinePages(entry:BookInput.Entry,options:BookSharingOptions=BookSharingOptions(),fitting:(String,Int)throws->Int) throws -> [BookRecordPage] {
        let metadata=try pages(entry:entry,options:BookSharingOptions(photos:false,text:false,storeName:options.storeName,address:options.address),fitting:fitting)[0]
        let photos=options.photos ? entry.record.photos:[]
        var result:[BookRecordPage]=[],offset=0
        while offset<photos.count {
            let left=photos.count-offset
            let count=offset == 0 && left>2 ? 1 : (left == 3 ? 2:min(4,left))
            let group=Array(photos[offset..<offset+count])
            result.append(BookRecordPage(recordID:metadata.recordID,date:metadata.date,isDay:metadata.isDay,deleted:metadata.deleted,orderUnknown:metadata.orderUnknown,storeName:metadata.storeName,address:metadata.address,text:"",photos:group,rotations:entry.record.rotations.filter{key,_ in group.contains{$0.relativePath == key}}))
            offset+=count
        }
        if options.text && !entry.record.text.isEmpty {
            result += try pages(entry:entry,options:BookSharingOptions(photos:false,text:true,storeName:options.storeName,address:options.address),fitting:fitting)
        }
        return result.isEmpty ? [metadata]:result
    }

}
