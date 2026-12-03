import SwiftUI
import TravelCore

@MainActor
struct LearningView: View {
    let composition: AppCompositionRoot
    @State private var state: LearningSnapshot?
    @State private var unavailableCount=0
    @State private var entering=false
    @State private var flashRaised=false
    @State private var revealPulse=false
    @State private var nudge=false
    @State private var undoOffset:CGFloat=0
    @State private var cards: [LearningCard] = []
    @State private var busy = false
    @State private var failed = false
    @State private var pending = false
    @State private var zoomed = false
    @State private var collectionFilter: String?
    @State private var showCollection = false
    @State private var search = ""
    @State private var inspected: LearningCard?
    @State private var exitOffset: CGFloat = 0
    @State private var cardWidth: CGFloat = 300
    @State private var thresholdReached = false
    @State private var ratingFlash: SelfRating?
    @State private var flashGeneration=0
    @State private var noCardsDue = false
    @State private var showSettings = false
    @State private var confirmReset = false
    @State private var requestCycleAfterSettings = false
    @State private var contentIssue = false
    @State private var translationsExcluded = false
    @State private var planSource:LearningPlanSource?
    @State private var showPlan=false
    @State private var dismissedResultID: UUID?
    @State private var drag: CGSize = .zero
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var engine: LearningEngine? { composition.learningEngine }
    private var current: LearningCard? { cards.first { $0.signID == state?.document.run?.currentID } }

