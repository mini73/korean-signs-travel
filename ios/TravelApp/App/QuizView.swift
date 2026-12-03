import SwiftUI
import AVFoundation
import Observation
import TravelCore

@MainActor @Observable
final class QuizSessionModel {
    var run: QuizRun?
    var cards: [LearningCard] = []
    var history: QuizHistory?
    var results: [QuizCompletion] = []
    private(set) var runLearnedOnly = false
    var learnedOnly = false
    var choiceCount = 2
    var focused = true
    var busy = false
    var error: String?
    var pendingLanguage: String?
    var pendingCompletion = false
    var saved = false
    func prepare(_ composition: AppCompositionRoot) async {
        guard history == nil, let store=composition.quiz else { return }
        let candidate=QuizHistory(store:store,id:UUID(uuidString:"00000000-0000-0000-0000-000000000002")!)
        do { results=try await candidate.restore(); history=candidate }
        catch { self.error="quiz.storageError" }
    }
    func start(_ composition: AppCompositionRoot) async {
        guard !busy, history != nil, pendingLanguage == nil, !pendingCompletion else { return }
        busy=true; defer { busy=false }; error=nil
        do {
            cards=try composition.learningCards(locale:composition.displayLocale)
            let candidates=try await composition.quizCandidates(learnedOnly:learnedOnly)
            var random=SystemRandomNumberGenerator()
            let candidate=try candidates.start(locale:composition.displayLocale,choiceCount:choiceCount,id:UUID(),random:&random)
            let valid=Set(cards.map(\.signID))
            guard candidate.items.allSatisfy({ Set($0.options).isSubset(of:valid) }) else { throw QuizError.insufficientPhotos }
            runLearnedOnly=learnedOnly; run=candidate; saved=false
        } catch QuizError.noSigns { error="quiz.noSigns" }
        catch QuizError.insufficientPhotos { error="quiz.photosMissing" }
        catch QuizError.noQuestions { error="quiz.questionsMissing" }
        catch { self.error="quiz.storageError" }
    }
    func pick(_ id: String) {
        guard !busy, pendingLanguage == nil, !pendingCompletion, let current=run?.current else { return }
        do { try run?.pick(id,questionID:current.id) } catch { self.error="quiz.actionError" }
    }
    func advance() async {
        guard !busy, let run else { return }
        if run.complete { await complete() }
        else { do { try self.run?.next() } catch { self.error="quiz.actionError" } }
    }
    func complete() async {
        guard !busy, let run, let history else { return }
        busy=true; defer { busy=false }
        do {
            if pendingCompletion { results=try await history.retry() }
            else { pendingCompletion=true; results=try await history.save(run,at:Instant(Date())) }
            pendingCompletion=false; saved=true; error=nil
        } catch { self.error="quiz.saveError" }
    }
    func changeLanguage(_ locale: String, composition: AppCompositionRoot) async {
        guard !busy, !pendingCompletion, let engine=composition.learningEngine else { return }
        busy=true; defer { busy=false }
        do {
            let state: LearningSnapshot
            if pendingLanguage != nil { state=try await engine.retry() }
            else {
                let available=try composition.selectableLearningLocales()
                let cards=try composition.learningCards(locale:locale)
                guard !(await engine.hasPendingSave) else { throw QuizError.busy }
                pendingLanguage=locale
                state=try await engine.applyLanguage(locale,eligibleIDs:cards.map(\.signID),availableLocales:available)
            }
            composition.displayLocale=state.document.locale
            pendingLanguage=nil; run=nil; saved=false; error=nil
        } catch {
            if !(await engine.hasPendingSave) { pendingLanguage=nil }
            self.error="quiz.languageError"
        }
    }
    func discard() { guard !busy, pendingLanguage == nil, !pendingCompletion else { return }; run=nil; saved=false; error=nil }
}

