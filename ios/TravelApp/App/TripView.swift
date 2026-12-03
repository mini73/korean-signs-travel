import SwiftUI
import PhotosUI
import ImageIO
import TravelCore
import TravelInfrastructure

extension LocalDate {
    var pickerDate:Date {
        let parts=description.split(separator:"-").compactMap{Int($0)}
        var calendar=Calendar(identifier:.gregorian);calendar.timeZone=TimeZone(secondsFromGMT:0)!
        return calendar.date(from:DateComponents(year:parts[0],month:parts[1],day:parts[2],hour:12))!
    }
    static func fromPicker(_ value:Date) throws -> LocalDate {try DatePolicy.localDate(Instant(value),timeZoneID:"UTC")}
}

struct TripView: View {
    let composition:AppCompositionRoot
    var source:LearningPlanSource? = nil
    @State private var createVisible=false
    @State private var trashVisible=false
    @Environment(\.dismiss) private var dismiss
    private var model:TravelModel {composition.travelSession}
    var body:some View {
        Group {
        if model.journey != nil {JourneyView(composition:composition)} else {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                if let today=try? DatePolicy.koreaToday(composition.now()) {Text("trip.koreaToday \(TravelDateDisplay.date(today, locale: composition.displayLocale))")}
                if !model.ready {Button("storage.retry") {Task {await model.prepare(composition)}}}
                if model.catalog.trips.isEmpty {Text("empty.trip").accessibilityIdentifier("empty.trip")}
                Button("trip.new") {createVisible=true}.accessibilityIdentifier("trip.new").disabled(!model.ready || model.busy)
                ForEach(model.catalog.trips,id:\.id) {trip in
                    HStack {
                        Button(trip.name) {Task {await model.openTrip(trip.id,root:composition)}}
                        Spacer()
                        Button("trip.browse") {model.browse(trip)}.accessibilityLabel(Text("trip.browseNamed \(trip.name)"))
                    }
                    Text("\(TravelDateDisplay.date(trip.startDate, locale: composition.displayLocale)) – \(TravelDateDisplay.date(trip.endDate, locale: composition.displayLocale))").font(.caption)
                    status(trip)
                    TripLifecycleView(composition:composition,trip:trip)
                }
                if let trip=model.selectedTrip {
                    Text(trip.name).font(.headline).accessibilityIdentifier("trip.selectedName")
                    Button("trip.localToday") {Task {await model.requestToday(trip.id,root:composition)}}.accessibilityIdentifier("trip.today")
                }
                if let month=model.month {calendar(month)}
                if model.selectedTrip != nil,let date=model.selectedDate {
                    Text(TravelDateDisplay.date(date, locale: composition.displayLocale)).font(.headline).accessibilityIdentifier("trip.selectedDate")
                    Button("trip.add") {Task {await model.openPlan(composition)}}.accessibilityIdentifier("trip.add").disabled(model.busy)
                }
                if let error=model.error {Text(LocalizedStringKey(error)).accessibilityIdentifier("trip.error");Button("storage.retry") {Task {await model.retry(composition)}}.accessibilityIdentifier("trip.retry")}
                if model.busy {ProgressView()}
            }.padding()
        }
        }
        }.background { LearnLandscape() }
        .navigationTitle(Text("trip"))
        .navigationBarTitleDisplayMode(model.journey == nil ? .large:.inline)
        .navigationBarBackButtonHidden(model.journey != nil)
        .toolbar {if model.journey != nil {ToolbarItem(placement:.topBarLeading) {
            Button {Task {await model.leaveJourney(composition,calendar:true);if model.journey == nil {dismiss()}}} label:{Image(systemName:"chevron.left")}
                .accessibilityLabel(Text("common.back")).accessibilityIdentifier("journey.exit")
        }}}
        .toolbar {ToolbarItem(placement:.topBarTrailing) {
            Button {trashVisible=true} label:{Image(systemName:"trash").frame(width:44,height:44)}.accessibilityLabel(Text("trip.trash")).accessibilityIdentifier("trip.trash").disabled(model.busy || model.hasPendingCatalog)
        }}
        .sheet(isPresented:$trashVisible) {PlanTrashView(composition:composition)}
        .task {model.source=source;await model.prepare(composition)}
        .sheet(isPresented:$createVisible) {NewTripView(composition:composition)}
        .sheet(isPresented:Binding(get:{model.editorVisible},set:{value in if !value && model.editorVisible {Task {await model.closeEditor(composition)}}})) {
            PlanEditorView(composition:composition,returnToLearn:{dismiss()})
        }
        .alert("trip.zoneTitle",isPresented:Binding(get:{model.zoneVisible && !model.editorVisible},set:{model.zoneVisible=$0})) {
            TextField("trip.zone",text:Binding(get:{model.zone},set:{model.zone=$0}))
            Button("trip.confirm") {Task {await model.confirmZone(composition)}}
            Button("trip.chooseDate") {if let id=model.pendingToday,let trip=model.catalog.trips.first(where:{$0.id == id}) {model.browse(trip)};model.pendingToday=nil}
            Button("common.cancel",role:.cancel) {model.pendingToday=nil}
        } message: {Text("trip.zoneMessage")}
    }
    private func kindName(_ id:String) -> String {(try? composition.planningKinds().first{$0.id == id}?.label(locale:composition.displayLocale)) ?? String(localized:"trip.plan")}
    private func status(_ trip:Trip) -> some View {
        Group {
            if trip.completedAt != nil {EmptyView()} else if let zone=trip.timeZoneID,let today=try? DatePolicy.localDate(composition.now(),timeZoneID:zone) {
                Text(today < trip.startDate ? "trip.upcoming" : today > trip.endDate ? "trip.past" : "trip.inProgress")
            } else {Text("trip.zoneUnknown")}
        }.font(.caption)
    }
    private var weekdaySymbols:[String] {
        var calendar=Calendar(identifier:.gregorian);calendar.locale=Locale(identifier:composition.displayLocale)
        return calendar.shortStandaloneWeekdaySymbols
    }
    private func calendar(_ month:CalendarMonth) -> some View {
        VStack(spacing: 14) {
            HStack {
                Button {model.month=try? month.moving(-1)} label:{Image(systemName:"chevron.left").frame(width:44,height:44)}.accessibilityLabel(Text("trip.previousMonth")).disabled((try? month.moving(-1)) == nil)
                Spacer();Text(TravelDateDisplay.month(month.first, locale: composition.displayLocale)).font(LearnInk.title(24)).accessibilityIdentifier("trip.month");Spacer()
                Button {model.month=try? month.moving(1)} label:{Image(systemName:"chevron.right").frame(width:44,height:44)}.accessibilityLabel(Text("trip.nextMonth")).disabled((try? month.moving(1)) == nil)
            }
            Button("trip.koreaCalendarToday") {if let day=try? DatePolicy.koreaToday(composition.now()) {model.month=try? CalendarMonth(containing:day)}}
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:0),count:7),spacing:4) {
                ForEach(Array(weekdaySymbols.enumerated()),id:\.offset) {_,symbol in Text(symbol).font(.caption).accessibilityHidden(true)}
                ForEach(0..<month.leadingBlankCount,id:\.self) {_ in Text("").accessibilityHidden(true)}
                ForEach(month.days,id:\.self) {day in
                    Button(String(Int(day.description.suffix(2))!)) {Task {await model.select(day,root:composition)}}
                        .frame(minHeight:44).frame(maxWidth:.infinity)
                        .background {if model.selectedDate == day {Circle().fill(LearnInk.ink).frame(maxWidth:40,maxHeight:40)}}
                         .foregroundStyle(model.selectedDate == day ? LearnInk.paper:LearnInk.ink)
                        .accessibilityLabel((try? DatePolicy.koreaToday(composition.now())) == day ? Text("trip.todayLabel \(TravelDateDisplay.date(day, locale: composition.displayLocale))") : Text(TravelDateDisplay.date(day, locale: composition.displayLocale))).accessibilityIdentifier("trip.day.\(day.description)")
                        .disabled(model.selectedTrip == nil || (try? model.selectedTrip?.calendar.contains(day)) != true || model.busy)
                }
            }
        }.padding(16).foregroundStyle(LearnInk.ink).background(LearnInk.sheet,in:RoundedRectangle(cornerRadius:24))
    }
}