    var body: some View {
        GeometryReader { bounds in
            ScrollView {
                VStack(spacing: 12) {
                    if composition.usesTestContent && !composition.previewsCandidateContent { Text("learning.testContent").font(.caption).foregroundStyle(.secondary) }
                    if state?.document.clockMovedBack == true { Text("learning.clockChanged").accessibilityIdentifier("learning.clockWarning") }
                    if unavailableCount > 0 {Text("learning.unavailableCount \(unavailableCount)").font(.caption).accessibilityIdentifier("learning.unavailableCount")}
                    if contentIssue { Text("learning.contentUnavailable") }
                    if translationsExcluded { Text("learning.translationsExcluded") }
                    if let current {
                        sessionProgress
                        card(current, height: bounds.size.height)
                        if let source = try? composition.planSource(signID: current.signID) {
                            Button("trip.addFromLearn") { planSource = source; showPlan = true }.frame(minHeight: 44).accessibilityIdentifier("learning.addPlan").disabled(busy || pending)
                                .foregroundStyle(LearnInk.ink).padding(.horizontal).background(LearnInk.paper, in: Capsule())
                        }
                        saveStatus
                        if state?.document.run?.revealed == true {
                            HStack(spacing: 12) {
                                ratingButton(.again, key: "learning.again", symbol: "arrow.counterclockwise")
                                ratingButton(.know, key: "learning.know", symbol: "checkmark")
                            }
                        }
                        VStack(spacing: 6) {
                            HStack {
                                if let eventID = state?.document.undo?.eventID, let engine {
                                    Button { perform { try await engine.undo(eventID: eventID) } } label: {
                                        Label("learning.undo", systemImage: "arrow.uturn.backward")
                                        if let previous = cards.first(where: { $0.signID == state?.document.undo?.previousRun.currentID }) {
                                            if let image = composition.photoImage(for: previous) {
                                                Image(uiImage:image).resizable().scaledToFit().frame(width:36,height:36).accessibilityHidden(true)
                                            }
                                            Text(previous.korean).font(.caption).lineLimit(1)
                                        }
                                    }.frame(minHeight: 44).accessibilityIdentifier("learning.undo").accessibilityValue(state?.document.undo?.previousRun.currentID ?? "").disabled(busy || pending)
                                }
                                Spacer()
                                Button { zoomed = true } label: { Image(systemName: "arrow.up.left.and.arrow.down.right").frame(width: 44, height: 44) }
                                    .accessibilityLabel(Text("learning.zoom")).accessibilityIdentifier("learning.zoom").disabled(busy || pending)
                            }
                        }.foregroundStyle(LearnInk.ink).padding(8).background(LearnInk.paper.opacity(0.96), in: RoundedRectangle(cornerRadius: 28))
                    } else if state?.document.run?.currentID != nil {
                        Text("learning.currentUnavailable")
                    } else if cards.isEmpty {
                        Text("empty.learn").accessibilityIdentifier("empty.learn")
                        saveStatus
                    } else if let document = state?.document, let run = document.run, dismissedResultID != run.id {
                        LearningResultView(document: document, cards: cards) { dismissedResultID = run.id }
                            .disabled(busy || pending)
                        saveStatus
                    } else {
                        Text("learning.headline").font(LearnInk.title(32)).frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(LearnInk.foreground)
                        learnHome
                        saveStatus
                        if noCardsDue { Text("learning.noCardsDue") }
                    }

                    if let credited = cards.first(where: { (try? composition.pronunciationURL(signID:$0.signID)) != nil }) {
                        audioCredit(for: credited.signID).frame(maxWidth:.infinity).padding(.top,12)
                            .foregroundStyle(LearnInk.paper)
                    }
                }
                .padding(18)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity, minHeight: bounds.size.height, alignment: .center)
            }.background { LearnLandscape() }
        }
        .frame(width: verificationViewport?.width, height: verificationViewport?.height)
        .preference(key:HarmonyNavigationBlocked.self,value:busy || zoomed || showSettings || confirmReset || showCollection)
        .navigationTitle(Text("learn"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented:$showPlan) {TripView(composition:composition,source:planSource)}
        .toolbar {
            Button { showSettings = true } label: { Image(systemName: "slider.horizontal.3").frame(minWidth: 44, minHeight: 44) }.accessibilityLabel(Text("learning.settings")).accessibilityIdentifier("learning.settings").disabled(busy || pending)
            Button { dismiss() } label: { Image(systemName: "xmark").frame(minWidth: 44, minHeight: 44) }
                .accessibilityLabel(Text("learning.leave"))
                .accessibilityIdentifier("learning.leave").disabled(busy)
        }
        .navigationBarBackButtonHidden(busy)
        .task { await load() }
        .sheet(isPresented: $showCollection) { collection }
        .sheet(isPresented: $zoomed) {
            if let current, let image = composition.photoImage(for: current) {
                LearningPhotoZoom(image: image, focus: current.focus, credits: composition.photoCredits(signID:current.signID))
            } else { Text("learning.photoUnavailable") }
        }
        .sheet(isPresented: $showSettings, onDismiss: {
            if requestCycleAfterSettings { requestCycleAfterSettings = false; confirmReset = true }
        }) { settings }
            .alert("learning.cycleConfirm", isPresented: $confirmReset) {
                Button("learning.cancel", role: .cancel) {}.accessibilityIdentifier("learning.reset.cancel")
                Button("learning.startAgain") {
                    if let engine { perform { let result = try await engine.startNewCycle(eligibleIDs: cards.map(\.signID)); showSettings = false; return result } }
                }.accessibilityIdentifier("learning.reset.confirm")
            } message: { Text("learning.cycleScope") }
    }

    @ViewBuilder
    private func audioCredit(for signID: String) -> some View {
        if composition.previewsCandidateContent, (try? composition.pronunciationURL(signID: signID)) != nil {
            Text("learning.audioCredit").font(.caption).multilineTextAlignment(.center)
                .foregroundStyle(LearnInk.paper).tint(LearnInk.paper)
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("learning.audioCredit")
        }
    }

