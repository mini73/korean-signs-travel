import SwiftUI
import TravelCore
import TravelInfrastructure

struct BookView: View {
    let composition: AppCompositionRoot
    @State private var model = BookModel()
    @State private var operation: Task<Void, Never>?
    @State private var confirming = false
    @State private var sharing = false
    @State private var settings = false
    @State private var sharePreview = false
    @State private var pendingFormat = BookOutputFormat.original
    @State private var pendingOptions = BookSharingOptions()
    @State private var zoom = false
    @State private var fullSize = false
    @State private var readingText = false
    @AccessibilityFocusState private var pageFocused: Bool

    var body: some View {
        GeometryReader { bounds in
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if model.input == nil { tripList }
                        else if model.total == 0 { Text("book.empty").accessibilityIdentifier("book.empty") }
                        else { page(height: max(180, bounds.size.height - 150)) }
                        if let error = model.error {
                            Text(LocalizedStringKey(error)).accessibilityIdentifier("book.error")
                            Button("storage.retry") { reload() }.disabled(model.busy).accessibilityIdentifier("book.retry")
                        }
                        evidence
                    }.padding(16).foregroundStyle(LearnInk.foreground)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }.accessibilityIdentifier("book.scroll")
                if model.input != nil && model.total > 0 {
                    pager.padding(.horizontal, 16).padding(.vertical, 6)
                    footer.padding(.horizontal, 16).padding(.vertical, 10).background(.regularMaterial)
                }
            }
        }
        .background { LearnLandscape() }
        .navigationTitle(Text(sharePreview ? "book.sharePreview" : "book"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(sharePreview)
        .onChange(of: model.index) { _, _ in readingText = false }
        .toolbar {
            if model.input != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { openSettings() } label: { Image(systemName: sharePreview ? "slider.horizontal.3" : "square.and.arrow.up") }
                        .accessibilityLabel(Text("book.outputSettings")).disabled(model.busy).accessibilityIdentifier("book.outputSettings")
                }
                ToolbarItem(placement: .topBarLeading) {
                    if sharePreview {
                        Button { sharePreview = false; model.format = .original; model.options = BookSharingOptions(); reload() } label: { Image(systemName: "chevron.left") }
                            .accessibilityLabel(Text("book.backToRecap")).disabled(model.busy).accessibilityIdentifier("book.backToRecap")
                    }
                }
            }
        }
        .preference(key: HarmonyNavigationBlocked.self, value: model.busy || confirming || sharing || settings || zoom)
        .task { await model.prepare(composition) }
        .task(id: "\(model.revision):\(model.index)") { await model.render(composition) }
        .onDisappear { operation?.cancel() }
        .alert("book.confirm", isPresented: $confirming) {
            Button("book.share") { sharing = true }.accessibilityIdentifier("book.confirmShare")
            Button("common.cancel", role: .cancel) {}
        } message: { Text(model.sharingSummary(locale: composition.displayLocale)) }
        .sheet(isPresented: $settings) { outputSettings }
        .sheet(isPresented: $sharing) { BookSystemShare(urls: model.urls) { error in if error { model.error = "book.shareError" }; sharing = false } }
        .fullScreenCover(isPresented: $zoom, onDismiss: { fullSize = false; pageFocused = true }) { enlargedPage }
    }

    private var tripList: some View {
        VStack(alignment: .leading, spacing: 16) {
            if model.ready && model.trips.isEmpty { Text("book.noCompleted").accessibilityIdentifier("empty.book") }
            if !model.ready && model.error == nil { ProgressView() }
            ForEach(model.trips, id: \.id) { trip in
                Button { model.format = .original; model.options = BookSharingOptions(); sharePreview = false; operation = Task { await model.open(trip.id, root: composition) } } label: {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 18) {
                            Rectangle().fill(LearnInk.ink.opacity(0.25)).frame(height: 2)
                            Text(trip.name).font(LearnInk.title(34)).fixedSize(horizontal: false, vertical: true)
                            Text("\(TravelDateDisplay.date(trip.startDate, locale: composition.displayLocale)) – \(TravelDateDisplay.date(trip.endDate, locale: composition.displayLocale))").font(LearnInk.body(13))
                            Spacer(minLength: 180)
                        }.padding(28).frame(maxWidth: .infinity, alignment: .leading)
                            .background {
                                Canvas { context, size in
                                    context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 245/255, green: 241/255, blue: 229/255)))
                                    for (x, y, color) in [(1.0,0.85,Color(red:189/255,green:202/255,blue:194/255)),(0.0,0.94,Color(red:129/255,green:148/255,blue:147/255)),(1.0,1.05,Color(red:71/255,green:87/255,blue:94/255)),(0.0,1.16,Color(red:38/255,green:48/255,blue:55/255))] {
                                        context.fill(Path(ellipseIn: CGRect(x: (x-1.6)*size.width, y: (y-0.4)*size.height, width: 3.2*size.width, height: 0.8*size.height)), with: .color(color))
                                    }
                                }
                            }.clipShape(UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 8, bottomTrailingRadius: 22, topTrailingRadius: 22))
                            .shadow(color: Color(red:154/255,green:166/255,blue:165/255), radius: 0, x: 5, y: 6)
                            .shadow(color: LearnInk.ink.opacity(0.2), radius: 14, y: 18)
                        Text("book.open").font(LearnInk.strong()).frame(maxWidth: .infinity, minHeight: 52).background(LearnInk.paper, in: Capsule()).padding(.top, 14)
                    }.foregroundStyle(LearnInk.ink).padding(.horizontal, 12).padding(.vertical, 16)
                }.buttonStyle(.plain).accessibilityIdentifier("book.trip." + trip.name)
            }
        }
    }

    @ViewBuilder private func page(height: CGFloat) -> some View {
        if let image = model.image {
            Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity).frame(maxHeight: height)
                .accessibilityLabel(Text("book.pageImage")).accessibilityIdentifier("book.page")
                .accessibilityFocused($pageFocused)
                .onTapGesture { zoom = true }
                .accessibilityAddTraits(.isButton)
                .simultaneousGesture(DragGesture(minimumDistance: 20).onEnded { value in
                    guard abs(value.translation.width) > 80, abs(value.translation.height) < 45 else { return }
                    model.move(value.translation.width < 0 ? 1 : -1)
                })
                .accessibilityAdjustableAction { direction in model.move(direction == .increment ? 1 : -1) }
            // The PNG is the visual page; its original text remains readable with large text and VoiceOver.
            if let page = model.current {
                VStack(alignment: .leading, spacing: 12) {
                    Button { readingText.toggle() } label: {
                        HStack {
                            Text(BookRenderer.heading(page, locale: composition.displayLocale)).font(LearnInk.strong()).accessibilityIdentifier("book.recordHeading")
                            Spacer(); Image(systemName: readingText ? "chevron.up" : "chevron.down")
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("book.readText")
                    if readingText { Text(page.text).font(LearnInk.body(18)).lineSpacing(6).fixedSize(horizontal: false, vertical: true).textSelection(.enabled).accessibilityIdentifier("book.readingText") }
                }.padding(16).foregroundStyle(LearnInk.ink).background(LearnInk.sheet, in: RoundedRectangle(cornerRadius: 18))
            }
        } else if model.error == nil { ProgressView() }
    }

    private var pager: some View {
        HStack(spacing: 8) {
            Button { model.move(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44).background(LearnInk.paper, in: Circle()) }
                .accessibilityLabel(Text("book.previous")).disabled(model.index == 0 || model.busy).accessibilityIdentifier("book.previous")
            Spacer(minLength: 0)
            Text("book.pageCount \(model.index + 1) \(model.total)").font(LearnInk.body(13)).padding(8).background(LearnInk.paper, in: Capsule()).accessibilityIdentifier("book.pageCount")
            Spacer(minLength: 0)
            Menu {
                Button("book.cover") { model.move(-model.index) }
                ForEach(Array(Set(model.pages.map { $0.date })).sorted(), id: \.self) { date in
                    Button(TravelDateDisplay.date(date, locale: composition.displayLocale)) { if let index = model.pages.firstIndex(where: { $0.date == date }) { model.move(index + 1 - model.index) } }
                }
            } label: { Image(systemName: "calendar").frame(width: 44, height: 44).background(LearnInk.paper, in: Circle()) }
                .accessibilityLabel(Text("book.jumpDate")).disabled(model.busy).accessibilityIdentifier("book.jumpDate")
            Button { model.move(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44).background(LearnInk.paper, in: Circle()) }
                .accessibilityLabel(Text("book.next")).disabled(model.index >= model.total - 1 || model.busy).accessibilityIdentifier("book.next")
        }.foregroundStyle(LearnInk.ink)
    }

    @ViewBuilder private var footer: some View {
        if model.busy {
            HStack { ProgressView(); Button("common.cancel") { operation?.cancel() }.buttonStyle(LearnActionStyle(primary: false)).accessibilityIdentifier("book.cancel") }
        } else if sharePreview {
            Button { operation = Task { if await model.export(composition) { confirming = true } } } label: { Label("book.export", systemImage: "square.and.arrow.down") }
                .buttonStyle(LearnActionStyle(primary: false)).accessibilityIdentifier("book.export")
        } else {
            Button { openSettings() } label: { Label("book.share", systemImage: "square.and.arrow.up") }
                .buttonStyle(LearnActionStyle(primary: false)).accessibilityIdentifier("book.shareSettings")
        }
    }

    private var outputSettings: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Picker("book.format", selection: $pendingFormat) {
                        Text("book.original").tag(BookOutputFormat.original)
                        Text("book.story").tag(BookOutputFormat.story)
                        Text("book.feed").tag(BookOutputFormat.feed)
                    }.pickerStyle(.segmented).accessibilityIdentifier("book.format")
                    Text("\(pendingFormat.width) × \(pendingFormat.height) · PNG").font(LearnInk.body(14))
                    Toggle("book.photos", isOn: $pendingOptions.photos).accessibilityIdentifier("book.includePhotos")
                    Toggle("book.text", isOn: $pendingOptions.text).accessibilityIdentifier("book.includeText")
                    Toggle("book.store", isOn: $pendingOptions.storeName).accessibilityIdentifier("book.includeStore")
                    Toggle("book.address", isOn: $pendingOptions.address).accessibilityIdentifier("book.includeAddress")
                    Text("book.noMemo").font(LearnInk.body(13))
                }.padding(24)
            }.background(LearnInk.paper)
                .safeAreaInset(edge: .bottom) {
                    Button("book.preview") {
                        model.format = pendingFormat; model.options = pendingOptions; settings = false; sharePreview = true; reload()
                    }.buttonStyle(LearnActionStyle(primary: false)).padding(16).background(LearnInk.paper).accessibilityIdentifier("book.preview")
                }
                .navigationTitle(Text("book.outputSettings")).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { settings = false } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }.accessibilityLabel(Text("common.cancel")).accessibilityIdentifier("book.settings.close") } }
        }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }

    private var enlargedPage: some View {
        NavigationStack {
            GeometryReader { bounds in
                ScrollView([.horizontal, .vertical]) {
                    if let image = model.image {
                        Image(uiImage: image).resizable().scaledToFit().frame(width: fullSize ? max(720, bounds.size.width) : bounds.size.width)
                            .accessibilityLabel(Text("book.pageImage"))
                    }
                }
            }.background(LearnInk.paper)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button { fullSize.toggle() } label: { Image(systemName: fullSize ? "minus.magnifyingglass" : "plus.magnifyingglass").frame(width: 44, height: 44) }.accessibilityLabel(Text("book.zoomSize")) }
                    ToolbarItem(placement: .topBarTrailing) { Button { zoom = false } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }.accessibilityLabel(Text("book.closeZoom")).accessibilityIdentifier("book.zoom.close") }
                }
        }
    }

    @ViewBuilder private var evidence: some View {
        if !model.exportVerified.isEmpty { Text(model.exportVerified).font(LearnInk.body(13)).accessibilityIdentifier("book.exportVerified") }
        #if DEBUG
        if !model.exportEvidence.isEmpty { Text(model.exportEvidence).font(.system(size: 1)).frame(height: 1).opacity(0.01).accessibilityIdentifier("book.exportEvidence") }
        if !model.digest.isEmpty { Text(model.digest).font(.system(size: 1)).frame(height: 1).opacity(0.01).accessibilityIdentifier("book.digest") }
        if !model.previewDigest.isEmpty { Text(model.previewDigest).font(.system(size: 1)).frame(height: 1).opacity(0.01).accessibilityIdentifier("book.previewDigest") }
        if let file = model.urls.first { Text(file.deletingLastPathComponent().path).font(.system(size: 1)).frame(height: 1).opacity(0.01).accessibilityIdentifier("book.exportPath") }
        #endif
    }
    private func openSettings() { pendingFormat = model.format; pendingOptions = model.options; settings = true }
    private func reload() {
        guard !model.busy else { return }
        operation?.cancel()
        operation = Task { if let id = model.input?.trip.id { await model.open(id, root: composition) } else { await model.prepare(composition) } }
    }
}

private struct BookSystemShare: UIViewControllerRepresentable {
    let urls: [URL]
    let finished: (Bool) -> Void
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: urls, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, error in DispatchQueue.main.async { finished(error != nil) } }
        return controller
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
