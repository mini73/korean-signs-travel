import SwiftUI
import TravelCore
import TravelInfrastructure

@main
struct TravelApp: App {
    @UIApplicationDelegateAdaptor(TravelNotificationDelegate.self) private var notificationDelegate
    private let composition = AppCompositionRoot()
    init() { _ = LearnInk.registerFonts }
    var body: some Scene { WindowGroup { StartupView(composition: composition).onAppear {notificationDelegate.connect {composition.notificationNavigation.receive($0)}} } }
}

private struct StartupView: View {
    let composition: AppCompositionRoot
    @State private var ready = false
    @State private var failed = false
    @State private var opening = false
    @State private var refreshedAt = Date()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
        let mode = resolvedBackground(at: min(max(timeline.date, refreshedAt), Date()))
        VStack {
            if ready {
                AppShellView(composition: composition)
            } else if failed {
                Text("storage.openFailed")
                Button("storage.retry") { Task { await open() } }
            } else {
                ProgressView("storage.opening")
            }
        }
        .background { LearnLandscape() }
        .font(LearnInk.body())
        .tint(LearnInk.foreground)
        #if DEBUG
        .frame(width: testSize?.width, height: testSize?.height)
        #endif
        .environment(\.landscapeMode, mode)
        .preferredColorScheme(mode == .night ? .dark : .light)
        .environment(\.locale, Locale(identifier: composition.displayLocale))
        .task { await open() }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { refreshedAt = Date() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in refreshedAt = Date() }
    }

    private func resolvedBackground(at date: Date) -> BackgroundMode {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        if UUID(uuidString: env["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,
           let sky = env["KST_UI_TEST_SKY"], let mode = BackgroundMode(rawValue: sky), mode != .automatic { return mode }
        #endif
        return composition.backgroundMode.resolved(at: date)
    }
    #if DEBUG
    private var testSize: CGSize? {
        let env = ProcessInfo.processInfo.environment
        guard UUID(uuidString: env["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,
              let size = env["KST_UI_TEST_VIEWPORT"], ["320x568", "375x667", "390x844"].contains(size) else { return nil }
        let values = size.split(separator: "x").compactMap { Double($0) }
        return CGSize(width: values[0], height: values[1])
    }
    #endif

    private func open() async {
        guard !opening, !ready else { return }
        opening = true; failed = false
        defer { opening = false }
        do { try await composition.prepare(); ready = true }
        catch is CancellationError { }
        catch { failed = true }
    }
}

private struct AppShellView: View {
    let composition: AppCompositionRoot
    @State private var path: [Feature] = []
    @State private var notificationSettings=false
    @State private var childBlocked=false
    @State private var switching=false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            NavigationStack(path: $path) {
                HomeView(composition: composition)
                    .safeAreaInset(edge: .bottom, spacing: 0) { navigation(selected: nil) }
                    .toolbar {ToolbarItem(placement:.topBarTrailing) {Button {notificationSettings=true} label:{Image(systemName:"bell")}.accessibilityLabel(Text("notifications.title")).accessibilityIdentifier("notifications.settings")}}
                    .navigationDestination(for: Feature.self) { feature in
                        Group {
                        if feature == .learn { LearningView(composition: composition) }
                        else if feature == .quiz { QuizView(composition: composition) }
                        else if feature == .trip { TripView(composition: composition) }
                        else if feature == .diary { DiaryView(composition: composition).id(composition.notificationNavigation.routeVersion) }
                        else if feature == .book { BookView(composition:composition) }
                        else { FeatureShellView(feature: feature) }
                        }.safeAreaInset(edge:.bottom,spacing:0) { navigation(selected: feature) }
                    }
            }
        }
        .background { LearnLandscape().ignoresSafeArea() }
        .onPreferenceChange(HarmonyNavigationBlocked.self) { childBlocked=$0 }
        .sheet(isPresented:$notificationSettings) {NotificationSettingsView(composition:composition)}
        .safeAreaInset(edge:.top) {
            if composition.notificationSession.error != nil {Button("notifications.scheduleError") {notificationSettings=true}.accessibilityIdentifier("notifications.warning")}
        }
        .task {
            await composition.notificationSession.refresh(composition)
            #if DEBUG
            if UUID(uuidString:ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil,
               ProcessInfo.processInfo.environment["KST_UI_TEST_NOTIFICATION_COLD"] == "1",
               let raw=ProcessInfo.processInfo.environment["KST_UI_TEST_NOTIFICATION_PAYLOAD"],let data=Data(base64Encoded:raw) {composition.notificationNavigation.receive(data)}
            #endif
        }
        .task(id:composition.notificationNavigation.generation) {if !notificationSettings {await composition.notificationNavigation.open(composition)} else if composition.notificationNavigation.pending != nil {composition.notificationNavigation.error="notifications.navigationHeld"}}
        .onChange(of:composition.notificationNavigation.routeVersion) {_,_ in
            switch composition.notificationNavigation.destination {
            case .visit:path=[.trip]
            case .diary:path=[.diary]
            case nil:break
            }
        }
        .safeAreaInset(edge:.bottom) {if !composition.diarySession.visible && !composition.travelSession.editorVisible {NotificationNavigationStatus(composition:composition)}}
        .onChange(of:composition.travelSession.catalog) {_,_ in Task {await composition.notificationSession.refresh(composition)}}
        .onChange(of:composition.travelSession.book.plans) {_,_ in Task {await composition.notificationSession.refresh(composition)}}
        .onChange(of:composition.displayLocale) {_,_ in Task {await composition.notificationSession.refresh(composition)}}
        .onChange(of:scenePhase) {_,phase in if phase == .active {Task {await composition.notificationSession.refresh(composition)}}}
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.significantTimeChangeNotification)) {_ in Task {await composition.notificationSession.refresh(composition)}}
    }
    private var blocked:Bool {
        childBlocked || switching || composition.travelSession.busy || composition.travelSession.photoProcessing || composition.travelSession.pendingPlanSave || composition.travelSession.hasPendingCatalog || composition.diarySession.busy || composition.diarySession.pendingSave || composition.diarySession.editor?.pendingMedia != nil
    }
    private func navigation(selected: Feature?) -> some View {
        HStack(spacing:0) {
            ForEach(Feature.allCases) { feature in
                Button {
                    guard !blocked, selected != feature else { return }
                    switching=true
                    Task {
                        defer { switching=false }
                        if selected == .trip, !(await composition.travelSession.flush(composition)) { return }
                        path=[feature]
                    }
                } label: {
                    HStack(spacing:4) {
                        if selected == feature { Circle().fill(Color(red:0.76,green:0.25,blue:0.18)).frame(width:5,height:5) }
                        if typeSize.isAccessibilitySize { Image(systemName:feature.symbol).font(.system(size:22)) }
                        else { Text(feature.titleKey).font(LearnInk.body(12)).lineLimit(1).minimumScaleFactor(0.85) }
                    }.frame(maxWidth:.infinity,minHeight:48).contentShape(Rectangle())
                        .background(selected == feature ? Color.white.opacity(scheme == .dark ? 0.12:0.72):.clear,in:Capsule())
                }.buttonStyle(.plain).disabled(blocked)
                    .accessibilityIdentifier("tab.\(feature.id)")
                    .accessibilityLabel(Text(feature.titleKey))
                    .accessibilityAddTraits(selected == feature ? .isSelected:[])
            }
        }.padding(5)
            .foregroundStyle(scheme == .dark ? LearnInk.paper:LearnInk.ink)
            .background(opaque ? AnyShapeStyle(scheme == .dark ? Color(red:0.15,green:0.20,blue:0.27):LearnInk.paper):AnyShapeStyle(.regularMaterial),in:Capsule())
            .overlay(Capsule().stroke(.white.opacity(scheme == .dark ? 0.19:0.75),lineWidth:1))
            .shadow(color:LearnInk.ink.opacity(0.14),radius:12,y:8)
            .padding(.horizontal,12).padding(.top,8).padding(.bottom,8)
            .animation(reduced ? nil:.easeOut(duration:0.18),value:selected)
    }

}

