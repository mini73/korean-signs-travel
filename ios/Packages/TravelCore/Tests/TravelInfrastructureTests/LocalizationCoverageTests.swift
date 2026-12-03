import Foundation
import Testing

@Test func diaryDraftStatusDescribesADiaryInsteadOfAPlan() throws {
    let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let json=try JSONSerialization.jsonObject(with:Data(contentsOf:root.appendingPathComponent("ios/TravelApp/Resources/Localizable.xcstrings"))) as! [String:Any]
    let strings=json["strings"] as! [String:[String:Any]]
    let translations=strings["diary.draftStored"]?["localizations"] as? [String:[String:Any]] ?? [:]
    for (locale,noun) in [("en","diary"),("ja","日記"),("zh-Hans","日记"),("zh-Hant","日記")] {
        let text=(translations[locale]?["stringUnit"] as? [String:Any])?["value"] as? String ?? ""
        #expect(text.lowercased().contains(noun),"Diary draft status must name the saved diary in \(locale)")
    }
    let view=try String(contentsOf:root.appendingPathComponent("ios/TravelApp/App/DiaryView.swift"),encoding:.utf8)
    #expect(!view.contains("\"trip.draftStored\""),"Diary must not display the plan draft status")
}

@Test func guideLanguageCatalogKeepsEveryMessageAndFormatArgument() throws {
    let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let json=try JSONSerialization.jsonObject(with:Data(contentsOf:root.appendingPathComponent("ios/TravelApp/Resources/Localizable.xcstrings"))) as! [String:Any]
    let strings=json["strings"] as! [String:[String:Any]]
    let pattern=try NSRegularExpression(pattern:"%(?:[0-9]+\\$)?(?:lld|ld|d|@|f)")
    func arguments(_ text:String)->[String] {pattern.matches(in:text,range:NSRange(text.startIndex...,in:text)).map{(text as NSString).substring(with:$0.range)}}
    for (key,row) in strings {
        let translations=row["localizations"] as? [String:[String:Any]] ?? [:]
        let english=(translations["en"]?["stringUnit"] as? [String:Any])?["value"] as? String ?? ""
        #expect(!english.isEmpty,"Missing English: \(key)")
        for locale in ["ja","zh-Hans","zh-Hant"] {
            let text=(translations[locale]?["stringUnit"] as? [String:Any])?["value"] as? String ?? ""
            #expect(!text.isEmpty,"Missing \(locale): \(key)")
            #expect(arguments(text)==arguments(english),"Format mismatch \(locale): \(key)")
        }
    }
}
