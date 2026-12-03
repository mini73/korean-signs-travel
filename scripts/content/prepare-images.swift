import Foundation
import Vision
import ImageIO
import UniformTypeIdentifiers

// Original files remain untouched. Full-frame derivatives and OCR are review evidence, not approval.
let input=URL(fileURLWithPath:CommandLine.arguments[1]), output=URL(fileURLWithPath:CommandLine.arguments[2])
try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
let files=try FileManager.default.contentsOfDirectory(at:input,includingPropertiesForKeys:nil).filter{["jpg","jpeg","png"].contains($0.pathExtension.lowercased())}.sorted{$0.lastPathComponent<$1.lastPathComponent}
for file in files {
    let id=file.deletingPathExtension().lastPathComponent
    let report=output.appendingPathComponent(id+".json")
    if FileManager.default.fileExists(atPath:report.path) {continue}
    do {
        guard let source=CGImageSourceCreateWithURL(file as CFURL,nil),let image=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:1800] as CFDictionary) else {throw CocoaError(.fileReadCorruptFile)}
        let dest=output.appendingPathComponent(id+".jpg")
        guard let encoder=CGImageDestinationCreateWithURL(dest as CFURL,UTType.jpeg.identifier as CFString,1,nil) else {throw CocoaError(.fileWriteUnknown)}
        CGImageDestinationAddImage(encoder,image,[kCGImageDestinationLossyCompressionQuality:0.88] as CFDictionary)
        guard CGImageDestinationFinalize(encoder) else {throw CocoaError(.fileWriteUnknown)}
        let request=VNRecognizeTextRequest();request.recognitionLevel = .accurate;request.recognitionLanguages=["ko-KR","en-US"];request.usesLanguageCorrection=false
        try VNImageRequestHandler(url:dest).perform([request])
        let rows=(request.results ?? []).compactMap { obs -> [String:Any]? in
            guard let c=obs.topCandidates(1).first else{return nil};let b=obs.boundingBox
            return ["text":c.string,"confidence":c.confidence,"box":["x":b.minX,"y":1-b.maxY,"width":b.width,"height":b.height]]
        }
        let result:[String:Any]=["id":id,"original":file.path,"derivative":dest.lastPathComponent,"width":image.width,"height":image.height,"ocrEngine":"Apple Vision accurate ko-KR/en-US; no language correction","observations":rows,"humanReviewed":false]
        try JSONSerialization.data(withJSONObject:result,options:[.prettyPrinted,.sortedKeys]).write(to:report,options:.atomic)
        print(id,rows.count)
    } catch {fputs("FAILED \(id): \(error)\n",stderr)}
}
