import SwiftUI
import PhotosUI
import ImageIO
import TravelCore
import TravelInfrastructure

struct DiaryView:View {
    let composition:AppCompositionRoot
    var automaticTodayTripID:UUID? = nil
    @State private var todayRequested=false
    @State private var zoneVisible=false
    @State private var zone="Asia/Seoul"
    @State private var zoneError=false
    @State private var tripID:UUID?
    @State private var date:LocalDate?
    private var model:DiaryModel {composition.diarySession}
    private var travel:TravelModel {composition.travelSession}
    private var trip:Trip? {travel.catalog.trips.first{$0.id == tripID}}
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                if travel.catalog.trips.isEmpty {Text("empty.diary").accessibilityIdentifier("empty.diary")}
                if !travel.catalog.trips.isEmpty {
                    Menu {
                        ForEach(travel.catalog.trips,id:\.id) {item in
                            Button(item.name) {tripID=item.id;date=item.startDate}.accessibilityIdentifier("diary.trip.\(item.id.uuidString)")
                        }
                    } label: {
                        HStack {Text(trip?.name ?? "").font(LearnInk.strong());Spacer();Image(systemName:"chevron.down")}
                            .padding(.horizontal,14).frame(minHeight:48).foregroundStyle(LearnInk.ink)
                            .background(LearnInk.paper.opacity(0.95),in:RoundedRectangle(cornerRadius:14))
                    }.accessibilityIdentifier("diary.tripPicker")
                }
                if let trip {
                    ForEach(Array(Set(model.book.records.filter{$0.tripID == trip.id && ($0.date<trip.startDate || $0.date>trip.endDate)}.map(\.date))).sorted(),id:\.self) {recordDate in
                        Button(TravelDateDisplay.date(recordDate, locale: composition.displayLocale)) {date=recordDate}
                    }
                }
                if let trip,let date {
                    HStack(spacing:8) {
                        Button {self.date=try? date.adding(days:-1)} label: {Image(systemName:"chevron.left").frame(width:44,height:44).background(LearnInk.paper.opacity(0.95),in:Circle())}
                            .disabled(date<=trip.startDate).accessibilityLabel(Text("journey.previous")).accessibilityIdentifier("diary.previous")
                        Text(TravelDateDisplay.date(date, locale: composition.displayLocale)).font(LearnInk.strong(15)).frame(maxWidth:.infinity,minHeight:48)
                            .background(LearnInk.paper.opacity(0.95),in:RoundedRectangle(cornerRadius:18)).accessibilityIdentifier("diary.date")
                        Button {self.date=try? date.adding(days:1)} label: {Image(systemName:"chevron.right").frame(width:44,height:44).background(LearnInk.paper.opacity(0.95),in:Circle())}
                            .disabled(date>=trip.endDate).accessibilityLabel(Text("journey.next")).accessibilityIdentifier("diary.next")
                    }
                    .foregroundStyle(LearnInk.ink)
                    Button("diary.writeDay") {Task {await model.open(composition,trip:trip,date:date)}}.buttonStyle(LearnActionStyle()).accessibilityIdentifier("diary.writeDay").disabled(!(try! trip.calendar).contains(date) && !model.book.records.contains{$0.tripID == trip.id && $0.planID == nil && $0.date == date})
                    Button("trip.localToday") {Task {await today(trip)}}.font(LearnInk.body(13)).frame(minHeight:44).padding(.horizontal,14)
                        .foregroundStyle(LearnInk.ink).background(LearnInk.paper.opacity(0.95),in:Capsule()).accessibilityIdentifier("diary.today")
                    ForEach(model.drafts.filter{$0.record.tripID == trip.id && $0.record.date == date},id:\.id) {draft in
                        Button {Task {await model.open(composition,trip:trip,date:date,draftID:draft.id)}} label:{
                            VStack(alignment:.leading) {Text("diary.continueDraft");Text(draft.record.planID == nil ? "diary.day":"diary.visit");if model.book.deletedPlans.contains(where:{$0.planID == draft.record.planID}) {Text("diary.deletedPlan")};Text(draft.record.text).lineLimit(2)}
                        }.accessibilityIdentifier("diary.draft.\(draft.id.uuidString)")
                    }
                    let records=model.book.records(tripID:trip.id,date:date)
                    ForEach(records.filter{$0.planID == nil},id:\.id) {record in
                        Button {model.read(record)} label:{
                            VStack(alignment:.leading,spacing:14) {
                                HStack {Text("diary.day").font(LearnInk.title(27));Spacer();Image(systemName:"checkmark.circle")}
                                if let photo=record.photos.first {DiaryPhotoView(composition:composition,photo:photo,turns:record.rotations[photo.relativePath] ?? 0,index:0,large:true,height:175).allowsHitTesting(false).accessibilityHidden(true)}
                                Text(record.text).font(LearnInk.body()).lineSpacing(5).lineLimit(3)
                                HStack {Text("diary.photoCount \(record.photos.count)").font(LearnInk.body(12));Spacer();Image(systemName:"chevron.right")}
                            }.padding(18).frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(LearnInk.paper).background(LearnInk.veil,in:RoundedRectangle(cornerRadius:28))
                        }.buttonStyle(.plain).accessibilityElement(children:.combine).accessibilityIdentifier("diary.record.\(record.id.uuidString)")
                    }
                    if records.contains(where:{$0.planID != nil}) {
                        VStack(alignment:.leading,spacing:16) {
                            Text("diary.visit").font(LearnInk.strong(13)).accessibilityIdentifier("diary.visitsHeading")
                            ForEach(records.filter{$0.planID != nil},id:\.id) {record in
                                Button {model.read(record)} label:{visitRow(record)}.buttonStyle(.plain).accessibilityElement(children:.combine).accessibilityIdentifier("diary.record.\(record.id.uuidString)")
                            }
                        }.padding(18).frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(LearnInk.paper).background(LearnInk.veil,in:RoundedRectangle(cornerRadius:28))
                    }
                }
                if let error=model.error {Text(LocalizedStringKey(error));Button("storage.retry") {Task {await model.prepare(composition)}}}
            }.padding().disabled(model.busy)
        }.accessibilityHidden(model.visible).background { LearnLandscape() }.navigationTitle(Text("diary")).navigationBarTitleDisplayMode(.inline)
            .task {
                await travel.prepare(composition);await model.prepare(composition)
                if tripID == nil {tripID=automaticTodayTripID ?? travel.selectedTripID ?? travel.catalog.trips.first?.id;date=travel.selectedTripID == tripID ? travel.selectedDate:trip?.startDate;if date == nil {date=trip?.startDate}}
                if !todayRequested,automaticTodayTripID != nil,let trip {todayRequested=true;await today(trip)}
            }
            .sheet(isPresented:$zoneVisible) {
                NavigationStack {Form {
                    Text("trip.zoneMessage");TextField("trip.zone",text:$zone).accessibilityIdentifier("diary.zone").disabled(travel.busy || travel.hasPendingCatalog)
                    if zoneError {Text("trip.saveError").accessibilityIdentifier("diary.zoneError")}
                    Button("trip.confirm") {Task {
                        guard let trip else {return}
                        if await travel.confirmDiaryZone(trip.id,zone:zone,root:composition),let confirmed=travel.catalog.trips.first(where:{$0.id == trip.id}) {zoneVisible=false;zoneError=false;await today(confirmed)} else {zoneError=true}
                    }}.accessibilityIdentifier("diary.zoneConfirm").disabled(travel.busy)
                    Button("common.cancel") {zoneVisible=false}.accessibilityIdentifier("diary.zoneCancel").disabled(travel.busy || travel.hasPendingCatalog)
                }.navigationTitle(Text("trip.zoneTitle"))}.interactiveDismissDisabled(travel.busy || travel.hasPendingCatalog)
            }
            .sheet(isPresented:Binding(get:{model.visible},set:{_ in})) {DiaryEditorView(composition:composition)}
    }
    private func visitRow(_ record:DiaryRecord) -> some View {
        let plan=travel.book.plans.first{$0.id == record.planID}
        let source=model.book.deletedPlans.first{$0.planID == record.planID}
        let name=source.map{$0.storeName.isEmpty ? $0.kindLabel:$0.storeName} ?? plan?.input.storeName ?? ""
        return HStack(alignment:.top,spacing:12) {
            if let photo=record.photos.first {DiaryPhotoView(composition:composition,photo:photo,turns:record.rotations[photo.relativePath] ?? 0,index:0,height:74).frame(width:66).allowsHitTesting(false).accessibilityHidden(true)}
            else {Image(systemName:"book.closed").frame(width:66,height:74).background(.white.opacity(0.08),in:RoundedRectangle(cornerRadius:12))}
            VStack(alignment:.leading,spacing:6) {
                if !name.isEmpty {Text(name).font(LearnInk.strong())}
                Text(record.text).font(LearnInk.body(14)).lineLimit(2)
                if let source {Text("diary.deletedPlan").font(LearnInk.body(12));Text(TravelDateDisplay.date(source.scheduledDate, locale: composition.displayLocale)).font(LearnInk.body(12));if let time=source.scheduledTime {Text(TravelDateDisplay.time(time, locale: composition.displayLocale)).font(LearnInk.body(12))}}
                else if let time=plan?.input.time {Text(TravelDateDisplay.time(time, locale: composition.displayLocale)).font(LearnInk.body(12))}
                Text("diary.photoCount \(record.photos.count)").font(LearnInk.body(12))
            }.frame(maxWidth:.infinity,alignment:.leading)
            Image(systemName:"chevron.right").frame(minWidth:20,minHeight:44)
        }.contentShape(Rectangle())
    }

    private func today(_ trip:Trip) async {
        do {
            switch try trip.calendar.diaryDate(composition.now()) {
            case .needsTimeZoneConfirmation:zoneVisible=true
            case .selected(let day):tripID=trip.id;date=day;await model.open(composition,trip:trip,date:day)
            }
        } catch {model.error="trip.invalid"}
    }

}

