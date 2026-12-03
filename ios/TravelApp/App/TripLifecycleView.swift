import SwiftUI
import TravelCore

struct TripLifecycleView:View {
    let composition:AppCompositionRoot
    let trip:Trip
    @State private var confirming=false
    @State private var extending=false
    @State private var end=Date()
    private var model:TravelModel {composition.travelSession}
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            if let completed=trip.completedAt {
                Text("trip.completed").accessibilityIdentifier("trip.completed.\(trip.name)")
                Text((trip.timeZoneID.flatMap(TimeZone.init(identifier:)) ?? TimeZone(secondsFromGMT:0)!).identifier).font(.caption)
                HStack {Text("trip.completedAt");Text(completed.date,style:.date);Text(completed.date,style:.time)}
                    .environment(\.timeZone,trip.timeZoneID.flatMap(TimeZone.init(identifier:)) ?? TimeZone(secondsFromGMT:0)!)
                Text("trip.completedRecords").font(.caption)
            } else {
                if (try? trip.shouldOfferRecap(at:composition.now())) == true {Text("trip.recapNotice").accessibilityIdentifier("trip.recapNotice.\(trip.name)")}
                HStack {
                    Button("trip.complete") {confirming=true}.accessibilityIdentifier("trip.complete.\(trip.name)")
                    Button("trip.extend") {if let next=try? trip.endDate.adding(days:1) {end=next.pickerDate;extending=true}}.accessibilityIdentifier("trip.extend.\(trip.name)").disabled((try? trip.endDate.adding(days:1)) == nil)
                }.disabled(model.busy || model.hasPendingCatalog)
            }
        }
        .alert("trip.completeTitle",isPresented:$confirming) {
            Button("trip.complete") {Task {await model.completeTrip(trip.id,root:composition)}}
            Button("common.cancel",role:.cancel) {}
        } message:{Text("trip.completeMessage")}
        .sheet(isPresented:$extending) {
            NavigationStack {Form {
                DatePicker("trip.end",selection:$end,in:((try? trip.endDate.adding(days:1)) ?? trip.endDate).pickerDate...,displayedComponents:.date).disabled(model.busy || model.hasPendingCatalog)
                if let error=model.error {Text(LocalizedStringKey(error))}
                Button(model.hasPendingCatalog ? "storage.retry":"trip.extend") {Task {
                    if model.hasPendingCatalog {await model.retry(composition);if !model.hasPendingCatalog {extending=false}}
                    else if let date=try? LocalDate.fromPicker(end),await model.extendTrip(trip.id,to:date,root:composition) {extending=false}
                }}.accessibilityIdentifier("trip.extendConfirm").disabled(model.busy)
                Button("common.cancel") {extending=false}.disabled(model.busy || model.hasPendingCatalog)
            }.environment(\.timeZone,TimeZone(secondsFromGMT:0)!).navigationTitle(Text("trip.extend"))}.interactiveDismissDisabled(model.busy || model.hasPendingCatalog)
        }
    }
}
