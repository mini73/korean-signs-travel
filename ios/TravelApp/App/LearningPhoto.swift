import SwiftUI
import TravelCore
import TravelInfrastructure

struct LearningPhoto: View {
    let image: UIImage
    let focus: ContentManifest.Focus
    let identifier: String
    var inkRing = false
    var body: some View {
        GeometryReader { bounds in
            let scale = min(bounds.size.width / image.size.width, bounds.size.height / image.size.height)
            let width = image.size.width * scale, height = image.size.height * scale
            Image(uiImage: image).resizable().scaledToFit()
                .frame(width: width, height: height)
                .overlay {
                    Group {
                        if inkRing { Ellipse().stroke(Color(red: 0.74, green: 0.20, blue: 0.17), lineWidth: 3) }
                        else { Rectangle().stroke(.primary, style: StrokeStyle(lineWidth: 2, dash: [5, 3])) }
                    }
                        .frame(width: width * focus.width, height: height * focus.height)
                        .position(x: width * (focus.x + focus.width / 2), y: height * (focus.y + focus.height / 2))
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel(Text("learning.photo"))
                .accessibilityIdentifier(identifier)
        }
    }
}

struct LearningPhotoZoom: View {
    let image: UIImage
    let focus: ContentManifest.Focus
    var credits: ContentCredits? = nil
    @State private var scale = 1.0
    @GestureState private var magnification = 1.0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    private var displayedScale: Double { min(4, max(1, scale * magnification)) }

    var body: some View {
        NavigationStack {
            GeometryReader { bounds in
                ScrollView([.horizontal, .vertical]) {
                    LearningPhoto(image: image, focus: focus, identifier: "learning.zoom.photo")
                        .frame(width: bounds.size.width * displayedScale, height: bounds.size.height * displayedScale)
                        .accessibilityValue(Text(displayedScale,format:.percent))
                        .gesture(MagnificationGesture().updating($magnification) { value, state, _ in state = value }
                            .onEnded { value in scale = min(4, max(1, scale * value)) })
                }
            }
            .safeAreaInset(edge: .bottom) { zoomControls.padding() }
            .navigationTitle(Text("learning.zoom"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let credits { PhotoCreditsButton(credits:credits) }
                Button { dismiss() } label: {
                    Label("learning.zoom.close",systemImage:"xmark").labelStyle(.iconOnly)
                }.accessibilityIdentifier("learning.zoom.close")
            }
        }
    }

    private var opaqueControls:Bool {
        #if DEBUG
        if UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,
           ProcessInfo.processInfo.environment["KST_UI_TEST_OPAQUE_PHOTO_CONTROLS"] == "1" {return true}
        #endif
        return reduceTransparency || contrast == .increased
    }
    @ViewBuilder private var zoomControls:some View {
        if #available(iOS 26.0,*), !opaqueControls {
            controlLayout.glassEffect(.regular,in:RoundedRectangle(cornerRadius:20))
        } else {
            controlLayout.background(Color(uiColor:.secondarySystemBackground),in:RoundedRectangle(cornerRadius:20))
                .overlay {RoundedRectangle(cornerRadius:20).stroke(.primary.opacity(0.4),lineWidth:1).allowsHitTesting(false).accessibilityHidden(true)}
        }
    }
    private var controlLayout:some View {
        ViewThatFits(in:.horizontal) {
            HStack(spacing:12) {zoomButtons}.fixedSize(horizontal:true,vertical:false)
            VStack(spacing:12) {zoomButtons}
        }.buttonStyle(.plain).foregroundStyle(.primary).padding(8)
    }
    @ViewBuilder private var zoomButtons:some View {
        Button { scale=max(1,scale-1) } label: {
            Text("learning.zoom.out").padding(.horizontal,12).frame(minWidth:44,minHeight:44).contentShape(Rectangle())
        }.disabled(scale<=1).opacity(scale<=1 ? 0.45:1).accessibilityIdentifier("learning.zoom.out")
        Button { scale=min(4,scale+1) } label: {
            Text("learning.zoom.in").padding(.horizontal,12).frame(minWidth:44,minHeight:44).contentShape(Rectangle())
        }.disabled(scale>=4).opacity(scale>=4 ? 0.45:1).accessibilityIdentifier("learning.zoom.in")
    }
}