    private var verificationViewport: CGSize? {
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if UUID(uuidString: environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,
           let size = environment["KST_UI_TEST_LEARN_SIZE"],
           let width = Double(size.split(separator: "x").first ?? ""),
           let height = Double(size.split(separator: "x").last ?? ""),
           ["320x480", "375x560", "390x720"].contains(size) { return CGSize(width: width, height: height) }
        #endif
        return nil
    }

    private var latest: [String: SelfRating] {
        guard let document = state?.document else { return [:] }
        return document.events.filter { !$0.cancelled && $0.sequence > document.cycleStartAfterSequence }
            .reduce(into: [:]) { $0[$1.signID] = $1.value }
    }
    private func matches(_ card: LearningCard, filter: String?) -> Bool {
        switch filter {
        case "know": return latest[card.signID] == .know
        case "again": return latest[card.signID] == .again
        case "new": return latest[card.signID] == nil
        default: return true
        }
    }
    private var learnHome: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("learning.yourSigns").font(LearnInk.strong(12))
                Spacer()
                Button { collectionFilter = nil; showCollection = true } label: { Label("learning.allSigns", systemImage: "square.grid.2x2").font(LearnInk.strong(14)) }.frame(minHeight: 44)
            }
            HStack(spacing: 8) {
                statusButton("know", title: "learning.known", symbol: "checkmark")
                statusButton("again", title: "learning.again", symbol: "arrow.counterclockwise")
                statusButton("new", title: "learning.new", symbol: "circle")
            }
            Divider().overlay(LearnInk.paper.opacity(0.3))
            let queue = (try? state?.document.nextBasicQueue(eligibleIDs: cards.map(\.signID))) ?? []
            let count = queue.count
            HStack(spacing: 18) {
                nextCardPreview(cards.first { $0.signID == queue.first })
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(count, format: .number).font(LearnInk.title(44))
                        Text("learning.cardsUnit").font(LearnInk.strong(15))
                    }.accessibilityElement(children: .ignore).accessibilityLabel(Text("learning.cardCount \(count)")).accessibilityIdentifier("learning.nextCount")
                    HStack(spacing: 5) { ForEach(0..<count, id: \.self) { _ in RoundedRectangle(cornerRadius: 2).stroke(lineWidth: 1).frame(width: 9, height: 9) } }.accessibilityHidden(true)
                }
            }
            if state?.document.canStartNewCycle(eligibleIDs: cards.map(\.signID)) == true {
                Button("learning.startAgain") { confirmReset = true }.accessibilityIdentifier("learning.startAgain").buttonStyle(LearnActionStyle()).disabled(busy || pending)
            } else {
                Button("learning.start") {
                    guard let engine else { return }
                    perform { try await engine.start(eligibleIDs: cards.map(\.signID), locale: state?.document.locale ?? "en") }
                }.accessibilityIdentifier("learning.start").buttonStyle(LearnActionStyle()).disabled(busy || pending || count == 0)
            }
        }.padding(18).foregroundStyle(LearnInk.paper).background(LearnInk.veil, in: RoundedRectangle(cornerRadius: 28))
            .shadow(color:LearnInk.ink.opacity(0.15),radius:15,y:12)
    }
    private func nextCardPreview(_ card: LearningCard?) -> some View {
        ZStack {
            ForEach([2, 1, 0], id: \.self) { layer in
                RoundedRectangle(cornerRadius: 12).fill(LearnInk.paper)
                    .overlay { if layer == 0, let card { Text(card.korean).font(LearnInk.strong(15)).foregroundStyle(LearnInk.ink).padding(8) } }
                    .overlay { RoundedRectangle(cornerRadius: 12).stroke(LearnInk.ink.opacity(0.15), lineWidth: 1) }
                    .shadow(color: LearnInk.ink.opacity(0.14), radius: 6, y: 4)
                    .opacity(1 - Double(layer) * 0.15)
                    .rotationEffect(.degrees(Double(layer) * 2))
                    .offset(x: CGFloat(layer) * 4, y: CGFloat(layer) * 4)
            }
        }.frame(width: 92, height: 112).accessibilityElement(children: .ignore)
            .accessibilityLabel(card?.korean ?? "").accessibilityIdentifier("learning.nextCard")
    }
    private func statusButton(_ filter: String, title: LocalizedStringKey, symbol: String) -> some View {
        let count = cards.filter { matches($0, filter: filter) }.count
        return Button { collectionFilter = filter; showCollection = true } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack { Image(systemName: symbol); Spacer(minLength: 0); Image(systemName: "chevron.right").opacity(0.6) }.font(.system(size: 13))
                Text(count, format: .number).font(LearnInk.title(30))
                Text(title).font(LearnInk.strong(12.5)).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading).padding(10)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(.plain).accessibilityLabel(Text(title)).accessibilityValue(String(count)).accessibilityIdentifier("learning.status.\(filter)")
    }
    private var sessionProgress: some View {
        let summary = state?.document.summary
        let total = (summary?.evaluations ?? 0) + (state?.document.run?.queue.count ?? 0)
        return VStack(spacing: 8) {
            Text("\(summary?.evaluations ?? 0) / \(total)").monospacedDigit()
            ProgressView(value: Double(summary?.evaluations ?? 0), total: Double(max(1, total))).tint(LearnInk.ink)
            HStack {
                Label { Text(summary?.again ?? 0, format: .number).accessibilityIdentifier("learning.tally.again") } icon: { Image(systemName: "arrow.counterclockwise") }
                Spacer()
                if let ratingFlash { Text("+1").foregroundStyle(ratingFlash == .know ? LearnInk.known:LearnInk.again)
                    .offset(y:reduceMotion ? 0:(flashRaised ? -16:6)).scaleEffect(reduceMotion ? 1:(flashRaised ? 1.1:0.6)).opacity(reduceMotion ? 1:(flashRaised ? 0:1))
                    .id(flashGeneration).task { await animateRatingFlash() }.accessibilityHidden(true) }
                Spacer()
                Label { Text(summary?.know ?? 0, format: .number).accessibilityIdentifier("learning.tally.know") } icon: { Image(systemName: "checkmark") }
            }
            if state?.document.run?.policyVersion == 1 { Text("learning.olderSession").font(.caption) }
        }.font(.headline).padding(10).foregroundStyle(LearnInk.ink).background(LearnInk.paper, in: RoundedRectangle(cornerRadius: 18))
    }
    private func animateRatingFlash() async {
        flashRaised = false
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.9)) { flashRaised = true }
        do {
            try await Task.sleep(for: .milliseconds(900))
            ratingFlash = nil
        } catch { /* A newer rating or screen exit cancels the old feedback. */ }
    }
    @ViewBuilder private var saveStatus: some View {
        if failed {
            VStack(spacing: 8) {
                Label("learning.saveFailed", systemImage: "exclamationmark.circle").accessibilityIdentifier("learning.error")
                Button("storage.retry") {
                    if pending, let engine { perform { try await engine.retry() } }
                    else { Task { await load() } }
                }.frame(minHeight: 44).accessibilityIdentifier("learning.retry")
            }.padding(12).foregroundStyle(LearnInk.ink).background(LearnInk.paper, in: RoundedRectangle(cornerRadius: 16))
        }
        if busy { ProgressView().accessibilityLabel(Text("storage.opening")) }
    }
    private func ratingButton(_ rating: SelfRating, key: LocalizedStringKey, symbol: String) -> some View {
        Button { rate(rating) } label: { Label(key, systemImage: symbol).fixedSize(horizontal: false, vertical: true) }
            .buttonStyle(LearnActionStyle(primary: false))
            .overlay { RoundedRectangle(cornerRadius: 22).stroke(rating == .know ? LearnInk.known : LearnInk.again, lineWidth: thresholdReached && ((drag.width > 0) == (rating == .know)) ? 4 : 1).allowsHitTesting(false) }
            .accessibilityIdentifier(rating == .know ? "learning.rate.know" : "learning.rate.again")
            .disabled(busy || pending || zoomed)
    }
    private func card(_ value: LearningCard, height: CGFloat) -> some View {
        let revealed = state?.document.run?.revealed == true
        return VStack(spacing: 14) {
            HStack(spacing: 8) {
                Text(value.korean).font(LearnInk.title(24)).frame(maxWidth: .infinity).accessibilityIdentifier("learning.korean")
                PronunciationButton(composition: composition, signID: value.signID, autoplay: true,
                    playbackEnabled: !zoomed && !showSettings && !showCollection && !showPlan)
                    .id(value.signID)
            }
            if let image = composition.photoImage(for: value) {
                LearningPhoto(image: image, focus: value.focus, identifier: "learning.photo", inkRing: true)
                    .frame(height: max(100, min(revealed ? 200 : 320, height * (revealed ? 0.24 : 0.42))))
            } else { Text("learning.photoUnavailable") }
            if revealed {
                Text(value.meaning).font(LearnInk.title(24)).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("learning.meaning")
                Text(value.context).fixedSize(horizontal: false, vertical: true)
            } else {
                Circle().stroke(LearnInk.ink.opacity(0.6),lineWidth:2).frame(width:24,height:24)
                    .scaleEffect(reduceMotion ? 1:(revealPulse ? 1.35:1)).opacity(reduceMotion ? 1:(revealPulse ? 0.35:1)).frame(height:44)
                    .onAppear {revealPulse=false;if !reduceMotion {withAnimation(.easeInOut(duration:0.9).repeatForever(autoreverses:true)) {revealPulse=true}}}
                    .accessibilityLabel(Text("learning.revealHint"))
            }
        }
        .padding(14).frame(maxWidth: .infinity).foregroundStyle(LearnInk.ink)
        .background(LearnInk.paper, in: RoundedRectangle(cornerRadius: 26))
        .shadow(color: LearnInk.ink.opacity(0.16), radius: 16, y: 8)
        .overlay { RoundedRectangle(cornerRadius: 26).stroke(thresholdReached ? (drag.width > 0 ? LearnInk.known : LearnInk.again) : .clear, lineWidth: 4).allowsHitTesting(false) }
        .offset(x: reduceMotion ? 0 : drag.width + exitOffset + undoOffset + (nudge ? 5:0),y: reduceMotion || !entering ? 0 : 14)
        .scaleEffect(reduceMotion || !entering ? 1 : 0.95)
        .opacity(reduceMotion ? 1 : (exitOffset != 0 ? 0.2 : (entering ? 0.9:1)))
        .rotationEffect(.degrees(reduceMotion ? 0 : Double(drag.width / 18 + (exitOffset == 0 ? 0:(exitOffset > 0 ? 22:-22)) + (undoOffset == 0 ? 0:(undoOffset > 0 ? 20:-20)))))
        .background { GeometryReader { geometry in Color.clear.onAppear { cardWidth = geometry.size.width }.onChange(of: geometry.size.width) { _, width in cardWidth = width } } }
        .contentShape(Rectangle()).onTapGesture { reveal() }
        .simultaneousGesture(DragGesture(minimumDistance: 20)
            .onChanged { gesture in
                guard !busy, !pending, !zoomed else { return }
                if abs(gesture.translation.width) > abs(gesture.translation.height) { drag = gesture.translation }
                let reached = LearningSwipe.rating(dx: gesture.translation.width, dy: gesture.translation.height, width: cardWidth, cancelled: false, revealed: revealed, zoomed: zoomed) != nil
                if reached && !thresholdReached && !busy && !pending { UISelectionFeedbackGenerator().selectionChanged() }
                thresholdReached = reached
            }.onEnded { gesture in
                thresholdReached = false
                if !revealed && abs(gesture.translation.width)>cardWidth*0.25 {shakeUnrevealed()}
                if !busy, !pending, let rating = LearningSwipe.rating(dx: gesture.translation.width, dy: gesture.translation.height, width: cardWidth, cancelled: false, revealed: revealed, zoomed: zoomed) { rate(rating) }
                else { withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82)) { drag = .zero } }
            })
        .onChange(of: drag) { _, value in if value == .zero { thresholdReached = false } }
        .accessibilityElement(children: .contain).accessibilityIdentifier("learning.card")
        .accessibilityActions {
            if revealed { Button("learning.know") { rate(.know) }; Button("learning.again") { rate(.again) } }
            else { Button("learning.reveal") { reveal() } }
        }
        .focusable().onKeyPress(.space) { reveal(); return .handled }
        .onKeyPress(.rightArrow) { rate(.know); return .handled }
        .onKeyPress(.leftArrow) { rate(.again); return .handled }
    }
    private var collection: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(cards.filter { matches($0, filter: collectionFilter) && (search.isEmpty || $0.korean.localizedCaseInsensitiveContains(search) || $0.meaning.localizedCaseInsensitiveContains(search)) }, id: \.signID) { value in
                        Button { inspected = value } label: {
                            VStack {
                                if let image = composition.photoImage(for: value) {
                                    Image(uiImage: image).resizable().scaledToFit().frame(height: 120)
                                }
                                Text(value.korean).font(.headline).fixedSize(horizontal: false, vertical: true)
                            }.padding(12).frame(maxWidth: .infinity).background(LearnInk.paper, in: RoundedRectangle(cornerRadius: 18)).foregroundStyle(LearnInk.ink)
                        }.accessibilityIdentifier("learning.browse.\(value.signID)")
                    }
                }.padding()
            }.background { LearnLandscape() }
            .searchable(text: $search)
            .navigationTitle(Text("learning.allSigns"))
            .toolbar { Button { showCollection = false; inspected = nil } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }.accessibilityLabel(Text("learning.zoom.close")).accessibilityIdentifier("learning.collection.close") }
            .sheet(item: Binding(get: { inspected.map { LearnInspection(card: $0) } }, set: { inspected = $0?.card })) { item in
                NavigationStack {
                    ScrollView {
                        VStack(spacing: 18) {
                            if let image = composition.photoImage(for: item.card) { Image(uiImage: image).resizable().scaledToFit() }
                            Text(item.card.korean).font(LearnInk.title(30))
                            Text(item.card.meaning).font(.title2)
                            Text(item.card.context)
                            PronunciationButton(composition: composition, signID: item.card.signID).id(item.card.signID)
                        }.padding()
                    }.background(LearnInk.paper).foregroundStyle(LearnInk.ink)
                    .toolbar { if let credits=composition.photoCredits(signID:item.card.signID) {PhotoCreditsButton(credits:credits)}; Button { inspected = nil } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }.accessibilityLabel(Text("learning.zoom.close")).accessibilityIdentifier("learning.inspect.close") }
                }
            }
        }
    }

    private func reveal() {
        guard !zoomed, let engine, let token = state?.token else { return }
        perform { try await engine.reveal(token: token) }
    }
    private func shakeUnrevealed() {
        guard !reduceMotion,!busy else {return}
        withAnimation(.easeInOut(duration:0.06).repeatCount(4,autoreverses:true)) {nudge=true}
        Task {try? await Task.sleep(for:.milliseconds(260));nudge=false}
    }
    private func rate(_ value: SelfRating) {
        guard state?.document.run?.revealed == true else {shakeUnrevealed();return}
        guard let engine, let token = state?.token else { return }
        perform { try await engine.rate(value, token: token, zoomed: zoomed) }
    }
    private func perform(_ action: @escaping @MainActor () async throws -> LearningSnapshot) {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false; withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82)) { drag = .zero } }
            do {
                let before = state
                let saved = try await action()
                if !reduceMotion, saved.document.summary.evaluations > (before?.document.summary.evaluations ?? 0), current != nil {
                    withAnimation(.easeIn(duration: 0.30)) { drag = .zero; exitOffset = (saved.document.run?.ratings.last?.value == .know ? 1 : -1) * (cardWidth * 1.4) }
                    try? await Task.sleep(for: .milliseconds(300))
                }
                var transaction = Transaction(); transaction.disablesAnimations = true
                let nextCard = !reduceMotion && saved.document.run?.currentID != before?.document.run?.currentID && saved.document.run?.currentID != nil
                let undoing = !reduceMotion && saved.document.summary.evaluations < (before?.document.summary.evaluations ?? 0)
                withTransaction(transaction) { drag = .zero; exitOffset = 0; undoOffset = undoing ? (before?.document.run?.ratings.last?.value == .know ? 420:-420):0; entering=nextCard && !undoing; state = saved }
                if nextCard || undoing {try? await Task.sleep(for:.milliseconds(20));withAnimation(.easeOut(duration:0.34)) {entering=false;undoOffset=0}}
                if saved.document.summary.evaluations > (before?.document.summary.evaluations ?? 0) {
                    ratingFlash = saved.document.run?.ratings.last?.value
                    flashGeneration += 1
                }
                failed = false; pending = false; noCardsDue = false
                composition.displayLocale = state?.document.locale ?? "en"
                refreshCards()
                translationsExcluded = before?.document.locale != state?.document.locale && (before?.document.run?.queue.count ?? 0) > (state?.document.run?.queue.count ?? 0)
            }
            catch LearningError.unavailable { noCardsDue = true; failed = false }
            catch { failed = true; pending = await engine?.hasPendingSave ?? false }
        }
    }
    private func load() async {
        guard !busy, let engine else { return }
        busy = true; defer { busy = false }
        do {
            state = try await engine.restore()
            composition.displayLocale = state?.document.locale ?? "en"
            refreshCards()
            failed = false; pending = false
        } catch {
            state = await engine.snapshot()
            refreshCards()
            failed = true; pending = await engine.hasPendingSave
        }
    }

    private func refreshCards() {
        do { cards = try composition.learningCards(locale: state?.document.locale ?? "en"); unavailableCount=try composition.unavailableLearningCount(locale:state?.document.locale ?? "en",available:cards); contentIssue = false }
        catch { cards = []; unavailableCount=0; contentIssue = true }
    }

    private var settings: some View {
        NavigationStack {
            Form {
                Section("learning.language") {
                    let available = (try? composition.selectableLearningLocales()) ?? []
                    ForEach(ContentLocale.targets, id: \.self) { locale in
                        let name = Locale(identifier: locale).localizedString(forIdentifier: locale) ?? locale
                        let count = (try? composition.learningCards(locale: locale).count) ?? 0
                        Button {
                            guard let engine else { return }
                            perform {
                                let ids = try composition.learningCards(locale: locale).map(\.signID)
                                let result = try await engine.applyLanguage(locale, eligibleIDs: ids, availableLocales: available)
                                showSettings = false
                                return result
                            }
                        } label: { Text("learning.languageOption \(name) \(count)") }
                        .accessibilityIdentifier("learning.language.\(locale)")
                        .disabled(!available.contains(locale) || locale == state?.document.locale || busy || pending)
                    }
                    if available.isEmpty { Text("learning.languageReviewPending") }
                }
                Section {
                    Text("learning.localStorage")
                    Button("learning.startAgain") { requestCycleAfterSettings = true; showSettings = false }
                        .accessibilityIdentifier("learning.reset").disabled(busy || pending || state?.document.canStartNewCycle(eligibleIDs: cards.map(\.signID)) != true)
                    if failed { Text("learning.saveFailed") }
                }
            }
            .navigationTitle(Text("learning.settings"))
            .toolbar { Button("learning.settings.close") { showSettings = false }.accessibilityIdentifier("learning.settings.close") }

        }
    }
}

