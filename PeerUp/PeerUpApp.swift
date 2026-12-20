import SwiftUI

@main struct PeerUpApp: App {
    @State private var store = AppStore()
    @AppStorage("peerup.introSeen.v2")private var introSeen=false
    private var appScheme:ColorScheme {
        #if DEBUG
        if let page=GalleryFixture.page,page=="video-call" || page=="voice-call"{return .dark}
        #endif
        return .light
    }
    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .tint(Theme.accent)
                .preferredColorScheme(appScheme)
                .modifier(ClerkEnvironment())
                .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)){_ in Task{await store.reduceMemory()}}
                .onOpenURL{url in Task{do{_=try await ClerkBridge.instance?.handle(url)}catch{store.actionError="Giriş bağlantısı tamamlanamadı. Clerk ile tekrar giriş yap."}}}
                .task(id:ClerkBridge.identity){await store.syncClerkUser()}
                .task {
                    await store.waitForClerk()
                    #if DEBUG
                    if ProcessInfo.processInfo.arguments.contains("--ai-privacy-smoke-test"){await NativeSmoke.runAIPrivacy()}
                    if ProcessInfo.processInfo.arguments.contains("--pip-art-smoke-test"){NativeSmoke.runPipArt()}
                    if ProcessInfo.processInfo.arguments.contains("--recap-smoke-test"){await NativeSmoke.runRecap()}
                    if ProcessInfo.processInfo.arguments.contains("--remote-access-smoke-test"){await NativeSmoke.runRemoteAccess()}
                    if ProcessInfo.processInfo.arguments.contains("--performance-smoke-test"){await NativeSmoke.runPerformance()}
                    if ProcessInfo.processInfo.arguments.contains("--messaging-smoke-test"){await NativeSmoke.runMessaging()}
                    if ProcessInfo.processInfo.arguments.contains("--api-smoke-test") { await NativeSmoke.run() }
                    if ProcessInfo.processInfo.arguments.contains("--certificate-pdf-preview") {NativeSmoke.renderCertificatePreview()}
                    if ProcessInfo.processInfo.arguments.contains("--clerk-connection-test") { await NativeSmoke.runClerkConnection() }
                    #endif
                }
        }
    }
}

struct RootView: View {
    @Environment(\.accessibilityReduceMotion)private var systemMotion
    @AppStorage("peerup.reduceMotion")private var localMotion=false
    @AppStorage("peerup.introSeen.v2")private var introSeen=false
    @State private var createAccount=false
    @Environment(AppStore.self) private var store
    var body: some View {
        Group {
            #if DEBUG
            if GalleryFixture.page != nil { ScreenshotRouter() } else { accountContent }
            #else
            accountContent
            #endif
        }
        .environment(\.peerReduceMotion,systemMotion || localMotion)
        .overlay(alignment:.top){if let id=store.social.lastUnlocked,let d=BadgeDefinition.all.first(where:{$0.id==id}){HStack(spacing:12){BadgeMark(definition:d,size:44);VStack(alignment:.leading,spacing:4){Text("Bir iz daha bıraktın.").font(.caption).foregroundStyle(.secondary);Text(d.title).font(.headline)};Spacer();Button{store.social.lastUnlocked=nil}label:{Image(systemName:"xmark").frame(width:32,height:32)}.accessibilityLabel("Rozet bildirimini kapat")}.padding(14).background(.white,in:RoundedRectangle(cornerRadius:24)).shadow(color:.black.opacity(0.08),radius:15,y:8).padding(14)}}
        .task(id:store.social.lastUnlocked){let badge=store.social.lastUnlocked;guard badge != nil else{return};do{try await Task.sleep(for:.seconds(4));if store.social.lastUnlocked==badge{store.social.lastUnlocked=nil}}catch{}}
        .alert("İşlem tamamlanamadı", isPresented: Binding(get: { store.actionError != nil }, set: { if !$0 { store.actionError = nil } })) {
            Button("Tamam") { store.actionError = nil }
        } message: { Text(store.actionError ?? "") }
    }
    private var accountContent:some View {Group{if store.pendingClerkDeletion{ClerkDeletionView()}else if store.authStartupError != nil{ClerkRecoveryView()}else if store.isLoading && !store.data.onboarded{AccountSkeletonView(preview:store.launchPreview)}else if ClerkBridge.userID == nil && !store.isScreenshotPreview{if introSeen{ClerkSignInView(createAccount:createAccount)}else{PeerUpWelcomeView(onStart:{createAccount=true;introSeen=true},onLogin:{createAccount=false;introSeen=true})}}else if store.data.onboarded{MainView()}else{OnboardingView()}}}

}