private struct HomeView: View {
    let composition: AppCompositionRoot
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 8) {
                        Text("app.title")
                            .font(LearnInk.title(34))
                            .accessibilityIdentifier("app.title")
                        Spacer(minLength: 0)
                        Menu {
                            Picker(selection: Binding(get: { composition.backgroundMode }, set: { composition.backgroundMode = $0 })) {
                                ForEach(BackgroundMode.allCases, id: \.self) { mode in
                                    Text(LocalizedStringKey("background." + mode.rawValue)).tag(mode)
                                        .accessibilityIdentifier("background." + mode.rawValue)
                                }
                            } label: { Text("background.title") }
                        } label: {
                            Image(systemName: "sun.max").frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .menuStyle(.borderlessButton)
                        .tint(LearnInk.paper)
                        .background(LearnInk.paper.opacity(0.12), in: Circle())
                        .frame(width: 44, height: 44)
                        .accessibilityLabel(Text("background.title"))
                        .accessibilityValue(Text(LocalizedStringKey("background." + composition.backgroundMode.rawValue)))
                        .accessibilityIdentifier("home.background")
                    }
                    Text("home.offline")
                        .font(.subheadline)
                        .foregroundStyle(LearnInk.paper.opacity(0.85))
                        .accessibilityIdentifier("home.offline")
                    if let today=try? DatePolicy.koreaToday(composition.now()) {Text("trip.koreaToday \(TravelDateDisplay.date(today, locale: composition.displayLocale))")}
                    if composition.previewsCandidateContent {
                        Text("content.candidatePreview").font(.caption).accessibilityIdentifier("content.candidatePreview")
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(LearnInk.paper)
                .background(LearnInk.veil, in: RoundedRectangle(cornerRadius: 28))

                HomeLearningSummary(composition: composition)
                    .padding(18).frame(maxWidth:.infinity, alignment:.leading)
                    .foregroundStyle(LearnInk.paper)
                    .background(LearnInk.veil, in: RoundedRectangle(cornerRadius:24))
                VStack(alignment:.leading, spacing:12) {
                    Text("quiz").font(LearnInk.title(24))
                    if let error = composition.quizSession.error {
                        Text(LocalizedStringKey(error))
                        Button("storage.retry") { Task { await composition.quizSession.prepare(composition) } }
                    } else if let result = composition.quizSession.results.last {
                        Text("quiz.first \(result.run.outcomes.filter {$0 == .first}.count)")
                        if result.run.choiceCount == 4 { Text("quiz.hintCount \(result.run.outcomes.filter {$0 == .hint}.count)") }
                        Text("quiz.miss \(result.run.outcomes.filter {$0 == .miss}.count)")
                    } else if composition.quizSession.history != nil {
                        Text("home.quiz.empty").accessibilityIdentifier("home.quiz.empty")
                    } else { ProgressView() }
                }.padding(18).frame(maxWidth:.infinity, alignment:.leading)
                    .foregroundStyle(LearnInk.ink).background(LearnInk.sheet,in:RoundedRectangle(cornerRadius:24))
                VStack(alignment:.leading, spacing:12) {
                    Text("trip").font(LearnInk.title(24))
                    if let error=composition.travelSession.error {
                        Text(LocalizedStringKey(error))
                        Button("storage.retry") { Task { await composition.travelSession.prepare(composition) } }
                    } else if !composition.travelSession.ready { ProgressView() }
                    else if composition.travelSession.catalog.trips.isEmpty { Text("empty.trip") }
                    ForEach(composition.travelSession.catalog.trips,id:\.id) { trip in
                        VStack(alignment:.leading,spacing:4) {
                            Text(trip.name).font(.headline)
                            Text(TravelDateDisplay.date(trip.startDate,locale:composition.displayLocale) + " – " + TravelDateDisplay.date(trip.endDate,locale:composition.displayLocale))
                                .font(.subheadline).accessibilityIdentifier("home.trip.dates.\(trip.id)")
                        }
                    }
                }.padding(18).frame(maxWidth:.infinity, alignment:.leading)
                    .foregroundStyle(LearnInk.paper).background(LearnInk.veil,in:RoundedRectangle(cornerRadius:24))
                VStack(alignment:.leading, spacing: 12) {
                    if composition.diarySession.ready {
                        Text("diary.homeCount \(composition.diarySession.book.records.count)").accessibilityIdentifier("diary.homeCount")
                    } else if let error=composition.diarySession.error {
                        Text(LocalizedStringKey(error)).accessibilityIdentifier("home.diaryError")
                        Button("storage.retry") {Task {await composition.diarySession.prepare(composition)}}
                            .disabled(composition.diarySession.busy).accessibilityIdentifier("home.diaryRetry")
                    } else {ProgressView()}
                    ForEach(composition.travelSession.catalog.trips,id:\.id) {trip in
                        NavigationLink(destination:DiaryView(composition:composition,automaticTodayTripID:trip.id)) {Text("diary.todayNamed \(trip.name)")}.accessibilityIdentifier("diary.today.\(trip.name)")
                    }
                }.padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(LearnInk.ink)
                    .background(LearnInk.sheet, in: RoundedRectangle(cornerRadius: 24))
            }
            .padding(.horizontal, 18).padding(.vertical, 16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(LearnLandscape())
        .navigationTitle((Bundle.main.path(forResource: composition.displayLocale, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main).localizedString(forKey: "home.title", value: nil, table: nil))
        .navigationBarTitleDisplayMode(.inline)
        .task {await composition.travelSession.prepare(composition);await composition.diarySession.prepare(composition);await composition.quizSession.prepare(composition)}
    }
}

struct FeatureShellView: View {
    let feature: Feature

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: feature.symbol)
                .font(.system(size: 36, weight: .medium))
                .accessibilityHidden(true)
            Text(feature.emptyKey)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("empty.\(feature.id)")
            Text("feature.offline")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(Text(feature.titleKey))
    }
}

enum Feature: String, CaseIterable, Identifiable, Hashable {
    case learn, quiz, trip, diary, book

    var id: String { rawValue }

    var titleKey: LocalizedStringKey { LocalizedStringKey(rawValue) }

    var emptyKey: LocalizedStringKey { LocalizedStringKey("empty.\(rawValue)") }

    var symbol: String {
        switch self {
        case .learn: "character.book.closed"
        case .quiz: "checklist"
        case .trip: "calendar"
        case .diary: "book.closed"
        case .book: "books.vertical"
        }
    }
}
