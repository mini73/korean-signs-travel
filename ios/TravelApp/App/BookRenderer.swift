import UIKit
import CoreText
import ImageIO
import TravelCore
import TravelInfrastructure

enum BookRenderError:Error {case cannotFit,invalidImage,invalidOutput}

@MainActor
enum BookRenderer {
    static func localized(_ key:String,locale:String)->String {
        let bundle=Bundle.main.path(forResource:locale,ofType:"lproj").flatMap(Bundle.init(path:)) ?? .main
        let fallback=Bundle.main.path(forResource:"en",ofType:"lproj").flatMap(Bundle.init(path:))?.localizedString(forKey:key,value:nil,table:nil)
        return bundle.localizedString(forKey:key,value:fallback,table:nil)
    }
    static func heading(_ page:BookRecordPage,locale:String="en")->String {
        [TravelDateDisplay.date(page.date, locale: locale),title(page,locale:locale),metadata(page,locale:locale)].filter{!$0.isEmpty}.joined(separator:"\n")
    }
    private static func title(_ page:BookRecordPage,locale:String)->String {
        page.isDay ? localized("book.day",locale:locale):page.storeName.isEmpty ? localized("book.visit",locale:locale):page.storeName
    }
    private static func metadata(_ page:BookRecordPage,locale:String)->String {
        var parts:[String]=[]
        if !page.isDay && !page.storeName.isEmpty {parts.append(localized("book.visit",locale:locale))}
        if page.deleted {parts.append(localized("book.deleted",locale:locale))}
        if page.orderUnknown {parts.append(localized("book.unknownOrder",locale:locale))}
        if !page.address.isEmpty {parts.append(page.address)}
        return parts.joined(separator:" · ")
    }
    private static func color(_ hex:UInt32)->UIColor {
        UIColor(red:CGFloat((hex>>16)&255)/255,green:CGFloat((hex>>8)&255)/255,blue:CGFloat(hex&255)/255,alpha:1)
    }
    private static func attrs(_ size:CGFloat,line:CGFloat?=nil,serif:Bool=false,italic:Bool=false,ink:UInt32=0x302d26)->[NSAttributedString.Key:Any] {
        let paragraph=NSMutableParagraphStyle()
        if let line {paragraph.minimumLineHeight=line;paragraph.maximumLineHeight=line}
        return [.font:serif ? UIFont(name:italic ? "Georgia-Italic":"Georgia",size:size) ?? UIFont.systemFont(ofSize:size):UIFont.systemFont(ofSize:size),.foregroundColor:color(ink),.paragraphStyle:paragraph]
    }
    private static func height(_ text:String,width:CGFloat,attributes:[NSAttributedString.Key:Any])->CGFloat {
        guard !text.isEmpty else {return 0}
        return ceil((text as NSString).boundingRect(with:CGSize(width:width,height:.greatestFiniteMagnitude),options:[.usesLineFragmentOrigin,.usesFontLeading],attributes:attributes,context:nil).height)
    }
    private static func header(_ page:BookRecordPage,format:BookOutputFormat,locale:String)->CGFloat {
        let feed=format == .feed
        let headingHeight=height(title(page,locale:locale),width:feed ? 960:952,attributes:attrs(feed ? 72:54,line:feed ? 86:64,serif:true))
        let metaHeight=height(metadata(page,locale:locale),width:feed ? 960:952,attributes:attrs(feed ? 28:30,line:36))
        return (feed ? 160:210)+headingHeight+metaHeight
    }
    private static func photoHeight(_ page:BookRecordPage,format:BookOutputFormat,locale:String)->CGFloat {
        page.photos.isEmpty ? 0:min(format == .original ? 650:CGFloat(format.height)*0.52,CGFloat(format.height)-header(page,format:format,locale:locale)-250)
    }
    private static func bodyRect(_ page:BookRecordPage,format:BookOutputFormat,locale:String,photos:Int?=nil)throws->CGRect {
        let top=header(page,format:format,locale:locale),feed=format == .feed
        let count=photos ?? page.photos.count
        let photoH=count>0 ? min(format == .original ? 650:CGFloat(format.height)*0.52,CGFloat(format.height)-top-250):0
        guard top <= (feed ? 700:CGFloat(format.height)-350),photoH>=0 else {throw BookRenderError.cannotFit}
        let y=top+(count>0 ? photoH+28:feed ? 0:8)
        let rect=CGRect(x:feed ? 60:64,y:y,width:feed ? 960:952,height:CGFloat(format.height)-100-y)
        guard rect.height>=62 else {throw BookRenderError.cannotFit};return rect
    }
    static func fitting(_ text:String,in rect:CGRect,line:CGFloat=58)->Int {
        let attributed=NSAttributedString(string:text,attributes:attrs(42,line:line))
        let setter=CTFramesetterCreateWithAttributedString(attributed)
        let frame=CTFramesetterCreateFrame(setter,CFRange(location:0,length:0),CGPath(rect:CGRect(origin:.zero,size:rect.size),transform:nil),nil)
        let length=CTFrameGetVisibleStringRange(frame).length
        var count=0,units=0
        for character in text {let next=String(character).utf16.count;guard units+next<=length else {break};units+=next;count+=1}
        return count
    }
    static func paginate(_ input:BookInput,format:BookOutputFormat,options:BookSharingOptions,locale:String="en")throws->[BookRecordPage] {
        try input.entries.flatMap {entry in
            let meta=try BookPagination.pages(entry:entry,options:BookSharingOptions(photos:false,text:false,storeName:options.storeName,address:options.address)){_,_ in 0}[0]
            if format == .feed {return try BookPagination.magazinePages(entry:entry,options:options){text,_ in fitting(text,in:try bodyRect(meta,format:format,locale:locale,photos:0),line:62)}}
            return try BookPagination.pages(entry:entry,options:options,photosPerPage:format == .original ? 3:4){text,count in fitting(text,in:try bodyRect(meta,format:format,locale:locale,photos:count))}
        }
    }
    static func png(trip:Trip,page:BookRecordPage?,format:BookOutputFormat,media:any MediaFiles,locale:String="en",index:Int=0,total:Int=1) async throws -> Data {
        try Task.checkCancellation()
        var images:[UIImage]=[]
        if let page {for photo in page.photos {
            let bytes=try await media.read(photo);try Task.checkCancellation()
            guard let source=CGImageSourceCreateWithData(bytes as CFData,nil),let cg=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:1080,kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary) else {throw BookRenderError.invalidImage}
            images.append(UIImage(cgImage:cg,scale:1,orientation:[UIImage.Orientation.up,.right,.down,.left][page.rotations[photo.relativePath] ?? 0]))
        }}
        let size=CGSize(width:format.width,height:format.height),feed=format == .feed
        let settings=UIGraphicsImageRendererFormat();settings.scale=1;settings.opaque=true
        let body=try page.map{try bodyRect($0,format:format,locale:locale)}
        if let page,let body,!page.text.isEmpty,fitting(page.text,in:body,line:feed ? 62:58) != page.text.count {throw BookRenderError.cannotFit}
        let coverAttrs=attrs(feed ? 152:72,line:feed ? 166:90,serif:true,italic:feed,ink:feed ? 0x192d30:0x243e36)
        let coverH=height(trip.name,width:feed ? 960:860,attributes:coverAttrs)
        if page == nil,coverH>(feed ? 980:size.height-340) {throw BookRenderError.cannotFit}
        let titleText=page.map{title($0,locale:locale)} ?? "",metaText=page.map{metadata($0,locale:locale)} ?? ""
        let photoFooter:CGFloat=94+height(titleText,width:960,attributes:attrs(64,line:76,serif:true))+height(metaText,width:960,attributes:attrs(28,line:36))
        if feed,!images.isEmpty,photoFooter>500 {throw BookRenderError.cannotFit}
        return try autoreleasepool {
            let image=UIGraphicsImageRenderer(size:size,format:settings).image {context in
                color(feed ? (images.isEmpty ? 0xfaf9f5:0x182323):format == .original ? 0xf8f6ef:0xf7f4ec).setFill();context.fill(CGRect(origin:.zero,size:size))
                @MainActor func draw(_ text:String,x:CGFloat,y:CGFloat,width:CGFloat,attributes:[NSAttributedString.Key:Any]) {
                    (text as NSString).draw(with:CGRect(x:x,y:y,width:width,height:height(text,width:width,attributes:attributes)+4),options:[.usesLineFragmentOrigin,.usesFontLeading],attributes:attributes,context:nil)
                }
                if format == .original {color(0x607a6c).withAlphaComponent(0.25).setFill();context.fill(CGRect(x:64,y:40,width:952,height:2))}
                if page == nil {
                    if format == .original {drawLandscape(size:size)}
                    draw(trip.name,x:feed ? 60:110,y:feed ? 125:max(200,(size.height-coverH)/2-70),width:feed ? 960:860,attributes:coverAttrs)
                    if feed {color(0x192d30).setFill();context.fill(CGRect(x:60,y:1120,width:960,height:2))}
                    draw(TravelDateDisplay.date(trip.startDate, locale: locale)+" — "+TravelDateDisplay.date(trip.endDate, locale: locale),x:feed ? 60:110,y:feed ? 1165:format == .original ? size.height*0.63:size.height-260,width:feed ? 960:860,attributes:attrs(30,ink:0x192d30))
                    return
                }
                guard let page,let body else {return}
                let formatter=DateFormatter();formatter.calendar=Calendar(identifier:.gregorian);formatter.locale=Locale(identifier:"en_US_POSIX");formatter.timeZone=TimeZone(secondsFromGMT:0);formatter.dateFormat="yyyy-MM-dd"
                let day=Int(((formatter.date(from:page.date.description)?.timeIntervalSince1970 ?? 0)-(formatter.date(from:trip.startDate.description)?.timeIntervalSince1970 ?? 0))/86400)+1
                let date=TravelDateDisplay.date(page.date, locale: locale),dayLabel=String(format:"DAY %02d",day)
                if feed {
                    if images.isEmpty {
                        draw(date+"  /  "+dayLabel,x:60,y:50,width:960,attributes:attrs(28,ink:0x34494a))
                        draw(titleText,x:60,y:112,width:960,attributes:attrs(72,line:86,serif:true,ink:0x192d30))
                        draw(metaText,x:60,y:124+height(titleText,width:960,attributes:attrs(72,line:86,serif:true)),width:960,attributes:attrs(28,line:36))
                    } else {
                        let area=CGRect(x:0,y:0,width:1080,height:1350-photoFooter)
                        for (photo,box) in zip(images,photoBoxes(images,in:area)) {contain(photo,in:box)}
                        draw(titleText,x:60,y:area.maxY+22,width:960,attributes:attrs(64,line:76,serif:true,ink:0xfff9ed))
                        draw(metaText,x:60,y:area.maxY+28+height(titleText,width:960,attributes:attrs(64,line:76,serif:true)),width:960,attributes:attrs(28,line:36,ink:0xfff9ed))
                        draw(date+"  ·  "+dayLabel,x:60,y:1300,width:850,attributes:attrs(26,ink:0xe1ded4))
                    }
                } else {
                    draw(dayLabel,x:64,y:78,width:500,attributes:attrs(31,ink:0x626136))
                    let dateAttrs=attrs(30),dateWidth=(date as NSString).size(withAttributes:dateAttrs).width
                    draw(date,x:1016-dateWidth,y:78,width:dateWidth+1,attributes:dateAttrs)
                    draw(titleText,x:64,y:142,width:952,attributes:attrs(54,line:64,serif:format == .original))
                    draw(metaText,x:64,y:152+height(titleText,width:952,attributes:attrs(54,line:64,serif:true)),width:952,attributes:attrs(30,line:36,ink:0x5b584b))
                    let top=header(page,format:format,locale:locale),ph=photoHeight(page,format:format,locale:locale)
                    let x:CGFloat=format == .original ? 72:0,w:CGFloat=format == .original ? 936:1080,gap:CGFloat=format == .original ? 24:8
                    var boxes:[CGRect]=[]
                    switch images.count {
                    case 1:boxes=[CGRect(x:x,y:top,width:w,height:ph)]
                    case 2:boxes=[CGRect(x:x,y:top,width:w,height:(ph-gap)/2),CGRect(x:x,y:top+(ph+gap)/2,width:w,height:(ph-gap)/2)]
                    case 3:boxes=[CGRect(x:x,y:top,width:w*0.58,height:ph),CGRect(x:x+w*0.58+gap,y:top,width:w*0.42-gap,height:(ph-gap)/2),CGRect(x:x+w*0.58+gap,y:top+(ph+gap)/2,width:w*0.42-gap,height:(ph-gap)/2)]
                    default:boxes=images.indices.map{CGRect(x:x+CGFloat($0%2)*(w+gap)/2,y:top+CGFloat($0/2)*(ph+gap)/2,width:(w-gap)/2,height:(ph-gap)/2)}
                    }
                    for (photo,box) in zip(images,boxes) {color(format == .original ? 0xfffaf0:0xe9e6df).setFill();context.fill(box);contain(photo,in:format == .original ? box.insetBy(dx:12,dy:12):box)}
                }
                if !page.text.isEmpty {
                    let setter=CTFramesetterCreateWithAttributedString(NSAttributedString(string:page.text,attributes:attrs(42,line:feed ? 62:58,ink:feed ? 0x202c2d:0x302d26)))
                    context.cgContext.saveGState();context.cgContext.translateBy(x:0,y:size.height);context.cgContext.scaleBy(x:1,y:-1)
                    CTFrameDraw(CTFramesetterCreateFrame(setter,CFRange(location:0,length:0),CGPath(rect:CGRect(x:body.minX,y:size.height-body.maxY,width:body.width,height:body.height),transform:nil),nil),context.cgContext);context.cgContext.restoreGState()
                }
                let footer="\(index+1) / \(total)",a=attrs(feed ? 26:27,ink:feed && !images.isEmpty ? 0xe1ded4:0x625e52)
                draw(footer,x:(feed ? 1020:1016)-(footer as NSString).size(withAttributes:a).width,y:size.height-55,width:220,attributes:a)
            }
            guard let png=image.pngData(),let source=CGImageSourceCreateWithData(png as CFData,nil),let props=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],props[kCGImagePropertyPixelWidth] as? Int == format.width,props[kCGImagePropertyPixelHeight] as? Int == format.height else {throw BookRenderError.invalidOutput};return png
        }
    }
    private static func contain(_ image:UIImage,in box:CGRect) {
        let scale=min(box.width/image.size.width,box.height/image.size.height)
        image.draw(in:CGRect(x:box.midX-image.size.width*scale/2,y:box.midY-image.size.height*scale/2,width:image.size.width*scale,height:image.size.height*scale))
    }
    private static func drawLandscape(size:CGSize) {
        for (hex,base,lift):(UInt32,CGFloat,CGFloat) in [(0x9eb1a4,0.76,100),(0x648579,0.86,120),(0x294c42,0.94,95)] {
            let y=size.height*base,path=UIBezierPath();path.move(to:CGPoint(x:0,y:y))
            path.addCurve(to:CGPoint(x:size.width,y:y-45),controlPoint1:CGPoint(x:size.width*0.32,y:y-lift),controlPoint2:CGPoint(x:size.width*0.62,y:y+lift))
            path.addLine(to:CGPoint(x:size.width,y:size.height));path.addLine(to:CGPoint(x:0,y:size.height));path.close();color(hex).setFill();path.fill()
        }
    }
    // Match the approved magazine's aspect-aware packing; every photo remains fully visible.
    private static func photoBoxes(_ images:[UIImage],in area:CGRect)->[CGRect] {
        guard !images.isEmpty else {return []}
        if images.count == 1 {return [area]}
        let gap:CGFloat=8,aspects=images.map{$0.size.width/$0.size.height}
        var columns=2
        if images.count == 2 {
            func covered(_ columns:Int)->CGFloat {
                let rows=2/columns,w=(area.width-gap*CGFloat(columns-1))/CGFloat(columns),h=(area.height-gap*CGFloat(rows-1))/CGFloat(rows)
                return aspects.reduce(0){$0+min(w,h*$1)*min(h,w/$1)}
            }
            if covered(1)>covered(2) {columns=1}
        }
        var rows:[[Int]]=[]
        for start in stride(from:0,to:images.count,by:columns) {rows.append(Array(start..<min(start+columns,images.count)))}
        let heights=rows.map{(area.width-gap*CGFloat($0.count-1))/$0.reduce(0){$0+aspects[$1]}}
        let total=heights.reduce(0,+)+gap*CGFloat(rows.count-1),scale=min(1,area.height/total)
        var y=area.midY-total*scale/2,result:[CGRect]=[]
        for (row,height) in zip(rows,heights) {
            var x=area.midX-area.width*scale/2
            for index in row {let w=height*aspects[index]*scale;result.append(CGRect(x:x,y:y,width:w,height:height*scale));x+=w+gap*scale}
            y+=(height+gap)*scale
        }
        return result
    }
}