struct MainView: View {
    @Environment(AppStore.self)private var store
    @State private var selected:RootTab = .home
    @State private var paths:[[Route]] = Array(repeating:[],count:5)
    @State private var keyboardVisible=false
    @State private var visited:Set<Int>=[0]
    init(initialTab:RootTab = .home, initialPath:[Route] = []) {
        _selected=State(initialValue:initialTab)
        _visited=State(initialValue:[initialTab.rawValue])
        var initial=Array(repeating:[Route](),count:RootTab.allCases.count)
        initial[initialTab.rawValue]=initialPath
        _paths=State(initialValue:initial)
    }
    private func tabPath(_ tab:RootTab)->Binding<[Route]>{Binding(get:{paths[tab.rawValue]},set:{paths[tab.rawValue]=$0})}
    var body:some View {
        // The dock is a layout sibling, never an overlay on a TabView. Every pushed
        // page receives the actual remaining height, including its own action footer.
        VStack(spacing:0){
        ZStack{ForEach(RootTab.allCases.filter{visited.contains($0.rawValue)},id:\.rawValue){tab in
            NavigationStack(path:tabPath(tab)) {
                Group{switch tab{case .home:LearnHomeView(path:tabPath(tab));case .tutors:MatchesView();case .sessions:SessionsView();case .activity:ActivityView();case .profile:SocialProfileView()}}
            .navigationDestination(for:Route.self){route in
                switch route {
                case .badgeGuide:BadgeGuideView();case .pip:PipStoryView();case .courses:CoursesView();case .courseBuilder:CourseBuilderView();case .course(let id):CoursePathView(id:id);case .courseLesson(let course,let lesson):CourseLessonView(courseID:course,lessonID:lesson);case .courseTutors(let subject):MatchesView(preferences:DiscoveryPreferences(subject:subject));case .focus:FocusSessionView()
                case .library:LearningLibraryView()
                case .workshop: AIWorkshopView()
                case .learningItem(let id): AIItemView(id:id)
                case .certificates: CertificatesView()
                case .ratings(let id): TutorRatingsView(tutorID:id)
                case .tutorInvitations: SessionsView(initialSegment:"Davetler")
                case .connections(let id,let following): ConnectionsView(id:id,following:following)
                case .publicProfile(let id): SocialProfileView(userID:id)
                case .profileStudio: ProfileStudioView()
                case .profileBanners: ProfileBannerSettingsView()
                case .achievements: AchievementsView()
                case .community: CommunityView()
                case .leaderboard: LeaderboardView()
                case .inbox: InboxView()
                case .dm(let id): DMView(id:id)
                case .history: LearningHistoryView()
                case .tutorWorkspace: TutorWorkspaceView()
                case .tutorProgram: TutorProgramView()
                case .accountVerification: AccountVerificationView()
                case .settings: ProfileView()
                case .matches: MatchesView()
                case .finder: FinderView()
                case .savedTutors: SavedTutorsView()
                case .howItWorks: HowItWorksView()
                case .studyGuide: StudyGuideView()
                case .prepare(let id): SessionPreparationView(id:id)
                case .peer(let peer): PeerDetailView(peer:peer)
                case .sessions: SessionsView()
                case .session(let id): SessionDetailView(id:id)
                case .messages(let id): MessagesView(id:id)
                case .recap(let id): LessonRecapView(id:id)
                case .reflection(let id): ReflectionView(id:id)
                case .offer: OfferView()
                case .buddy: AIWorkshopView()
                case .plan: PlanView()
                case .profile: SocialProfileView()
                case .privacy: PrivacyView()
                case .tutorApply: TutorApplyView()
                case .admin: CoordinatorView()
                }
            }
            }
            .environment(\.isRootTabActive,selected==tab)
            .scrollDismissesKeyboard(.interactively)
            .toolbar{ToolbarItemGroup(placement:.keyboard){Spacer();Button("Bitti"){UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)}}}
            .opacity(selected==tab ? 1:0)
            .allowsHitTesting(selected==tab)
            .accessibilityHidden(selected != tab)
            .zIndex(selected==tab ? 1:0)
        }}
        .frame(maxWidth:.infinity,maxHeight:.infinity).clipped()
        if !keyboardVisible{PremiumTabBar(selected:Binding(get:{selected},set:{tab in
            if selected==tab,!paths[tab.rawValue].isEmpty{paths[tab.rawValue]=[]}
            else{visited.insert(tab.rawValue);selected=tab}
        }))}
        }
        .background(Theme.canvas)
        .tint(Theme.accent)
        .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardWillChangeFrameNotification)){note in
            guard let frame=note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else{return}
            keyboardVisible=frame.minY<UIScreen.main.bounds.height && frame.height>0
        }
        .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardWillHideNotification)){_ in keyboardVisible=false}
        .task{await store.social.profile(store.data.userID)}
    }
}
