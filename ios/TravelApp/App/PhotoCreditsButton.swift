import SwiftUI
import TravelInfrastructure

struct PhotoCreditsButton: View {
    let credits: ContentCredits
    @State private var presented=false
    var body: some View {
        Button {presented=true} label: {Image(systemName:"info.circle").frame(minWidth:44,minHeight:44)}
            .accessibilityLabel(Text("content.photoCredits")).accessibilityIdentifier("content.photoCredits")
            .sheet(isPresented:$presented) {
                NavigationStack {
                    List {
                        Text(credits.author).textSelection(.enabled)
                        if let url=credits.licenseURL {Link(credits.license,destination:url)} else {Text(credits.license)}
                        Link("content.originalSource",destination:credits.sourceURL)
                        Text(credits.changes).font(.caption)
                    }
                    .foregroundStyle(.primary)
                    .navigationTitle(Text("content.photoCredits"))
                    .toolbar {Button {presented=false} label:{Image(systemName:"xmark").frame(minWidth:44,minHeight:44)}.accessibilityLabel(Text("learning.zoom.close")).accessibilityIdentifier("content.photoCredits.close")}
                }
            }
    }
}