private struct LearningResultView: View {
    let document: LearningDocument
    let cards: [LearningCard]
    let done: () -> Void

    // Legacy rounds may rate a sign twice; list its last saved choice only, as in the HTML.
    private var latestRatings: [RunRating] {
        var seen = Set<String>()
        return (document.run?.ratings ?? []).reversed().filter { seen.insert($0.signID).inserted }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("learning.sessionEnded").font(LearnInk.title(34)).foregroundStyle(LearnInk.foreground)
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 10) {
                    resultCount(.again, count: document.summary.again)
                    resultCount(.know, count: document.summary.know)
                }
                ForEach([SelfRating.again, .know], id: \.rawValue) { rating in
                    let values = latestRatings.filter { $0.value == rating }
                    if !values.isEmpty {
                        Divider()
                        Label(rating == .again ? "learning.again" : "learning.known", systemImage: rating == .again ? "arrow.counterclockwise" : "checkmark")
                            .font(LearnInk.strong(13)).foregroundStyle(color(rating))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], alignment: .leading, spacing: 10) {
                            ForEach(values, id: \.signID) { value in
                                if let card = cards.first(where: { $0.signID == value.signID }) {
                                    Text(card.korean).font(LearnInk.strong(14)).fixedSize(horizontal: false, vertical: true)
                                        .padding(8).frame(maxWidth: .infinity)
                                        .background(color(rating).opacity(0.10), in: RoundedRectangle(cornerRadius: 5))
                                        .accessibilityIdentifier("learning.result.sign.\(value.signID)")
                                }
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("learning.evaluations \(document.summary.evaluations)").accessibilityIdentifier("learning.result.evaluations")
                    Text("learning.unique \(document.summary.uniqueSigns)").accessibilityIdentifier("learning.result.unique")
                }.font(LearnInk.body(13))
                Button("learning.done", action: done).buttonStyle(LearnActionStyle(primary: false)).accessibilityIdentifier("learning.result.done")
            }.padding(18).foregroundStyle(LearnInk.ink).background(LearnInk.paper, in: RoundedRectangle(cornerRadius: 24))
        }
    }

    private func color(_ rating: SelfRating) -> Color {
        rating == .again ? Color(red: 0.612, green: 0.306, blue: 0.114) : Color(red: 0.184, green: 0.431, blue: 0.341)
    }

    private func resultCount(_ rating: SelfRating, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Image(systemName: rating == .again ? "arrow.counterclockwise" : "checkmark").accessibilityHidden(true)
            Text(count, format: .number).font(LearnInk.title(34))
                .accessibilityLabel(Text(rating == .again ? "learning.againCount \(count)" : "learning.knownCount \(count)"))
                .accessibilityIdentifier("learning.result.\(rating.rawValue)")
            Text(rating == .again ? "learning.again" : "learning.known").font(LearnInk.strong(13)).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(12).foregroundStyle(color(rating))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(color(rating), lineWidth: 1.5))
    }
}

