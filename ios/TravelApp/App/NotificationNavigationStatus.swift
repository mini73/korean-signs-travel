import SwiftUI

struct NotificationNavigationStatus:View {
    let composition:AppCompositionRoot
    var body:some View {
        if hasContent {
        VStack {
            if let error=composition.notificationNavigation.error {
                Text(LocalizedStringKey(error)).accessibilityIdentifier(error)
                if composition.notificationNavigation.pending != nil {Button("storage.retry") {Task {await composition.notificationNavigation.open(composition)}}.accessibilityIdentifier("notifications.openRetry")}
            }
            #if DEBUG
            if UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,
               let raw=ProcessInfo.processInfo.environment["KST_UI_TEST_NOTIFICATION_PAYLOAD"],let data=Data(base64Encoded:raw) {
                Button("Simulate notification tap") {composition.notificationNavigation.receive(data)}.accessibilityIdentifier("notifications.testTap")
            }
            #endif
        }.font(.footnote).frame(maxWidth:.infinity).background(.background)
        }
    }
    private var hasContent: Bool {
        if composition.notificationNavigation.error != nil { return true }
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        return UUID(uuidString: env["KST_UI_TEST_STORAGE_ID"] ?? "") != nil
            && env["KST_UI_TEST_NOTIFICATION_PAYLOAD"].flatMap { Data(base64Encoded: $0) } != nil
        #else
        return false
        #endif
    }
}