private struct NewTripView:View {
    let composition:AppCompositionRoot
    @State private var name=""
    @State private var start=Date()
    @State private var end=Date()
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        NavigationStack {
            Form {
                TextField("trip.name",text:$name).accessibilityIdentifier("trip.name").disabled(composition.travelSession.hasPendingCatalog)
                DatePicker("trip.start",selection:$start,displayedComponents:.date).disabled(composition.travelSession.hasPendingCatalog)
                DatePicker("trip.end",selection:$end,displayedComponents:.date).disabled(composition.travelSession.hasPendingCatalog)
                Text("trip.koreaDefault")
                if let error=composition.travelSession.error {Text(LocalizedStringKey(error));Button("storage.retry") {Task {await composition.travelSession.retry(composition);if composition.travelSession.error == nil && !composition.travelSession.hasPendingCatalog {dismiss()}}}}
                Button("trip.create") {
                    Task {
                        guard let a=try? LocalDate.fromPicker(start),let b=try? LocalDate.fromPicker(end) else {return}
                        if await composition.travelSession.create(name:name,start:a,end:b,root:composition) {dismiss()}
                    }
                }.accessibilityIdentifier("trip.create").disabled(composition.travelSession.busy || composition.travelSession.hasPendingCatalog)
            }.environment(\.timeZone,TimeZone(secondsFromGMT:0)!)
                .navigationTitle(Text("trip.new"))
                .toolbar {Button("common.cancel") {dismiss()}.disabled(composition.travelSession.busy)}
                .task {if let today=try? DatePolicy.koreaToday(composition.now()) {start=today.pickerDate;end=start}}
        }.interactiveDismissDisabled(composition.travelSession.busy)
    }
}