struct HomeLearningSummary: View {
    let composition: AppCompositionRoot
    @State private var counts: [Int]?
    @State private var failed = false
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Text("learn").font(LearnInk.title(24))
            if let counts {
                HStack(alignment:.top) {
                    ForEach(0..<3) { index in
                        VStack(alignment:.leading,spacing:4) {
                            Text(counts[index],format:.number).font(LearnInk.title(28))
                            Text(LocalizedStringKey(["learning.known","learning.again","learning.new"][index])).font(.caption)
                        }.frame(maxWidth:.infinity,alignment:.leading)
                            .accessibilityElement(children:.combine)
                            .accessibilityIdentifier("home.learning." + ["known","again","new"][index])
                    }
                }
            } else if failed {
                Text("learning.saveFailed")
                Button("storage.retry") { Task { await load() } }
            } else { ProgressView() }
        }.task { await load() }
    }
    private func load() async {
        guard let engine=composition.learningEngine else {failed=true;return}
        do {
            let state=try await engine.restore()
            let cards=try composition.learningCards(locale:composition.displayLocale)
            let latest=state.document.events.filter { !$0.cancelled && $0.sequence > state.document.cycleStartAfterSequence }
                .reduce(into:[String:SelfRating]()) { $0[$1.signID]=$1.value }
            counts=[cards.filter {latest[$0.signID] == .know}.count, cards.filter {latest[$0.signID] == .again}.count, cards.filter {latest[$0.signID] == nil}.count]
            failed=false
        } catch {failed=true;counts=nil}
    }
}

private struct LearnInspection: Identifiable { let card: LearningCard; var id: String { card.signID } }