struct DiaryEditorView:View {
    @Environment(\.colorScheme) private var scheme
    let composition:AppCompositionRoot
    @State private var picked:PhotosPickerItem?
    @FocusState private var textFocused:Bool
    private var model:DiaryModel {composition.diarySession}
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    if let record=model.readingRecord {
                        Text(TravelDateDisplay.date(record.date, locale: composition.displayLocale)).font(.subheadline).accessibilityIdentifier("diary.recordDate")
                        if let source=model.book.deletedPlans.first(where:{$0.planID == record.planID}) {
                            Text("diary.deletedPlan").accessibilityIdentifier("diary.deletedSource")
                            Text(source.storeName.isEmpty ? source.kindLabel:source.storeName)
                        }
                        if let photo=record.photos.first {
                            DiaryPhotoView(composition:composition,photo:photo,turns:record.rotations[photo.relativePath] ?? 0,index:0,large:true)
                        }
                        Text(record.text).font(LearnInk.body(18)).lineSpacing(6).textSelection(.enabled).accessibilityIdentifier("diary.readingText")
                        ForEach(Array(record.photos.enumerated()).dropFirst(),id:\.element.relativePath) {index,photo in
                            DiaryPhotoView(composition:composition,photo:photo,turns:record.rotations[photo.relativePath] ?? 0,index:index,large:true)
                        }

                    } else if let editor=model.editor {
                        Text(TravelDateDisplay.date(editor.record.date, locale: composition.displayLocale)).accessibilityIdentifier("diary.recordDate")
                        if model.book.deletedPlans.contains(where:{$0.planID == editor.record.planID}) {Text("diary.deletedPlan").accessibilityIdentifier("diary.deletedSource")}
                        TextEditor(text:Binding(get:{model.editor?.record.text ?? ""},set:{model.changeText($0,root:composition)})).focused($textFocused).scrollContentBackground(.hidden).frame(minHeight:220).accessibilityLabel(Text("diary.text")).accessibilityIdentifier("diary.text")
                        PhotosPicker(selection:$picked,matching:.images) {Label("diary.addPhoto",systemImage:"photo")}.disabled(model.busy || model.pendingSave || editor.pendingMedia != nil)
                        #if DEBUG
                        if let data=composition.testImportPhoto {
                            Button("Test photo") {Task {await model.importPhoto(composition,load:{
                                if let delay=UInt64(ProcessInfo.processInfo.environment["KST_UI_TEST_PHOTO_DELAY"] ?? ""),delay>0 {try await Task.sleep(nanoseconds:delay)}
                                return data
                            })}}.accessibilityIdentifier("diary.testPhoto").disabled(model.busy || editor.pendingMedia != nil)
                        }
                        #endif
                        ScrollView(.horizontal) { HStack(alignment:.top,spacing:12) {
                        ForEach(Array(editor.record.photos.enumerated()),id:\.element.relativePath) {index,photo in
                            VStack {
                            DiaryPhotoView(composition:composition,photo:photo,turns:editor.record.rotations[photo.relativePath] ?? 0,index:index)
                            HStack {
                                Button {model.changePhotos(composition,index:index,action:"up")} label:{Image(systemName:"arrow.left").frame(width:44,height:44)}.accessibilityLabel(Text("diary.photoUp")).disabled(index == 0).accessibilityIdentifier("diary.up.\(index)")
                                Button {model.changePhotos(composition,index:index,action:"rotate")} label:{Image(systemName:"rotate.right").frame(width:44,height:44)}.accessibilityLabel(Text("diary.photoRotate")).accessibilityIdentifier("diary.rotate.\(index)")
                                Button {model.changePhotos(composition,index:index,action:"remove")} label:{Image(systemName:"minus.circle").frame(width:44,height:44)}.accessibilityLabel(Text("diary.photoRemove")).accessibilityIdentifier("diary.remove.\(index)")
                            }.disabled(model.pendingSave || editor.pendingMedia != nil)
                            }
                        }
                        } }.accessibilityIdentifier("diary.photoStrip")
                        if editor.pendingMedia != nil {
                            Text("diary.photoPending").accessibilityIdentifier("diary.photoPending")
                            if !model.busy {Button("diary.cancelPhoto") {Task {await model.cancelPhoto(composition)}}.accessibilityIdentifier("diary.cancelPhoto")}
                        }
                        if !editor.record.hasContent {Text("diary.emptyDraft").font(.caption)}
                        if model.saved {Label("diary.saved",systemImage:"checkmark").accessibilityIdentifier("diary.saved")}
                        else {Text(model.draftStored ? "diary.draftStored":"trip.draftSaving").font(.caption)}
                    }
                    if let error=model.error {Text(LocalizedStringKey(error)).accessibilityIdentifier("diary.error");Button("storage.retry") {Task {await model.retry(composition)}}.frame(minHeight:44).accessibilityIdentifier("diary.retry")}
                }.padding(20).foregroundStyle(scheme == .dark ? LearnInk.paper:LearnInk.ink)
                    .background(scheme == .dark ? LinearGradient(colors:[Color(red:0.149,green:0.231,blue:0.235),Color(red:0.192,green:0.298,blue:0.278)],startPoint:.topLeading,endPoint:.bottomTrailing):LearnInk.sheet,in:RoundedRectangle(cornerRadius:24)).compositingGroup()
                    .shadow(color:Color(red:0.408,green:0.455,blue:0.467).opacity(0.6),radius:0,y:6)
                    .shadow(color:LearnInk.ink.opacity(0.18),radius:12,y:16).padding(16).disabled(model.busy)
            }.scrollDismissesKeyboard(.interactively).background { LearnLandscape() }.accessibilityIdentifier("diary.editorScroll").navigationTitle(Text((model.readingRecord?.planID ?? model.editor?.record.planID) == nil ? "diary.day":"diary.visit"))
                .toolbar {ToolbarItem(placement:.topBarLeading) {Button {Task {await model.close(composition)}} label:{Image(systemName:"xmark").frame(minWidth:44,minHeight:44)}.accessibilityLabel(Text("common.back")).disabled(model.busy || model.pendingSave || model.editor?.pendingMedia != nil).accessibilityIdentifier("diary.close")}}
                .toolbar {ToolbarItemGroup(placement:.keyboard) {Spacer();Button {textFocused=false} label:{Image(systemName:"keyboard.chevron.compact.down").frame(minWidth:44,minHeight:44)}.accessibilityLabel(Text("common.dismissKeyboard")).accessibilityIdentifier("diary.dismissKeyboard")}}
        .safeAreaInset(edge:.bottom) {
            VStack(spacing:0) {
                if let record=model.readingRecord {
                    Button {Task {
                        if let trip=composition.travelSession.catalog.trips.first(where:{$0.id == record.tripID}) {await model.open(composition,trip:trip,date:record.date,recordID:record.id)}
                    }} label:{Label("diary.edit",systemImage:"pencil")}.buttonStyle(LearnActionStyle(primary:false)).padding(.horizontal,16).padding(.vertical,8).accessibilityIdentifier("diary.edit")
                } else if let editor=model.editor {
                    Button("diary.save") {textFocused=false;Task {await model.save(composition)}}
                        .buttonStyle(LearnActionStyle(primary:false)).padding(.horizontal,16).padding(.vertical,8).accessibilityIdentifier("diary.save")
                        .disabled(model.busy || !editor.record.hasContent || model.pendingSave || editor.pendingMedia != nil)
                }
                NotificationNavigationStatus(composition:composition)
            }.padding(.bottom,20).background(.regularMaterial,ignoresSafeAreaEdges:[])
        }
        }.interactiveDismissDisabled()
        .onChange(of:picked) {_,item in
            guard let item else {return}
            Task {await model.importPhoto(composition,load:{guard let data=try await item.loadTransferable(type:Data.self) else {throw MediaError.sourceUnavailable};return data});picked=nil}
        }
    }
}

