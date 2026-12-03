import SwiftUI
import TravelCore
import TravelInfrastructure

struct NotificationSettingsView:View {
    let composition:AppCompositionRoot
    @State private var visits=false
    @State private var evening=false
    @State private var time=""
    @State private var saved=false
    @State private var invalid=false
    @Environment(\.dismiss) private var dismiss
    private var model:NotificationModel {composition.notificationSession}
    var body:some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("notifications.visits",isOn:$visits).accessibilityIdentifier("notifications.visits")
                    TextField("HH:mm",text:$time).keyboardType(.numbersAndPunctuation).accessibilityLabel(Text("notifications.time")).accessibilityIdentifier("notifications.time")
                    Toggle("notifications.evening",isOn:$evening).disabled((try? LocalTime(time)) == nil && !evening).accessibilityIdentifier("notifications.evening")
                    Text("notifications.localTime")
                }.disabled(!model.ready || model.saving || model.hasPendingSave)
                if invalid {Text("notifications.invalidTime")}
                if let error=model.saveError {Text(LocalizedStringKey(error)).accessibilityIdentifier("notifications.saveError")}
                Button(model.hasPendingSave ? "storage.retry":"notifications.save") {Task {
                    do {
                        let candidate=try NotificationSettings(visitsEnabled:visits,eveningEnabled:evening,eveningTime:time.isEmpty ? nil:LocalTime(time))
                        invalid=false;saved=await model.save(candidate,root:composition)
                    } catch {invalid=true;saved=false}
                }}.disabled(!model.ready || model.saving).accessibilityIdentifier("notifications.save")
                if saved {Text("notifications.saved").accessibilityIdentifier("notifications.saved")}
                if !model.ready {Button("storage.retry") {Task {await model.prepare(composition);loadFields()}}}
                Section {
                    #if DEBUG
                    if ProcessInfo.processInfo.environment["KST_UI_TEST_REAL_NOTIFICATIONS"] == "1",Bundle.main.bundleIdentifier?.hasSuffix(".notificationtests") == true,UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil {Text("OS notification service").accessibilityIdentifier("notifications.realService")}
                    #endif
                    Text(LocalizedStringKey("notifications."+model.authorization.rawValue)).accessibilityIdentifier("notifications."+model.authorization.rawValue)
                    if model.authorization == .notDetermined {
                        Button("notifications.allow") {Task {await model.requestPermission(composition)}}.disabled(model.saving).accessibilityIdentifier("notifications.allow")
                    }
                    if model.authorization == .denied,let url=URL(string:UIApplication.openSettingsURLString) {Link("notifications.systemSettings",destination:url)}
                    if let error=model.error {Text(LocalizedStringKey(error)).accessibilityIdentifier("notifications.scheduleError")}
                    if let result=model.result {
                        Text("notifications.count \(result.scheduled)").accessibilityIdentifier("notifications.count")
                        if result.deferred>0 {Text("notifications.deferred \(result.deferred)");if let through=result.through {Text(through.date,style:.date);Text(through.date,style:.time)};Text("notifications.reopen")}
                    }
                    ForEach(Array(model.issues.enumerated()),id:\.offset) {_,issue in
                        switch issue {
                        case .missingTimeZone(let id):Text("notifications.missingZone \(tripName(id))")
                        case .invalidLocalTime(let id,let date,let time):Text("notifications.invalidLocal \(tripName(id)) \(TravelDateDisplay.date(date, locale: composition.displayLocale)) \(TravelDateDisplay.time(time, locale: composition.displayLocale))")
                        }
                    }
                    Button("storage.retry") {Task {await model.refresh(composition)}}.disabled(model.refreshing).accessibilityIdentifier("notifications.retry")
                }
            }.navigationTitle(Text("notifications.title"))
                .toolbar {ToolbarItem(placement:.topBarLeading) {Button("common.back") {dismiss()}.accessibilityIdentifier("notifications.close")}}
        }
        .task {await model.prepare(composition);loadFields();await model.refresh(composition)}
        .onChange(of:model.ready) {_,ready in if ready {loadFields()}}
        .onChange(of:visits) {_,_ in saved=false}.onChange(of:evening) {_,_ in saved=false}.onChange(of:time) {_,_ in saved=false}
    }
    private func loadFields() {visits=model.settings.visitsEnabled;evening=model.settings.eveningEnabled;time=model.settings.eveningTime?.description ?? ""}
    private func tripName(_ id:UUID)->String {composition.travelSession.catalog.trips.first{$0.id == id}?.name ?? String(localized:"trip")}
}
