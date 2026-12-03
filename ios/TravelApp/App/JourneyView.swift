import SwiftUI
import TravelCore
import TravelInfrastructure

struct JourneyView:View {
    let composition:AppCompositionRoot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var pull=0.0
    @State private var deleting:VisitPlan?
    #if DEBUG
    @State private var digest=""
    #endif
    @State private var paperTransition=false
    @State private var kindNames:[String:String]=[:]
    @AccessibilityFocusState private var dateFocused:Bool
    private var model:TravelModel {composition.travelSession}
    private let paper=LearnInk.paper
    private let ink=LearnInk.ink
    private var plans:[VisitPlan] {model.journey?.plans(in:model.book) ?? []}
    var body:some View {
        VStack(spacing:0) {
            HStack {
                Button {Task {await model.leaveJourney(composition,calendar:true)}} label:{Image(systemName:"calendar").frame(width:44,height:44)}
                    .accessibilityLabel(Text("journey.calendar")).accessibilityIdentifier("journey.calendar").keyboardShortcut("k",modifiers:[.command,.shift])
                Text(model.selectedTrip?.name ?? "").font(.headline).accessibilityIdentifier("trip.selectedName")
                Spacer()
                Button {Task {await model.openPlan(composition)}} label:{Image(systemName:"plus").frame(width:44,height:44)}.accessibilityLabel(Text("trip.add")).accessibilityIdentifier("trip.add")
            }.buttonStyle(.plain).frame(minHeight:44).padding(.horizontal)
            HStack {
                Button {go(-1)} label:{Image(systemName:"chevron.left").frame(width:44,height:44)}
                    .disabled(model.journey?.canMove(-1) != true).accessibilityLabel(Text("journey.previous")).accessibilityIdentifier("journey.previous").keyboardShortcut(.leftArrow,modifiers:[.command])
                Spacer()
                VStack(spacing:2) {
                    Text(model.selectedDate.map { TravelDateDisplay.date($0, locale: composition.displayLocale) } ?? "").font(LearnInk.title(24)).accessibilityIdentifier("trip.selectedDate").accessibilityFocused($dateFocused)
                    if let zone=model.selectedTrip?.timeZoneID {Text(zone).font(.caption)} else {Text("trip.zoneUnknown").font(.caption)}
                }
                Spacer()
                Button {go(1)} label:{Image(systemName:"chevron.right").frame(width:44,height:44)}
                    .disabled(model.journey?.canMove(1) != true).accessibilityLabel(Text("journey.next")).accessibilityIdentifier("journey.next").keyboardShortcut(.rightArrow,modifiers:[.command])
            }
            if model.journey?.date == model.journey?.first {Text("journey.first").font(.caption)}
            if model.journey?.date == model.journey?.last {Text("journey.last").font(.caption)}
            Button("trip.localToday") {if let id=model.selectedTripID {Task {await model.requestToday(id,root:composition)}}}.accessibilityIdentifier("trip.today")
            #if DEBUG
            if ProcessInfo.processInfo.environment["KST_UI_TEST_JOURNEY_PROBE"] == "1",UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil {
                Button("Test storage digest") {digest="";Task {digest=(try? await composition.journeyRecordDigest()) ?? "error"}}
                    .font(.caption2).accessibilityIdentifier("journey.probe").accessibilityValue(digest)
            }
            #endif
            if model.journey?.selectedPlanID != nil {split} else {overview}
            if let error=model.error {
                Text(LocalizedStringKey(error)).accessibilityIdentifier("trip.error")
                Button("storage.retry") {Task {if model.journey?.selectedPlanID != nil && !model.hasPendingCatalog {await model.saveJourneyMemo(composition,retrying:true)} else {await model.retry(composition)}}}.accessibilityIdentifier("trip.retry")
            }
        }.background { LearnLandscape() }.foregroundStyle(colorScheme == .dark ? paper:ink)
            .animation(reduceMotion ? nil:.easeOut(duration:0.35),value:model.journey?.date)
            .disabled(model.busy && !model.photoProcessing)
            .task {await composition.diarySession.prepare(composition)}
            .alert("trip.deleteTitle",isPresented:Binding(get:{deleting != nil},set:{if !$0 {deleting=nil}})) {
                Button("trip.delete",role:.destructive) {if let plan=deleting {Task {await model.deletePlan(plan,root:composition,kindLabel:kindName(plan.input.kindID))}};deleting=nil}
                Button("common.cancel",role:.cancel) {deleting=nil}
            } message:{Text("trip.deleteMessage")}
            .sheet(isPresented:Binding(get:{composition.diarySession.visible},set:{_ in})) {DiaryEditorView(composition:composition)}
            .task(id:composition.displayLocale) {kindNames=Dictionary(uniqueKeysWithValues:((try? composition.planningKinds()) ?? []).map {($0.id,$0.label(locale:composition.displayLocale) ?? "")})}
    }
    private func go(_ step:Int,paper:Bool=false) {
        paperTransition=paper;pull=0
        Task {await model.leaveJourney(composition,step:step);dateFocused=true}
    }
    private var overview:some View {
        ScrollViewReader {proxy in
            ScrollView {
                VStack(spacing:0) {
                    Color.clear.frame(height:1).id("top")
                    if plans.isEmpty {Text("trip.noPlans").padding(32).accessibilityIdentifier("journey.empty")}
                    LazyVStack(spacing:0) {
                        ForEach(Array(plans.enumerated()),id:\.element.id) {index,plan in
                            HStack {
                                if index%2 == 1 {Spacer(minLength:30)}
                                sign(plan).frame(maxWidth:.infinity)
                                if index%2 == 0 {Spacer(minLength:30)}
                            }.padding(.horizontal,16).padding(.vertical,14)
                        }
                    }.background {
                        GeometryReader {geometry in
                            Path {path in
                                guard plans.count>1 else {return}
                                for i in 0..<(plans.count-1) {
                                    let x1=geometry.size.width*(i%2 == 0 ? 0.35:0.65),x2=geometry.size.width*(i%2 == 0 ? 0.65:0.35)
                                    let row=geometry.size.height/CGFloat(plans.count)
                                    let y=CGFloat(i)*row+row/2
                                    path.move(to:CGPoint(x:x1,y:y))
                                    path.addCurve(to:CGPoint(x:x2,y:y+row),control1:CGPoint(x:x1,y:y+row*0.65),control2:CGPoint(x:x2,y:y+row*0.35))
                                }
                            }.stroke(ink.opacity(0.45),style:StrokeStyle(lineWidth:2,dash:[3,6]))
                        }.accessibilityHidden(true)
                    }
                    NavigationLink(value:Feature.diary) {Text("journey.dailyDiary")}.buttonStyle(LearnActionStyle()).padding().accessibilityIdentifier("journey.diary")
                    if model.journey?.canMove(1) == true {
                        Text("journey.pullHint").font(.caption).padding(8).foregroundStyle(paper).background(ink.opacity(0.82),in:Capsule())
                        Button("journey.next") {go(1)}.buttonStyle(LearnActionStyle()).padding().accessibilityIdentifier("journey.bottomNext")
                    }
                    Text("journey.end").font(.caption).foregroundStyle(paper).frame(height:80).id("bottom").accessibilityIdentifier("journey.bottom")
                }.frame(maxWidth:.infinity)
                    .background(JourneyPan(enabled:!model.busy && !model.editorVisible && !model.hasPendingCatalog && !model.pendingPlanSave,move:{action in go(action == .previous ? -1:1,paper:action == .pullNext)},progress:{pull=$0}))
            }.accessibilityIdentifier("journey.overview")
                #if DEBUG
                .overlay(alignment:.topTrailing) {
                    if ProcessInfo.processInfo.environment["KST_UI_TEST_JOURNEY_PROBE"] == "1" {
                        Button("Prepare bottom") {proxy.scrollTo("bottom",anchor:.bottom)}.font(.caption2).accessibilityIdentifier("journey.prepareBottom")
                    }
                }
                #endif
                .id(model.journey?.date)
                .transition(reduceMotion ? .identity:.move(edge:paperTransition ? .bottom:.trailing))
                .animation(reduceMotion ? nil:.easeOut(duration:0.35),value:model.journey?.date)
                .overlay(alignment:.bottom) {
                    if pull>0,model.journey?.canMove(1) == true {
                        VStack {Divider();Text(pull>=110 ? "journey.release":"journey.pullHint").padding();Spacer()}
                            .frame(height:150).frame(maxWidth:.infinity).background(paper).shadow(radius:4)
                            .offset(y:reduceMotion ? 0:max(0,150-pull)).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .onChange(of:model.journey?.date) {_,_ in proxy.scrollTo("top",anchor:.top);pull=0}
        }
    }
    private func sign(_ plan:VisitPlan,compact:Bool=false)->some View {
        Button {Task {await model.selectJourneyPlan(plan,root:composition)}} label:{
            VStack(alignment:compact ? .center:.leading,spacing:8) {
                HStack(spacing:8) {
                    Text(kindName(plan.input.kindID)).font(LearnInk.strong(14))
                    if !compact {Spacer(minLength:0)}
                    (plan.input.time.map {Text(TravelDateDisplay.time($0, locale: composition.displayLocale))} ?? Text("trip.unscheduled")).font(LearnInk.strong(12))
                }.fixedSize(horizontal:false,vertical:true)
                if !plan.input.storeName.isEmpty {Text(plan.input.storeName).font(LearnInk.title(compact ? 16:24)).fixedSize(horizontal:false,vertical:true)}
                if !compact && !plan.input.activity.isEmpty {Text(plan.input.activity).font(LearnInk.body(14)).fixedSize(horizontal:false,vertical:true)}
                PlanRepresentativePhoto(composition:composition,reference:model.book.representativePhotos[plan.id],compact:compact)
                    .frame(height:compact ? 48:146).background(ink.opacity(0.04),in:RoundedRectangle(cornerRadius:18))
            }.padding(compact ? 6:14).frame(maxWidth:.infinity,alignment:.leading)
                .foregroundStyle(compact ? paper:(colorScheme == .dark ? paper:ink))
                .background(compact ? Color.clear:(colorScheme == .dark ? Color(red:0.145,green:0.196,blue:0.243):paper),in:RoundedRectangle(cornerRadius:24))
                .compositingGroup()
                .shadow(color:compact ? .clear:ink.opacity(0.15),radius:0,y:6)
        }.buttonStyle(.plain).accessibilityIdentifier("plan.row.\(plan.id.uuidString)")
    }
    private var split:some View {
        VStack(spacing:0) {
            Button("journey.day") {Task {await model.leaveJourney(composition)}}.frame(minHeight:44).accessibilityIdentifier("journey.day")
            GeometryReader {geometry in
                HStack(spacing:0) {
                    ScrollViewReader {proxy in
                        ScrollView {
                            LazyVStack(spacing:16) {
                                ForEach(plans,id:\.id) {plan in
                                    sign(plan,compact:true)
                                        .padding(4).background(model.journey?.selectedPlanID == plan.id ? paper.opacity(0.24):Color.clear,in:RoundedRectangle(cornerRadius:18))
                                        .accessibilityAddTraits(model.journey?.selectedPlanID == plan.id ? .isSelected:[])
                                        .id(plan.id)
                                }
                            }.padding(.vertical,max(0,geometry.size.height/2-60)).padding(.horizontal,5)
                                .background {GeometryReader {size in Path {p in p.move(to:CGPoint(x:size.size.width/2,y:0));p.addLine(to:CGPoint(x:size.size.width/2,y:size.size.height))}.stroke(ink.opacity(0.35),style:StrokeStyle(lineWidth:2,dash:[2,5]))}.accessibilityHidden(true)}
                                .background(JourneyPan(enabled:!model.busy,navigatesDays:false,move:{_ in},progress:{_ in}))
                        }.frame(width:108).background(ink.opacity(0.78),in:RoundedRectangle(cornerRadius:22)).accessibilityIdentifier("journey.list")
                            .onAppear {if let id=model.journey?.selectedPlanID {proxy.scrollTo(id,anchor:.center)}}
                            .onChange(of:model.journey?.selectedPlanID) {_,id in if let id {withAnimation(reduceMotion ? nil:.easeOut(duration:0.2)) {proxy.scrollTo(id,anchor:.center)}}}
                    }
                    if let id=model.journey?.selectedPlanID,let plan=plans.first(where:{$0.id == id}) {
                        ScrollView {
                            VStack(alignment:.leading,spacing:16) {
                                Text(plan.input.storeName.isEmpty ? kindName(plan.input.kindID):plan.input.storeName).font(LearnInk.title(24)).accessibilityIdentifier("journey.detailName")
                                PlanPhotoControl(composition:composition,plan:plan)
                                (plan.input.time.map {Text(TravelDateDisplay.time($0, locale: composition.displayLocale))} ?? Text("trip.unscheduled"))
                                if !plan.input.activity.isEmpty {Text(plan.input.activity)}
                                if !plan.input.address.isEmpty {Text(plan.input.address)}
                                TextField("trip.memo",text:Binding(get:{model.editor?.input.memo ?? plan.input.memo},set:{value in guard var input=model.editor?.input else {return};input.memo=value;model.changeInput(input,root:composition)}),axis:.vertical)
                                    .accessibilityIdentifier("journey.memo").disabled(model.busy || model.pendingPlanSave || model.hasPendingCatalog)
                                if model.editor?.input != plan.input {
                                    Text(model.draftStored ? "trip.draftStored":"trip.draftSaving").font(.caption)
                                    Button("trip.savePlan") {Task {await model.saveJourneyMemo(composition)}}.accessibilityIdentifier("journey.save").disabled(model.pendingPlanSave)
                                } else {Label("trip.saved",systemImage:"checkmark").font(.caption)}
                                Button("diary.visit") {Task {
                                    guard await model.flush(composition),let trip=model.selectedTrip else {return}
                                    await composition.diarySession.prepare(composition)
                                    await composition.diarySession.open(composition,trip:trip,date:plan.input.date,plan:plan)
                                }}.accessibilityIdentifier("journey.visitDiary").disabled(model.busy || model.pendingPlanSave || model.hasPendingCatalog)
                                if composition.diarySession.book.records.contains(where:{$0.planID == plan.id}) {Label("diary.saved",systemImage:"checkmark").font(.caption).accessibilityIdentifier("journey.diarySaved")}
                                Button("trip.delete",role:.destructive) {deleting=plan}.accessibilityIdentifier("journey.delete").disabled(model.busy || model.pendingPlanSave || model.hasPendingCatalog)
                                Button("journey.edit") {Task {await model.openPlan(composition,plan:plan)}}.accessibilityIdentifier("journey.edit").disabled(model.busy || model.pendingPlanSave || model.hasPendingCatalog)
                            }.padding(16).foregroundStyle(ink).background(LearnInk.sheet,in:RoundedRectangle(cornerRadius:24)).padding(4)
                        }.frame(maxWidth:.infinity).accessibilityIdentifier("journey.detail").accessibilityValue(id.uuidString)
                    }
                }
            }
        }
    }
    private func kindName(_ id:String)->String {kindNames[id] ?? String(localized:"trip.plan")}
}