private struct PlanEditorView:View {
    let composition:AppCompositionRoot
    let returnToLearn:()->Void
    @State private var timeText=""
    @State private var manualDate=Date()
    @Environment(\.scenePhase) private var scenePhase
    private var model:TravelModel {composition.travelSession}
    var body:some View {
        NavigationStack {
            Form {
                if let saved=model.savedPlan {
                    Text("trip.saved").accessibilityIdentifier("plan.saved")
                    Text(TravelDateDisplay.date(saved.input.date, locale: composition.displayLocale)).accessibilityIdentifier("plan.savedDate");Text(saved.input.memo)
                    Button(model.source == nil ? "trip.done":"trip.returnLearn") {
                        Task {await model.closeEditor(composition);if model.source != nil {returnToLearn()}}
                    }.accessibilityIdentifier("plan.done")
                } else if let editor=model.editor {
                    Section {
                    if editor.target.targetID == nil {
                        Picker("trip.target",selection:Binding(get:{editor.target.tripID!},set:{id in Task {await model.changeTarget(id,root:composition)}})) {
                            ForEach(model.catalog.trips,id:\.id) {Text($0.name).tag($0.id)}
                        }.accessibilityIdentifier("plan.trip")
                    }
                    if let trip=model.catalog.trips.first(where:{$0.id == editor.target.tripID}) {
                        DatePicker("trip.date",selection:Binding(get:{editor.input.date.pickerDate},set:{value in if let day=try? LocalDate.fromPicker(value) {Task {await model.changeTarget(trip.id,date:day,root:composition)}}}),in:trip.startDate.pickerDate...trip.endDate.pickerDate,displayedComponents:.date).accessibilityIdentifier("plan.date")
                    }
                    if model.dateNotice {Text("trip.dateChanged")}
                    if let id=model.targetNeedingDate,let target=model.catalog.trips.first(where:{$0.id == id}),model.pendingToday == nil {
                        DatePicker("trip.date",selection:$manualDate,in:target.startDate.pickerDate...target.endDate.pickerDate,displayedComponents:.date)
                        Button("trip.useDate") {if let day=try? LocalDate.fromPicker(manualDate) {Task {await model.changeTarget(id,date:day,root:composition)}}}
                            .onAppear {manualDate=target.startDate.pickerDate}
                    }
                    Picker("trip.kind",selection:field(\.kindID)) {
                        Text("trip.chooseKind").tag("")
                        ForEach((try? composition.planningKinds()) ?? [],id:\.id) {kind in Text(kind.label(locale:composition.displayLocale) ?? "").tag(kind.id)}
                    }.disabled(editor.target.context == .learnPlan).accessibilityIdentifier("plan.kind")
                    if ((try? composition.planningKinds()) ?? []).isEmpty {Text("trip.noKinds")}
                    TextField("trip.time",text:$timeText).keyboardType(.numbersAndPunctuation).accessibilityIdentifier("plan.time")
                        .onChange(of:timeText) {_,value in
                            guard var input=model.editor?.input else {return}
                            input.time=try? LocalTime(value);input.timeText=value;model.changeInput(input,root:composition)
                        }
                    TextField("trip.storeName",text:field(\.storeName)).accessibilityIdentifier("plan.store")
                    TextField("trip.address",text:field(\.address)).accessibilityIdentifier("plan.address")
                    TextField("trip.activity",text:field(\.activity),axis:.vertical).accessibilityIdentifier("plan.activity")
                    TextField("trip.memo",text:field(\.memo),axis:.vertical).accessibilityIdentifier("plan.memo")
                    Text(model.draftStored ? "trip.draftStored":"trip.draftSaving").font(.caption).accessibilityIdentifier(model.draftStored ? "plan.draftSaved":"plan.draftPending")
                    Button("trip.savePlan") {Task {await model.savePlan(composition)}}.accessibilityIdentifier("plan.save")
                        .disabled(model.busy || (!timeText.isEmpty && (try? LocalTime(timeText)) == nil))
                    ForEach(model.drafts.filter {$0.id != editor.id && $0.target.context == editor.target.context && $0.target.sourceSignID == editor.target.sourceSignID && $0.target.tripID == editor.target.tripID && $0.target.targetID == editor.target.targetID},id:\.id) {draft in
                        Button("trip.continueDraft \(TravelDateDisplay.date(draft.input.date, locale: composition.displayLocale))") {Task {await model.continueDraft(draft,root:composition);if model.editor?.id == draft.id {timeText=draft.input.timeText ?? draft.input.time?.description ?? ""}}}.accessibilityIdentifier("plan.continue.\(draft.id.uuidString)")
                    }
                    }.disabled(model.busy || model.pendingPlanSave || model.hasPendingCatalog)
                }
                if let error=model.error {Text(LocalizedStringKey(error)).accessibilityIdentifier("plan.error");Button("storage.retry") {Task {await model.retry(composition)}}.accessibilityIdentifier("plan.retry")}
            }.environment(\.timeZone,TimeZone(secondsFromGMT:0)!)
                .navigationTitle(Text("trip.plan"))
                .toolbar {Button("trip.close") {Task {await model.closeEditor(composition)}}.accessibilityIdentifier("plan.close").disabled(model.busy || model.pendingPlanSave || model.hasPendingCatalog)}
                .task {timeText=model.editor?.input.timeText ?? model.editor?.input.time?.description ?? ""}
                .onChange(of:scenePhase) {_,phase in if phase != .active {Task {_ = await model.flush(composition)}}}
                .alert("trip.zoneTitle",isPresented:Binding(get:{model.zoneVisible},set:{model.zoneVisible=$0})) {
                    TextField("trip.zone",text:Binding(get:{model.zone},set:{model.zone=$0}))
                    Button("trip.confirm") {Task {await model.confirmZone(composition)}}
                    Button("trip.chooseDate") {model.pendingToday=nil}
                    Button("common.cancel",role:.cancel) {model.pendingToday=nil;model.targetNeedingDate=nil}
                } message:{Text("trip.zoneMessage")}
        }.interactiveDismissDisabled()
        .safeAreaInset(edge:.bottom) {NotificationNavigationStatus(composition:composition)}
    }
    private func field(_ path:WritableKeyPath<PlanInput,String>) -> Binding<String> {
        Binding(get:{model.editor?.input[keyPath:path] ?? ""},set:{value in guard var input=model.editor?.input else {return};input[keyPath:path]=value;model.changeInput(input,root:composition)})
    }
}