private struct DiaryPhotoView:View {
    let composition:AppCompositionRoot
    let photo:MediaReference
    let turns:Int
    let index:Int
    var large=false
    var height:CGFloat? = nil
    @State private var expanded=false
    @State private var image:UIImage?
    @State private var failed=false
    var body:some View {
        Group {
            if let image {Image(uiImage:image).resizable().scaledToFit().frame(maxWidth:large ? .infinity:160).frame(height:height ?? (large ? 320:160)).onTapGesture {expanded=true}.accessibilityAddTraits(.isButton).accessibilityAction {expanded=true}.accessibilityLabel(Text("diary.photoNumber \(index+1)")).accessibilityIdentifier("diary.photo.\(index)")}
            else if failed {Text("diary.photoError")} else {ProgressView()}
        }.fullScreenCover(isPresented:$expanded) {
            ZStack(alignment:.topTrailing) {
                Color.black.ignoresSafeArea()
                if let image {Image(uiImage:image).resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:.infinity)}
                Button {expanded=false} label:{Image(systemName:"xmark").frame(width:44,height:44)}.accessibilityLabel(Text("common.back")).buttonStyle(.bordered).tint(.white).padding().accessibilityIdentifier("diary.photoClose")
            }
        }.task(id:"\(photo.relativePath):\(turns)") {
            do {
                guard let media=composition.media else {throw StorageError.closed}
                let data=try await media.read(photo)
                guard let source=CGImageSourceCreateWithData(data as CFData,nil),let thumbnail=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:600] as CFDictionary) else {throw MediaError.sourceUnavailable}
                image=UIImage(cgImage:thumbnail,scale:1,orientation:[UIImage.Orientation.up,.right,.down,.left][turns]);failed=false
            } catch {failed=true}
        }
    }
}