struct QuizView: View {
    let composition: AppCompositionRoot
    @State private var confirmExit = false
    @State private var language: String?
    @State private var zoom: LearningCard?
    @State private var holding: LearningCard?
    @State private var showSettings = false
    @State private var availableQuestions: Int?
    @State private var availabilityError: String?
    @State private var availabilityRetry = 0
    @State private var zoomScale = 1.0
    @GestureState private var magnification = 1.0
    @AccessibilityFocusState private var focusedZoom: String?
    @State private var review = false
    @State private var animating = false
    @State private var animatedID: String?
    @State private var shake: CGFloat = 0
    @State private var successSound: AVAudioPlayer?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    private var model: QuizSessionModel { composition.quizSession }

    var body: some View {
        GeometryReader { bounds in
            ScrollView {
                VStack(spacing: 18) {
                    if let run = model.run {
                        if model.saved { summary(run, height: bounds.size.height).transition(reduceMotion ? .identity : .scale(scale:0.97).combined(with:.opacity)) }
                        else { question(run, width: min(560, bounds.size.width) - 32).id(run.current.id) }
                    } else {
                        Spacer(minLength: 20)
                        Text("quiz").font(LearnInk.title(34)).frame(maxWidth:.infinity,alignment:.leading)
                        homePhotos(width: min(560, bounds.size.width) - 32)
                        Button("quiz.start") { showSettings = true }.buttonStyle(LearnActionStyle()).accessibilityIdentifier("quiz.openSettings")
                        Text("quiz.history \(model.results.count)").font(.caption).foregroundStyle(LearnInk.paper).accessibilityIdentifier("quiz.history")
                        Spacer(minLength: 20)
                    }
                    if !showSettings { errorView }
                }.animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: model.saved)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: model.run?.index)
                    .padding(16).frame(maxWidth: 560)
                    .frame(maxWidth: .infinity, minHeight: bounds.size.height)
            }.background { LearnLandscape() }.accessibilityHidden(showSettings)
                .toolbar { quizToolbar(compact: bounds.size.width < 375) }
        }
        .preference(key:HarmonyNavigationBlocked.self,value:model.busy || (model.run != nil && !model.saved) || zoom != nil || holding != nil || showSettings)
        .foregroundStyle(colorScheme == .dark ? LearnInk.paper : LearnInk.ink)
        .safeAreaInset(edge: .bottom) {
            if let run = model.run, !model.saved, run.currentResult != nil, !animating {
                Button("quiz.next") {
                    guard !animating else { return }
                    UISelectionFeedbackGenerator().selectionChanged()
                    Task { await model.advance() }
                }.buttonStyle(LearnActionStyle(primary: false)).accessibilityIdentifier("quiz.next")
                    .disabled(model.busy || model.pendingLanguage != nil || model.pendingCompletion || animating || zoom != nil || holding != nil)
                    .padding(12).background(.regularMaterial)
            }
        }
        .frame(width: verificationViewport?.width, height: verificationViewport?.height)
        .overlay { if let card = holding { zoomContent(card, persistent: false).allowsHitTesting(false).transition(.opacity.combined(with:.scale(scale:0.96))) } }
        .animation(reduceMotion ? nil:.easeOut(duration:0.18),value:holding?.signID)
        .navigationTitle(Text("quiz")).navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(model.run != nil && !model.saved)

        .alert("quiz.discard", isPresented: $confirmExit) {
            Button("quiz.end", role: .destructive) { model.discard(); showSettings = true }
            Button("common.cancel", role: .cancel) { }
        }
        .alert("quiz.languageConfirm", isPresented: Binding(get: { language != nil }, set: { if !$0 { language = nil } })) {
            Button("common.cancel", role: .cancel) { language = nil }
            Button("quiz.apply") { if let target = language { Task { await model.changeLanguage(target, composition: composition); if model.run == nil { showSettings = true } } }; language = nil }.accessibilityIdentifier("quiz.apply")
        } message: { Text(model.run != nil && !model.saved ? "quiz.languageWarning" : "quiz.languageOnly") }
        .sheet(isPresented: $showSettings) { settings }
        .fullScreenCover(isPresented: Binding(get: { zoom != nil }, set: { if !$0 { zoom = nil } })) {
            if let card = zoom { zoomContent(card, persistent: true) }
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { holding = nil } }
        .task { await model.prepare(composition); if model.run != nil { showSettings = false } }
    }

    @ToolbarContentBuilder private func quizToolbar(compact: Bool) -> some ToolbarContent {
            if let run = model.run, !model.saved {
                ToolbarItem(placement: .topBarLeading) {
                    Button { confirmExit = true } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                        .accessibilityLabel(Text("quiz.end")).accessibilityIdentifier("quiz.exit")
                        .disabled(model.busy || model.pendingLanguage != nil || model.pendingCompletion)
                }
                ToolbarItem(placement: .principal) {
                    Text("\(run.index + 1) / \(run.items.count)").monospacedDigit().fixedSize().accessibilityIdentifier("quiz.progress")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Toggle(isOn: Binding(get: { model.focused }, set: { model.focused = $0 })) {
                        if compact { Image(systemName: "viewfinder") }
                        else { Text("quiz.focus") }
                    }.accessibilityLabel(Text("quiz.focus"))
                        .toggleStyle(.button).frame(minWidth: 44, minHeight: 44).accessibilityIdentifier("quiz.focus")
                }
            }
            ToolbarItem(placement: .topBarTrailing) { Menu {
                ForEach(ContentLocale.targets, id: \.self) { locale in
                    Button(locale) { language = locale }.accessibilityIdentifier("quiz.language.\(locale)")
                        .disabled(locale == composition.displayLocale || !((try? composition.selectableLearningLocales().contains(locale)) ?? false))
                }
            } label: { Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44) }
                .accessibilityLabel(Text("learning.settings")).accessibilityIdentifier("quiz.languages")
                .disabled(model.busy || model.pendingLanguage != nil || model.pendingCompletion)
            }
        }

    private func homePhotos(width: CGFloat) -> some View {
        let cards = (try? composition.learningCards(locale: composition.displayLocale)) ?? []
        return ZStack(alignment: .top) {
            if cards.isEmpty { Image(systemName: "rectangle.grid.2x2").font(.system(size: 64, weight: .ultraLight)) }
            ForEach(Array(cards.prefix(2).enumerated()), id: \.element.signID) { index, card in
                if let image = composition.photoImage(for: card) {
                    Image(uiImage: image).resizable().scaledToFit().frame(width: max(0, width * 0.72 - 12), height: max(0, width * 0.72 * 0.75 - 12))
                        .padding(6).background(LearnInk.tile, in: RoundedRectangle(cornerRadius: 20))
                        .rotationEffect(.degrees(index == 0 ? -7 : 6))
                        .offset(x: index == 0 ? -width * 0.10 : width * 0.14, y: index == 0 ? 0 : 62)
                }
            }
        }.frame(maxWidth: .infinity).frame(height: max(230, width * 0.72 * 0.75 + 68)).accessibilityHidden(true)
    }

    private var verificationViewport: CGSize? {
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if UUID(uuidString: environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,
           let size = environment["KST_UI_TEST_QUIZ_SIZE"],
           let width = Double(size.split(separator: "x").first ?? ""),
           let height = Double(size.split(separator: "x").last ?? ""),
           ["320x480", "375x560", "390x720"].contains(size) { return CGSize(width: width, height: height) }
        #endif
        return nil
    }

    private var settings: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Text("quiz.scope").font(LearnInk.strong(13)).frame(maxWidth:.infinity,alignment:.leading)
                    Picker("quiz.scope", selection: Binding(get: { model.learnedOnly }, set: { model.learnedOnly = $0 })) {
                        Text("quiz.all").tag(false); Text("quiz.studied").tag(true)
                    }.pickerStyle(.segmented)
                    Text("quiz.choices").font(LearnInk.strong(13)).frame(maxWidth:.infinity,alignment:.leading)
                    Picker("quiz.choices", selection: Binding(get: { model.choiceCount }, set: { model.choiceCount = $0 })) {
                        Text("2").tag(2); Text("4").tag(4)
                    }.pickerStyle(.segmented)
                    if let count = availableQuestions {
                        Text("quiz.available \(count)").font(LearnInk.body(14)).accessibilityIdentifier("quiz.availability")
                    } else if let message = availabilityError {
                        Text(LocalizedStringKey(message)).fixedSize(horizontal:false,vertical:true).accessibilityIdentifier("quiz.availabilityError")
                        if message == "quiz.storageError" {
                            Button("storage.retry") { availabilityRetry += 1 }.frame(minHeight:44)
                        }
                    } else { ProgressView().accessibilityLabel(Text("quiz.settings")) }
                    Button("quiz.start") { Task { await model.start(composition); if model.error == nil, model.run != nil { review = false; showSettings = false } } }
                        .buttonStyle(LearnActionStyle(primary: false)).accessibilityIdentifier("quiz.start")
                        .disabled(model.busy || model.history == nil || availableQuestions == nil)
                    errorView
                }.padding(20)
            }.background(LearnInk.paper).foregroundStyle(LearnInk.ink)
                .navigationTitle(Text("quiz.settings")).navigationBarTitleDisplayMode(.inline)
                .toolbar { Button { showSettings = false } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }.accessibilityLabel(Text("learning.zoom.close")).accessibilityIdentifier("quiz.settings.close").disabled(model.busy) }
        }.task(id: "\(composition.displayLocale)-\(model.learnedOnly)-\(model.choiceCount)-\(availabilityRetry)") {
            availableQuestions=nil; availabilityError=nil
            do {
                let candidates=try await composition.quizCandidates(learnedOnly:model.learnedOnly)
                try Task.checkCancellation()
                availableQuestions=try candidates.availableQuestionCount(choiceCount:model.choiceCount)
            } catch {
                guard !Task.isCancelled else { return }
                switch error {
                case QuizError.noSigns: availabilityError="quiz.noSigns"
                case QuizError.insufficientPhotos: availabilityError="quiz.photosMissing"
                case QuizError.noQuestions: availabilityError="quiz.questionsMissing"
                default: availabilityError="quiz.storageError"
                }
            }
        }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible).interactiveDismissDisabled(model.busy)
    }

    @ViewBuilder private var errorView: some View {
        if let error = model.error {
            VStack(spacing: 8) {
                Label(LocalizedStringKey(error), systemImage: "exclamationmark.circle").accessibilityIdentifier("quiz.empty")
                Button("storage.retry") {
                    Task {
                        if let target = model.pendingLanguage { await model.changeLanguage(target, composition: composition); if model.run == nil { showSettings = true } }
                        else if model.pendingCompletion { await model.complete() }
                        else { await model.prepare(composition) }
                    }
                }.disabled(model.busy).frame(minHeight: 44).accessibilityIdentifier("quiz.retry")
            }.padding().foregroundStyle(LearnInk.ink).background(LearnInk.paper, in: RoundedRectangle(cornerRadius: 18))
        }
        if model.busy { ProgressView() }
    }

    private func question(_ run: QuizRun, width: CGFloat) -> some View {
        VStack(spacing: 16) {
            ProgressView(value: Double(run.index + (run.currentResult == nil ? 0 : 1)), total: Double(run.items.count)).tint(LearnInk.foreground)
            Text(run.current.prompt).font(LearnInk.title(27)).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("quiz.prompt")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: run.choiceCount == 4 ? 2 : 1), spacing: 10) {
                ForEach(Array(run.current.options.enumerated()), id: \.element) { index, id in
                    if let card = model.cards.first(where: { $0.signID == id }), let image = composition.photoImage(for: card) {
                        option(card, image: image, number: index + 1, run: run, height: min(180, ((width - (run.choiceCount == 4 ? 8 : 0)) / (run.choiceCount == 4 ? 2 : 1) - 12) * 0.75))
                    }
                }
            }
            // Hint and final explanation share one region below every photo.
            VStack(alignment: .leading, spacing: 10) {
                if run.showHint && run.currentResult == nil { Label(run.current.hint, systemImage: "lightbulb").accessibilityIdentifier("quiz.hint").transition(reduceMotion ? .identity:.opacity.combined(with:.offset(y:-6))) }
                if let outcome = run.currentResult {
                    Label(LocalizedStringKey("quiz.result." + outcome.rawValue), systemImage: outcome == .miss ? "xmark.circle" : "checkmark.circle")
                    if let answer = model.cards.first(where: { $0.signID == run.current.answer }) {
                        Text(answer.korean).font(LearnInk.title(26))
                        Text(answer.meaning).font(LearnInk.strong(18)).accessibilityIdentifier("quiz.answerMeaning")
                    }
                    Text(run.current.explanation).accessibilityIdentifier("quiz.explanation")
                    Text("quiz.answer \(run.current.options.firstIndex(of: run.current.answer)! + 1)")
                }
            }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(LearnInk.ink)
                .padding(run.showHint || run.currentResult != nil ? 16 : 0)
                .background(LearnInk.paper, in: RoundedRectangle(cornerRadius: 18))
            Spacer(minLength: 0)
        }.animation(reduceMotion ? nil:.easeOut(duration:0.25),value:run.showHint)
            .transition(reduceMotion ? .identity : .asymmetric(insertion: .offset(y:12).combined(with: .opacity), removal: .offset(y:-8).combined(with:.opacity)))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: run.index)
    }

    private func option(_ card: LearningCard, image: UIImage, number: Int, run: QuizRun, height: CGFloat) -> some View {
        let picked = run.picks[run.index].contains(card.signID)
        let correct = run.currentResult != nil && card.signID == run.current.answer
        let wrong = picked && card.signID != run.current.answer
        let color = correct ? LearnInk.known : wrong ? LearnInk.again : LearnInk.paper.opacity(0.3)
        return VStack(spacing: 4) {
            QuizChoicePhoto(image: image, focus: card.focus, focused: model.focused,
                            disabled: model.busy || model.pendingLanguage != nil || run.currentResult != nil || picked || animating,
                            pick: { choose(card.signID) }, hold: { active in holding = active ? card : nil }, number: number, signID: card.signID, locale: composition.displayLocale)
                .frame(height: max(0, height))
            HStack(spacing: 3) {
                if correct || wrong {
                    Label(correct ? "quiz.correct" : "quiz.wrong", systemImage: correct ? "checkmark" : "xmark")
                        .font(.caption.weight(.bold)).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
                } else { Text(String(UnicodeScalar(64 + number)!)).font(.caption).accessibilityHidden(true) }
                Spacer(minLength: 0)
                Button { zoomScale = 1; zoom = card } label: { Image(systemName: "magnifyingglass").frame(width: 44, height: 44) }
                    .accessibilityLabel(Text("quiz.enlargeOption \(number)")).accessibilityIdentifier("quiz.zoom.\(card.signID)").accessibilityFocused($focusedZoom,equals:card.signID)
            }
        }.padding(6).foregroundStyle(LearnInk.paper)
            .background(LearnInk.tile, in: RoundedRectangle(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).stroke(color, lineWidth: correct || wrong ? 3 : 1).allowsHitTesting(false) }
            .scaleEffect(animatedID == card.signID && correct && !reduceMotion ? 1.035 : 1)
            .offset(x: animatedID == card.signID && wrong && !reduceMotion ? shake : 0)
    }

    private func choose(_ id: String) {
        guard zoom == nil, holding == nil, !animating else { return }
        let before = model.run?.picks
        model.pick(id)
        guard model.run?.picks != before else { return }
        animating = true
        withAnimation(reduceMotion ? nil:.easeOut(duration:0.18)) { animatedID = id }
        if model.run?.current.answer == id,
           let url = Bundle.main.url(forResource: "quiz-success", withExtension: "wav") {
            // Ambient playback respects the device silent switch and other audio.
            do {
                try AVAudioSession.sharedInstance().setCategory(.ambient)
                successSound = try AVAudioPlayer(contentsOf: url)
                successSound?.play()
            } catch { successSound = nil }
        }
        UINotificationFeedbackGenerator().notificationOccurred(model.run?.current.answer == id ? .success : .error)
        Task { @MainActor in
            if !reduceMotion {
                for offset: CGFloat in [-5, 5, -3, 0] {
                    withAnimation(.easeInOut(duration: 0.08)) { shake = offset }
                    try? await Task.sleep(for: .milliseconds(80))
                }
            }
            withAnimation(reduceMotion ? nil:.easeOut(duration:0.18)) { animatedID = nil }; animating = false
        }
    }

    private func summary(_ run: QuizRun, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("quiz.complete").font(LearnInk.title(34))
            VStack(alignment: .leading, spacing: 16) {
                Group {
                    if model.runLearnedOnly { Text("quiz.roundSummary.learned \(run.items.count) \(run.choiceCount)") }
                    else { Text("quiz.roundSummary.all \(run.items.count) \(run.choiceCount)") }
                }.font(LearnInk.strong(12)).fixedSize(horizontal:false,vertical:true).accessibilityIdentifier("quiz.roundSummary")
                HStack(alignment:.top,spacing:12) {
                    resultCount(run.outcomes.filter { $0 == .first }.count, label:"quiz.summary.first", color:LearnInk.known)
                        .accessibilityElement(children:.ignore).accessibilityAddTraits(.isStaticText).accessibilityLabel(Text("quiz.first \(run.outcomes.filter { $0 == .first }.count)")).accessibilityIdentifier("quiz.firstCount")
                    if run.choiceCount == 4 {
                        resultCount(run.outcomes.filter { $0 == .hint }.count, label:"quiz.summary.hint", color:LearnInk.ink.opacity(0.25))
                            .accessibilityElement(children:.ignore).accessibilityAddTraits(.isStaticText).accessibilityLabel(Text("quiz.hintCount \(run.outcomes.filter { $0 == .hint }.count)"))
                    }
                    resultCount(run.outcomes.filter { $0 == .miss }.count, label:"quiz.summary.miss", color:LearnInk.again)
                        .accessibilityElement(children:.ignore).accessibilityAddTraits(.isStaticText).accessibilityLabel(Text("quiz.miss \(run.outcomes.filter { $0 == .miss }.count)"))
                }
                Button { withAnimation(reduceMotion ? nil:.easeOut(duration:0.25)) { review.toggle() } } label: {
                    HStack { Text("quiz.review");Spacer();Image(systemName:review ? "minus":"plus") }.frame(minHeight:52).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("quiz.review").accessibilityValue(Text(review ? "quiz.review.expanded":"quiz.review.collapsed"))
                if review {
                    ForEach(Array(run.items.enumerated()), id: \.element.id) { index, item in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .top, spacing: 12) {
                                if let card = model.cards.first(where: { $0.signID == item.answer }) {
                                    if let image = composition.photoImage(for: card) {
                                        Image(uiImage:image).resizable().scaledToFit().frame(width:62,height:62)
                                            .clipShape(RoundedRectangle(cornerRadius:12)).accessibilityHidden(true)
                                    }
                                    VStack(alignment:.leading,spacing:4) {
                                        Text(card.korean).font(LearnInk.title(22))
                                        Text(card.meaning).accessibilityIdentifier("quiz.reviewMeaning.\(index)")
                                    }
                                }
                            }
                            Label(LocalizedStringKey("quiz.result." + run.outcomes[index]!.rawValue),systemImage:run.outcomes[index] == .miss ? "xmark.circle" : "checkmark.circle")
                            Text(item.prompt)
                            Text(item.explanation).font(.subheadline).accessibilityIdentifier("quiz.reviewExplanation.\(index)")
                        }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical, 12)
                    }
                }
            }.fixedSize(horizontal: false, vertical: true).padding(20).foregroundStyle(LearnInk.ink).background(LearnInk.paper, in: RoundedRectangle(cornerRadius: 24))
            Spacer(minLength: 20)
            Button("quiz.done") { model.discard() }.buttonStyle(LearnActionStyle(primary:colorScheme == .dark)).accessibilityIdentifier("quiz.done")
            Button("quiz.tryAgain") { showSettings = true }.buttonStyle(LearnActionStyle(primary:colorScheme != .dark, subtle:true)).accessibilityIdentifier("quiz.tryAgain")
        }.frame(maxWidth: .infinity, minHeight: max(0, height - 32), alignment: .leading)
    }

    private func resultCount(_ count:Int, label:LocalizedStringKey, color:Color) -> some View {
        VStack(alignment:.leading,spacing:8) {
            Rectangle().fill(color).frame(height:2).padding(.bottom,4)
            Text("\(count)").font(LearnInk.title(40)).monospacedDigit()
            Text(label).font(LearnInk.strong(12)).fixedSize(horizontal:false,vertical:true)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }

    private func zoomContent(_ card: LearningCard, persistent: Bool) -> some View {
        VStack {
            if persistent { HStack { if let credits=composition.photoCredits(signID:card.signID) {PhotoCreditsButton(credits:credits)}; Spacer(); Button { focusedZoom = card.signID; zoom = nil } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }.accessibilityLabel(Text("learning.zoom.close")).accessibilityIdentifier("learning.zoom.close") }.padding() }
            if let image = composition.photoImage(for: card) {
                GeometryReader { bounds in
                    let scale = persistent ? min(4,max(1,zoomScale*magnification)):1
                    ScrollView([.horizontal,.vertical]) {
                        QuizPhoto(image:image,focus:card.focus,focused:model.focused)
                            .frame(width:bounds.size.width*scale,height:bounds.size.height*scale)
                            .accessibilityIdentifier("quiz.zoom.photo").accessibilityLabel(Text("learning.photo")).accessibilityHidden(false)
                            .gesture(MagnificationGesture().updating($magnification) {value,state,_ in state=value}
                                .onEnded {value in zoomScale=min(4,max(1,zoomScale*value))})
                    }.scrollDisabled(!persistent || scale == 1)
                }
            }
            if persistent {
                HStack(spacing:12) {
                    Button {zoomScale=max(1,zoomScale-0.5)} label:{Image(systemName:"minus").frame(width:44,height:44)}
                        .accessibilityLabel(Text("learning.zoom.out")).accessibilityIdentifier("quiz.zoom.out").disabled(zoomScale<=1)
                    Button {zoomScale=1} label:{Text("\(zoomScale,format:.number.precision(.fractionLength(0...1)))×").frame(minWidth:44,minHeight:44)}.accessibilityIdentifier("quiz.zoom.reset")
                    Button {zoomScale=min(4,zoomScale+0.5)} label:{Image(systemName:"plus").frame(width:44,height:44)}
                        .accessibilityLabel(Text("learning.zoom.in")).accessibilityIdentifier("quiz.zoom.in").disabled(zoomScale>=4)
                    Toggle("quiz.focus",isOn:Binding(get:{model.focused},set:{model.focused=$0})).toggleStyle(.button).frame(minHeight:44).accessibilityIdentifier("quiz.zoom.focus")
                }.buttonStyle(.plain).padding(12)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(LearnInk.ink).foregroundStyle(LearnInk.paper)
            .task {
                if !persistent {
                    try? await Task.sleep(for:.milliseconds(reduceMotion ? 0:180))
                    if !Task.isCancelled && holding?.signID == card.signID {UIImpactFeedbackGenerator(style:.light).impactOccurred()}
                }
            }
    }
}

private struct QuizChoicePhoto: View {
    let image: UIImage
    let focus: ContentManifest.Focus
    let focused: Bool
    let disabled: Bool
    let pick: () -> Void
    let hold: (Bool) -> Void
    let number: Int
    let signID: String
    let locale: String
    var body: some View {
        QuizPhoto(image: image, focus: focus, focused: focused)
            .overlay {
                QuizPhotoInput(disabled: disabled, label: String(format: (Bundle.main.path(forResource: locale, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main).localizedString(forKey: "quiz.option %lld", value: nil, table: nil), number), identifier: "quiz.option.\(signID)", pick: pick, hold: hold)
            }
    }
}

// A long press must consume its release without also submitting an answer.
private struct QuizPhotoInput: UIViewRepresentable {
    let disabled: Bool
    let label: String
    let identifier: String
    let pick: () -> Void
    let hold: (Bool) -> Void
    func makeUIView(context: Context) -> Input { Input() }
    func updateUIView(_ view: Input, context: Context) {
        view.isEnabled = !disabled
        view.accessibilityLabel = label; view.accessibilityIdentifier = identifier
        view.accessibilityTraits = disabled ? [.button, .notEnabled] : [.button]
        view.pick = pick; view.hold = hold
    }
    static func dismantleUIView(_ view: Input, coordinator: ()) { view.hold(false) }
    final class Input: UIControl {
        var pick: () -> Void = {}
        var hold: (Bool) -> Void = { _ in }
        override init(frame: CGRect) {
            super.init(frame: frame)
            isAccessibilityElement = true
            let press = UILongPressGestureRecognizer(target: self, action: #selector(pressed(_:)))
            press.minimumPressDuration = 0.4; press.allowableMovement = 30
            let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
            tap.require(toFail: press)
            addGestureRecognizer(press); addGestureRecognizer(tap)
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        @objc private func tapped() { if isEnabled { pick() } }
        @objc private func pressed(_ gesture: UILongPressGestureRecognizer) {
            switch gesture.state {
            case .began: if isEnabled { UISelectionFeedbackGenerator().selectionChanged(); hold(true) }
            case .ended, .cancelled, .failed: hold(false)
            default: break
            }
        }
        override func accessibilityActivate() -> Bool {
            guard isEnabled else { return false }; pick(); return true
        }
    }
}

private struct QuizPhoto: View {
    let image: UIImage
    let focus: ContentManifest.Focus
    let focused: Bool
    var body: some View {
        GeometryReader { size in
            let scale = min(size.size.width / image.size.width, size.size.height / image.size.height)
            let w = image.size.width * scale, h = image.size.height * scale
            ZStack(alignment: .topLeading) {
                Image(uiImage: image).resizable().scaledToFit()
                if focused {
                    Image(uiImage: image).resizable().scaledToFit().blur(radius: 5)
                        .overlay(Color.black.opacity(0.35))
                        .mask {
                            Path { path in
                                path.addRect(CGRect(x: 0, y: 0, width: w, height: h))
                                path.addRect(CGRect(x: w * focus.x, y: h * focus.y, width: w * focus.width, height: h * focus.height))
                            }.fill(style: FillStyle(eoFill: true))
                        }
                }
            }.frame(width: w, height: h).clipped().frame(maxWidth: .infinity, maxHeight: .infinity)
        }.accessibilityHidden(true)
    }
}