struct PlanRepresentativePhoto:View {
    let composition:AppCompositionRoot
    let reference:MediaReference?
    var compact=false
    @State private var image:UIImage?
    @State private var failed=false
    var body:some View {
        Group {
            if let image {Image(uiImage:image).resizable().scaledToFit().accessibilityLabel(Text("trip.representativePhoto")).accessibilityIdentifier(compact ? "plan.thumbnail":"plan.photo").accessibilityValue(reference?.relativePath ?? "")}
            else if reference == nil {Image(systemName:"mappin.circle").font(.system(size:compact ? 28:48)).accessibilityLabel(Text("trip.noPhoto"))}
            else if failed {Label("trip.photoError",systemImage:"exclamationmark.triangle")}
            else {ProgressView()}
        }.frame(maxWidth:.infinity).frame(maxHeight:compact ? 48:220)
            .task(id:reference?.relativePath) {
                image=nil;failed=false
                guard let reference else {return}
                do {
                    guard let data=try await composition.media?.read(reference),let source=CGImageSourceCreateWithData(data as CFData,nil),
                          let thumbnail=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:900] as CFDictionary) else {throw MediaError.sourceUnavailable}
                    image=UIImage(cgImage:thumbnail)
                } catch {failed=true}
            }
    }
}
struct PlanPhotoControl:View {
    let composition:AppCompositionRoot
    let plan:VisitPlan
    @State private var picked:PhotosPickerItem?
    private var model:TravelModel {composition.travelSession}
    var body:some View {
        let photoAction = model.book.representativePhotos[plan.id] == nil ? "trip.addPhoto":"trip.replacePhoto"
        return VStack(spacing:12) {
            PlanRepresentativePhoto(composition:composition,reference:model.book.representativePhotos[plan.id])
            if model.photoProcessing {
                ProgressView().accessibilityIdentifier("plan.photoProcessing")
                Button("common.cancel") {model.photoCancelled=true}.frame(minHeight:44).accessibilityIdentifier("plan.cancelPhoto")
            } else {
                PhotosPicker(selection:$picked,matching:.images) {Label(LocalizedStringKey(photoAction),systemImage:"photo")}.frame(minHeight:44).disabled(model.busy || model.hasPendingCatalog || model.pendingPlanSave)
            }
            #if DEBUG
            if UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,let raw=ProcessInfo.processInfo.environment["KST_UI_TEST_PHOTO"],let data=Data(base64Encoded:raw) {
                Button("Test representative photo") {Task {await model.replacePhoto(plan,root:composition) {
                    if let delay=UInt64(ProcessInfo.processInfo.environment["KST_UI_TEST_PLAN_PHOTO_DELAY"] ?? "") {try await Task.sleep(nanoseconds:delay)}
                    return data
                }}}.accessibilityIdentifier("plan.testPhoto").disabled(model.busy || model.hasPendingCatalog)
            }
            #endif
        }.onChange(of:picked) {_,value in
            guard let value else {return};picked=nil
            Task {await model.replacePhoto(plan,root:composition) {guard let data=try await value.loadTransferable(type:Data.self) else {throw MediaError.sourceUnavailable};return data}}
        }.onDisappear {if model.photoProcessing {model.photoCancelled=true}}
    }
}
private struct PlanTrashView:View {
    let composition:AppCompositionRoot
    @State private var deleting:VisitPlan?
    @Environment(\.dismiss) private var dismiss
    private var model:TravelModel {composition.travelSession}
    var body:some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment:.leading,spacing:20) {
                    if model.book.trashedPlans.isEmpty {Text("trash.empty").accessibilityIdentifier("trash.empty")}
                    ForEach(model.book.trashedPlans,id:\.id) {plan in
                        VStack(alignment:.leading,spacing:12) {
                            Text(plan.input.storeName.isEmpty ? plan.input.kindID:plan.input.storeName).font(.headline)
                            HStack {Text(TravelDateDisplay.date(plan.input.date, locale: composition.displayLocale));Text("·");if let time=plan.input.time {Text(TravelDateDisplay.time(time, locale: composition.displayLocale))} else {Text("trip.unscheduled")}}.font(.caption)
                            PlanRepresentativePhoto(composition:composition,reference:model.book.representativePhotos[plan.id])
                            Button("trash.restore") {Task {await model.restorePlan(plan,root:composition)}}.frame(minHeight:44).accessibilityIdentifier("trash.restore")
                            Button("trash.delete",role:.destructive) {deleting=plan}.frame(minHeight:44).accessibilityIdentifier("trash.delete")
                        }.padding(16).foregroundStyle(LearnInk.ink).background(LearnInk.paper,in:RoundedRectangle(cornerRadius:20)).disabled(model.busy || model.hasPendingCatalog)
                    }
                    ForEach(composition.diarySession.book.deletedPlans.filter {source in !model.book.trashedPlans.contains{$0.id == source.planID}},id:\.planID) {source in
                        VStack(alignment:.leading) {Text(source.storeName.isEmpty ? source.kindLabel:source.storeName);Text("trash.notRestorable").font(.caption)}
                    }
                    if let error=model.error {Text(LocalizedStringKey(error)).accessibilityIdentifier("trash.error");Button("storage.retry") {Task {await model.retry(composition)}}.frame(minHeight:44).accessibilityIdentifier("trash.retry")}
                }.padding(16)
            }.background {LearnLandscape()}.foregroundStyle(LearnInk.foreground).navigationTitle(Text("trip.trash"))
                .toolbar {Button {dismiss()} label:{Image(systemName:"xmark").frame(width:44,height:44)}.accessibilityLabel(Text("common.close")).accessibilityIdentifier("trash.close").disabled(model.busy || model.hasPendingCatalog)}
                .task {await composition.diarySession.prepare(composition)}
                .alert("trash.delete",isPresented:Binding(get:{deleting != nil},set:{if !$0 {deleting=nil}})) {
                    Button("trash.delete",role:.destructive) {if let plan=deleting {Task {await model.permanentlyDelete(plan,root:composition)}};deleting=nil}
                    Button("common.cancel",role:.cancel) {deleting=nil}
                } message:{Text("trash.deleteWarning")}
        }.interactiveDismissDisabled(model.busy || model.hasPendingCatalog)
    }
}
