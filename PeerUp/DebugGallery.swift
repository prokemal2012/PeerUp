#if DEBUG
import CryptoKit
import SwiftUI

// Explicit screenshot fixtures. Never installed in normal accounts or Release builds.
@MainActor enum GalleryFixture {
    static var page:String? {let args=ProcessInfo.processInfo.arguments;guard let i=args.firstIndex(of:"--screenshot-page"),args.indices.contains(i+1) else{return nil};return args[i+1]}
    static let sessionID=UUID(uuidString:"11111111-1111-1111-1111-111111111111")!
    static var peers:[Peer]{[
        Peer(id:"gallery-ada",name:"Ada Yılmaz",subject:"Matematik",subjects:["Matematik","Fizik"],topic:"Zor soruları küçük adımlara bölelim.",needs:"",grade:11,days:["Pzt","Çar","Cum"],time:"16:00–18:00",emoji:"",colorIndex:0,bio:"Bir örneği birlikte çözüp sonra senin anlatmanı seviyorum. Fonksiyonlar ve denklemler üzerine çalışabiliriz.",format:"Çevrim içi",experience:"Okul çalışma grubunda arkadaşlarımla matematik pratiği yapıyorum.",reviewed:true),
        Peer(id:"gallery-deniz",name:"Deniz Kaya",subject:"Matematik",subjects:["Matematik","Bilgisayar"],topic:"Formülleri ezberlemek yerine anlayalım.",needs:"",grade:12,days:["Sal","Çar"],time:"15:00–17:00",emoji:"",colorIndex:1,bio:"Görseller ve günlük örneklerle çalışmayı seviyorum. Senin hızında ilerleriz.",format:"Her ikisi de",experience:"İki yıldır okulun akran öğrenme kulübüne katılıyorum.",reviewed:true),
        Peer(id:"gallery-ece",name:"Ece Aksoy",subject:"İngilizce",subjects:["İngilizce","Fransızca"],topic:"Konuşarak, hata yaparak, birlikte öğrenelim.",needs:"",grade:11,days:["Pzt","Per"],time:"16:00–19:00",emoji:"",colorIndex:2,bio:"Kısa konuşma pratikleri ve kelime oyunlarıyla yeni bir dili keşfedelim.",format:"Okulda",experience:"Dil kulübünde konuşma oturumları düzenliyorum.",reviewed:true)
    ]}
    static var application:TutorApplication{TutorApplication(id:"gallery-application",subjects:["Fransızca"],headline:"Fransızcayı birlikte keşfedelim",bio:"Kısa konuşma pratikleriyle çalışmayı seviyorum.",experience:"Okulun dil kulübünde akran desteği veriyorum.",days:["Pzt","Çar"],start:"16:00",end:"18:00",format:"Çevrim içi",status:"pending",reviewNote:"",createdAt:"2026-10-10",userID:"gallery",name:"Zeynep",email:"sample@peerup.local")}
    static func populate(_ store:AppStore){
        store.data.onboarded=true;store.data.userID="screenshot-only";store.data.profile.name="Zeynep";store.data.profile.realName="Zeynep Yılmaz";store.data.profile.username="zeynep_ogreniyor";store.data.profile.age=16;store.data.email="sample@peerup.local";store.data.role="admin";store.tutors=peers
        store.data.plan=StudyPlan(subject:"Matematik",topic:"Fonksiyonlar",goal:"Temelleri anlamak",steps:[StudyStep(id:UUID(),title:"Hatırla",detail:"Bildiklerini üç kısa cümleyle yaz.",minutes:5,done:true),StudyStep(id:UUID(),title:"Bir örneği incele",detail:"Her adımın nedenini kendine sor.",minutes:10,done:true),StudyStep(id:UUID(),title:"Birlikte uygula",detail:"Benzer bir örneği bir arkadaşına anlat.",minutes:10,done:false),StudyStep(id:UUID(),title:"Sonraki adım",detail:"Zorlandığın bir noktayı seç.",minutes:5,done:false)])
        let messages=[SessionMessage(id:"m1",senderName:"Ada",text:"Merhaba! Fonksiyonlarla ilgili hangi konuda çalışmak istersin?",date:Date().addingTimeInterval(-600),isMine:false),SessionMessage(id:"m2",senderName:"Zeynep",text:"Bileşke fonksiyonlarda birkaç örneği birlikte çözebiliriz.",date:Date().addingTimeInterval(-300),isMine:true)]
        let s=StudySession(id:sessionID,peerName:"Ada Yılmaz",peerID:peers[0].id,isTutor:false,subject:"Matematik",topic:"Bileşke fonksiyonlar",date:Date().addingTimeInterval(86400),duration:45,format:"Çevrim içi",status:.scheduled,notes:"Birlikte iki örnek çözmek istiyorum.",reflection:"Örnekleri anlatmak konuyu anlamama yardımcı oldu.",feedback:"Faydalıydı",completedAt:nil,messages:messages)
        store.data.sessions=[s]
        var pending=s;pending.id=UUID();pending.status = .pending;store.data.sessions.append(pending)
        var completed=s;completed.id=UUID();completed.status = .completed;completed.date=Date().addingTimeInterval(-3600);completed.completedAt=Date();store.data.sessions.append(completed)
        store.data.offers=[SupportOffer(subject:"Fransızca",topic:"Günlük konuşma",detail:"Kısa diyaloglarla pratik yapabiliriz.")]
        store.applications=[application]
        store.adminReports=[AdminReport(id:"r1",reason:"Teknik sorun",detail:"Mesaj ekranında bağlantı sorunu yaşadım.",status:"pending",created:"2026-10-10")]
        populateSocial(store)
        switch page {
        case "saved":store.screenshotSavedIDs=[peers[0].id,peers[1].id]
        case "tutors-empty":store.tutors=[]
        case "tutors-no-results":store.tutors=[peers[2]]
        case "tutors-error":store.tutors=[];store.tutorError="Sunucuya ulaşılamıyor. Bağlantını kontrol ederek yeniden dene."
        case "tutors-loading":store.tutors=[];store.isLoadingTutors=true
        case "sessions-empty","notifications-empty","activity-empty":store.data.sessions=[]
        case "messages-empty":store.data.sessions[0].messages=[]
        case "notifications":store.data.sessions[0].status = .incoming
        case "session-cancelled":store.data.sessions[0].status = .cancelled
        case "session-pending":store.data.sessions[0].status = .pending
        case "session-incoming":store.data.sessions[0].status = .incoming
        case "recap","recap-empty","recap-error","recap-loading","recap-success","recap-tutor","recap-editor":store.data.sessions[0].status = .completed;store.data.sessions[0].isTutor=["recap-tutor","recap-editor"].contains(page ?? "");store.data.sessions[0].completedAt=Date()
        case "session-completed":store.data.sessions[0].status = .completed;store.data.sessions[0].completedAt=Date()
        case "session-missing":store.data.sessions=[]
        case "plan-complete":if var plan=store.data.plan{for i in plan.steps.indices{plan.steps[i].done=true};store.data.plan=plan}
        case "plan-empty":store.data.plan=nil
        case "educator-reviewing","educator-qualified","educator-manual","educator-unavailable","educator-needs-work":
            var a=application;a.assessmentID="sample-assessment";a.teachingDemo=EducatorFixtures.demo;a.aiReview=EducatorFixtures.qualified
            if page=="educator-qualified"{a.status="pending"}
            if page=="educator-reviewing"{a.aiReview=EducatorAIReview(status:"reviewing",summary:"Öğretim örneği iki bağımsız incelemeyle değerlendiriliyor.")}
            if page=="educator-manual"{a.aiReview?.decision="manual";a.aiReview?.summary="İki inceleme aynı sonuca ulaşamadı. Koordinatör öğretim örneğini inceleyecek."}
            if page=="educator-unavailable"{a.aiReview=EducatorAIReview(status:"unavailable",summary:"AI hizmetine ulaşılamadı. Başvurun kaydedildi; incelemeyi yeniden başlatabilirsin.")}
            if page=="educator-needs-work"{a.status="rejected";a.aiReview?.decision="improve";a.aiReview?.criteria?[2].score=2;a.aiReview?.summary="Çözüm doğru, ama öğrencinin bağımsız denemesi ve bir ipucu eksik.";a.reviewNote=a.aiReview?.summary ?? ""}
            store.data.tutorApplication=a
        case "application-pending","application-sent":store.data.tutorApplication=application
        case "application-approved":var a=application;a.status="approved";store.data.tutorApplication=a
        case "application-rejected":var a=application;a.status="rejected";a.reviewNote="Çalışma yöntemini biraz daha ayrıntılı anlatır mısın?";store.data.tutorApplication=a
        case "profile-empty":if var p=store.social.mine{p.profile.bio="";p.profile.blocks=[];p.profile.featuredBadges=[];p.achievements=[];p.learning=ProfileLearning(completedLessons:0,completedCourses:0,activeDays:0,weekly:(0..<7).map{ProfileLearningDay(day:"2026-10-"+String(format:"%02d",7+$0),count:0)});store.social.profiles[p.id]=p}
        case "community-empty":store.social.people=[]
        case "inbox-empty":store.social.conversations=[]
        case "inbox-loading":store.social.conversations=[];store.social.loadingInbox=true
        case "dm-loading":store.social.conversations=[]
        case "dm-failed":store.social.pending["gallery-dm"]=[PendingDirectMessage(id:"preview-failed",kind:"text",text:"Sorunun fotoğrafını birazdan paylaşacağım.",mediaID:nil,failed:true)]
        case "leaderboard-empty":store.social.leaderboard=[]
        case "coordinator-empty":store.applications=[]
        default:break
        }
    }
    private static func populateSocial(_ store:AppStore){
        let bird=PipArtCache.images.first?.jpegData(compressionQuality:0.8)
        if let bird{store.social.previewMedia["gallery-photo"]=bird;if let cover=LearningArtCache.banners.first?.jpegData(compressionQuality:0.8){store.social.previewMedia["gallery-cover"]=cover}}
        let earned=["spark","bridge","hello"]
        let badges=BadgeDefinition.all.map{EarnedBadge(id:$0.id,progress:earned.contains($0.id) ? 1:0,target:$0.id=="constellation" ? 5:1,earnedAt:earned.contains($0.id) ? Date():nil)}
        var social=SocialProfile();social.headline="Matematikte meraklı, Fransızcada paylaşımcı.";social.bio="Bir örneği kendi kelimelerimle anlatınca daha iyi öğreniyorum. **Birlikte denemeye varım.**";social.avatarID="gallery-photo";social.bannerID="pip-sky";social.featuredBadges=earned;social.blocks=[ProfileBlock(kind:"text",title:"Şu sıralar keşfettiğim",content:"Fonksiyonlar, dil pratiği ve soruların arkasındaki fikirler."),ProfileBlock(kind:"image",title:"Merak köşem",content:"gallery-cover"),ProfileBlock(kind:"link",title:"Çalışma notlarım",content:"https://example.com/study-notes")]
        var mine=PublicProfile(id:store.data.userID,name:"Zeynep",grade:11,needs:["Matematik"],offers:["Fransızca"],role:"student",profile:social,achievements:badges,followers:3,following:2,isFollowing:false,completedSessions:1);mine.username="zeynep_ogreniyor";mine.joinedAt=Date().addingTimeInterval(-86400*30);mine.learning=ProfileLearning(completedLessons:8,completedCourses:1,activeDays:5,weekly:(0..<7).map{ProfileLearningDay(day:"2026-10-"+String(format:"%02d",7+$0),count:[1,2,0,3,1,0,1][$0])})
        var ada=mine;ada.id=peers[0].id;ada.name="Ada Yılmaz";ada.username="ada_matematik";ada.role="tutor";ada.profile.headline="Zor soruları küçük adımlara bölelim.";ada.isFollowing=true
        var deniz=ada;deniz.id=peers[1].id;deniz.name="Deniz Kaya";deniz.username="deniz_kaya";deniz.isFollowing=false
        store.social.profiles=[mine.id:mine,ada.id:ada,deniz.id:deniz];store.social.people=[ada,deniz]
        store.social.connections[mine.id+"followers"]=[ada,deniz];store.social.connections[mine.id+"following"]=[ada]
        store.social.leaderboard=[BoardEntry(id:ada.id,name:ada.name,avatarID:"gallery-photo",points:300,completedSessions:3),BoardEntry(id:mine.id,name:mine.name,avatarID:"gallery-photo",points:100,completedSessions:1)]
        let messages=[DirectMessage(id:"d1",kind:"text",text:"Merhaba, bir örneği birlikte çözmeye ne dersin?",mediaID:nil,date:Date().addingTimeInterval(-500),isMine:false),DirectMessage(id:"d2",kind:"text",text:"Harika! Bileşke fonksiyonlarda takıldığım bir soru var.",mediaID:nil,date:Date().addingTimeInterval(-300),isMine:true),DirectMessage(id:"d3",kind:"image",text:"",mediaID:"gallery-cover",date:Date().addingTimeInterval(-100),isMine:true)]
        var c=Conversation(id:"gallery-dm",peerID:ada.id,peerName:ada.name,avatarID:"gallery-photo",status:"accepted",isInitiator:true,messages:messages,calls:[])
        if page=="dm-request"{c.status="pending";c.isInitiator=false;c.messages=Array(messages.prefix(1))}
        if page=="call-invitation"{c.calls=[PeerCall(id:"gallery-call",conversationID:c.id,kind:"video",status:"ringing",isCaller:false,createdAt:Date(),secret:nil)]}
        store.social.conversations=[c]
        if page=="tutor-workspace" || page=="tutor-invitations"{var a=application;a.status="approved";store.data.tutorApplication=a;store.data.sessions[0].isTutor=true;store.data.sessions[1].status = .incoming}
    }

}
struct BannerGalleryPreview:View {
    @State private var draft=SocialProfile()
    var body:some View{ProfileBannerPicker(draft:$draft)}
}
enum AuthLayoutFixture {
    static let pages:Set<String>=["login","signup","auth-code","auth-forgot","auth-reset","login-error"]
    static func preview(_ page:String)->String {switch page{case "signup":return "signup";case "auth-code":return "code";case "auth-forgot":return "forgot";case "auth-reset":return "reset";case "login-error":return "error";default:return "login"}}
}
struct ScreenshotRouter:View {
    @Environment(AppStore.self)private var store
    @State private var path:[Route]=[]
    var body:some View {Group{if let page=GalleryFixture.page,AuthLayoutFixture.pages.contains(page){ClerkSignInView(preview:AuthLayoutFixture.preview(page))}else if GalleryFixture.page?.hasPrefix("onboarding-")==true{OnboardingView()}else if GalleryFixture.page=="welcome"{PeerUpWelcomeView(onStart:{},onLogin:{})}else if GalleryFixture.page=="account-loading"{AccountSkeletonView()}else if GalleryFixture.page=="account-cached"{AccountSkeletonView(preview:CachedLaunchPreview(displayName:"Zeynep",weeklyGoal:3,completedSessions:1,updatedAt:Date(),completedPractices:8,accuracy:86))}else if ProcessInfo.processInfo.arguments.contains("--layout-audit"){MainView(initialTab:auditTab,initialPath:auditRoute.map{[$0]} ?? [])}else{gallery}}.modifier(LayoutAuditProbe())}
    private var gallery:some View {NavigationStack(path:$path){content.navigationDestination(for:Route.self){r in switch r{case .badgeGuide:BadgeGuideView();case .pip:PipStoryView();case .courses:CoursesView();case .courseBuilder:CourseBuilderView();case .course(let id):CoursePathView(id:id);case .courseLesson(let course,let lesson):CourseLessonView(courseID:course,lessonID:lesson);case .courseTutors(let subject):MatchesView(preferences:DiscoveryPreferences(subject:subject));case .focus:FocusSessionView();case .library:LearningLibraryView();case .workshop:AIWorkshopView();case .learningItem(let id):AIItemView(id:id);case .certificates:CertificatesView();case .ratings(let id):TutorRatingsView(tutorID:id);case .tutorInvitations: SessionsView(initialSegment:"Davetler")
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
                case .accountVerification:AccountVerificationView()
                case .settings: ProfileView()
                case .matches:MatchesView();case .finder:FinderView();case .savedTutors:SavedTutorsView();case .howItWorks:HowItWorksView();case .studyGuide:StudyGuideView();case .prepare(let id):SessionPreparationView(id:id);case .peer(let p):PeerDetailView(peer:p);case .sessions:SessionsView();case .session(let id):SessionDetailView(id:id);case .messages(let id):MessagesView(id:id);case .recap(let id):LessonRecapView(id:id);case .reflection(let id):ReflectionView(id:id);case .offer:OfferView();case .buddy:BuddyView();case .plan:PlanView();case .profile:ProfileView();case .privacy:PrivacyView();case .tutorApply:TutorApplyView();case .admin:CoordinatorView()}}}.modifier(GalleryTabChrome(tab:rootTab))}
    private var auditTab:RootTab {switch GalleryFixture.page{case "verification","email-code","profile","profile-studio","profile-banners","achievements","account-settings","account-logout","privacy","application","educator-demo":return .profile;case "tutors","tutors-loading","tutors-empty","tutors-error","tutors-no-results","saved","saved-empty":return .tutors;case "sessions","sessions-empty","recap","recap-empty","recap-error","recap-loading","recap-success","recap-tutor","recap-editor":return .sessions;case "activity","activity-empty":return .activity;default:return .home}}
    private var auditRoute:Route? {if GalleryFixture.page?.hasPrefix("lesson-")==true && GalleryFixture.page != "lesson-chat"{return .courseLesson("sample-course","sample-lesson-2")};if GalleryFixture.page?.hasPrefix("checkpoint-")==true || GalleryFixture.page?.hasPrefix("road-")==true || GalleryFixture.page=="course-special-node"{return .course("sample-course")};switch GalleryFixture.page{case "verification","email-code":return .accountVerification;
    case "course-builder","ai-permission":return .courseBuilder
    case "lesson-chat":return .learningItem("sample-lesson")
    case "courses","courses-empty","courses-error":return .courses
    case "course-start","course-after","course-final","course-path","course-path-lower","course-node","course-locked-node","course-complete","course-extended","course-seam","road-worlds","road-spring","road-summer","road-mountains","road-river","road-forest","road-beach","road-night","road-clouds","road-autumn","road-winter","road-space","road-city":return .course("sample-course")
    case "course-lesson","course-sections":return .courseLesson("sample-course","sample-lesson-2")
    case "profile-studio":return .profileStudio
    case "profile-banners":return .profileBanners
    case "application","educator-demo":return .tutorApply
    case "ratings","ratings-empty","ratings-error":return .ratings(GalleryFixture.peers[0].id)
    case "saved","saved-empty":return .savedTutors
    case "achievements":return .achievements
    case "privacy":return .privacy
    case "account-settings","account-logout":return .settings
    case "library":return .library
    case "workshop":return .workshop
    case "history":return .history
    case "community","community-empty":return .community
    case "leaderboard":return .leaderboard
    case "inbox","inbox-loading","inbox-empty":return .inbox
    case "dm","dm-request","call-invitation","dm-loading","dm-failed","dm-attachments":return .dm("gallery-dm")
    case "plan":return .plan
    case "offer":return .offer
    case "focus":return .focus
    case "certificates":return .certificates
    case "recap","recap-empty","recap-error","recap-loading","recap-success","recap-tutor","recap-editor":return .recap(GalleryFixture.sessionID)
    case "pip","pip-empty":return .pip
    case "session":return .session(GalleryFixture.sessionID)
    case "session-completed":return .session(GalleryFixture.sessionID)
    case "messages":return .messages(GalleryFixture.sessionID)
    case "public-profile":return .publicProfile(GalleryFixture.peers[0].id)
    default:return nil}}
    private var rootTab:RootTab?{let p=GalleryFixture.page ?? "";if p.hasPrefix("tutors"){return .tutors};if p=="sessions" || p=="sessions-empty"{return .sessions};if p.hasPrefix("activity"){return .activity};if p=="profile"{return .profile};return nil}
    @ViewBuilder private var content:some View {
        let page=GalleryFixture.page ?? "home"
        switch page {
        case "badge-guide":BadgeGuideView()
        case "auth-reset":ClerkSignInView(preview:"reset")
        case "auth-recovery":ClerkRecoveryView()
        case "following":ConnectionsView(id:store.data.userID,following:true)
        case "pip","pip-empty":PipStoryView()
        case "courses","courses-empty","courses-error":CoursesView()
        case "course-builder","course-generating","course-error","ai-permission":CourseBuilderView()
        case "course-start","course-after","course-final","course-path","course-path-lower","course-complete","course-extended","course-seam","course-node","course-locked-node":CoursePathView(id:"sample-course")
        case "road-worlds":RoadThemePicker()
        case "road-halloween":CoursePathView(id:"sample-course",previewTheme:.halloween)
        case "road-christmas":CoursePathView(id:"sample-course",previewTheme:.christmas)
        case "road-summer":CoursePathView(id:"sample-course",previewTheme:.summer)
        case "road-spring":CoursePathView(id:"sample-course",previewTheme:.spring)
        case "road-winter":CoursePathView(id:"sample-course",previewTheme:.winter)
        case "road-math":CoursePathView(id:"sample-course",previewTheme:.math)
        case "road-science":CoursePathView(id:"sample-course",previewTheme:.science)
        case "road-english":CoursePathView(id:"sample-course",previewTheme:.english)
        case "road-space":CoursePathView(id:"sample-course",previewTheme:.space)
        case "course-lesson","course-preparing","course-prepare-error","course-guided-practice","course-feedback","course-feedback-error","course-feedback-loading":CourseLessonView(courseID:"sample-course",lessonID:"sample-lesson-2")
        case "course-failed":CoursePracticeView(courseID:"sample-course",lesson:CourseFixtures.lesson,previewResult:CourseFixtures.failedResult)
        case "course-practice":CoursePracticeView(courseID:"sample-course",lesson:CourseFixtures.lesson)
        case "course-result":CoursePracticeView(courseID:"sample-course",lesson:CourseFixtures.lesson,previewResult:CourseFixtures.result)
        case "course-video":TeachingVideoView(video:CourseFixtures.lesson.videos[0])
        case "course-tutors":MatchesView(preferences:DiscoveryPreferences(subject:"Matematik"))
        case "account-loading":AccountSkeletonView()
        case "account-cached":AccountSkeletonView(preview:CachedLaunchPreview(displayName:"Zeynep",weeklyGoal:3,completedSessions:1,updatedAt:Date(),completedPractices:8,accuracy:86))
        case "welcome":PeerUpWelcomeView(onStart:{},onLogin:{})
        case "onboarding-intro":OnboardingView()
        case "onboarding-error","onboarding-account","onboarding-subjects","onboarding-goal","onboarding-availability","onboarding-review":OnboardingView()
        case "clerk-deletion":ClerkDeletionView()
        case "login":ClerkSignInView(preview:"login")
        case "signup":ClerkSignInView(preview:"signup")
        case "auth-code":ClerkSignInView(preview:"code")
        case "auth-forgot":ClerkSignInView(preview:"forgot")
        case "login-error":ClerkSignInView(preview:"error")
        case "ai-lesson":LessonPlayerView(item:LearningFixtures.lessonItem)
        case "ai-teacher":LessonChatView(item:LearningFixtures.lessonItem)
        case "written-quiz":WrittenQuizView(item:LearningFixtures.writtenItem)
        case "written-result":WrittenQuizView(item:LearningFixtures.writtenItem,previewResult:LearningFixtures.writtenResult)
        case "library":LearningLibraryView()
        case "focus":FocusSessionView()
        case "focus-active":FocusSessionView(previewActive:true)
        case "personal-note":PersonalNoteEditor{}
        case "home":MainView().toolbar(.hidden,for:.navigationBar)
        case "tutors","tutors-empty","tutors-error","tutors-loading":MatchesView()
        case "tutors-no-results":MatchesView(preferences:DiscoveryPreferences(subject:"Matematik"))
        case "finder":FinderView()
        case "filters":ScrollView{DiscoveryFilters(preferences:.constant(DiscoveryPreferences(subject:"Matematik"))).padding(20)}.navigationTitle("Tercihlerin")
        case "saved","saved-empty":SavedTutorsView()
        case "how-it-works":HowItWorksView()
        case "study-guide":StudyGuideView()
        case "preparation-complete":SessionPreparationView(id:GalleryFixture.sessionID,previewComplete:true)
        case "preparation":SessionPreparationView(id:GalleryFixture.sessionID)
        case "tutor-profile":PeerDetailView(peer:GalleryFixture.peers[0])
        case "booking":BookingView(peer:GalleryFixture.peers[0])
        case "booking-error":BookingView(peer:GalleryFixture.peers[0],initialError:"Bu zaman aralığı uygun değil. Başka bir saat seç.")
        case "request-sent":RequestSentView(name:"Ada Yılmaz",subject:"Matematik",date:Date().addingTimeInterval(86400),duration:45,done:{})
        case "sessions","sessions-empty":SessionsView()
        case "session","session-cancelled","session-pending","session-incoming","session-completed","session-missing":SessionDetailView(id:GalleryFixture.sessionID)
        case "messages","messages-empty":MessagesView(id:GalleryFixture.sessionID)
        case "recap","recap-empty","recap-error","recap-loading","recap-success","recap-tutor","recap-editor":LessonRecapView(id:GalleryFixture.sessionID)
        case "reflection":ReflectionView(id:GalleryFixture.sessionID)
        case "notifications","notifications-empty":NotificationSheet{_ in}
        case "buddy","ai-workshop":AIWorkshopView()
        case "ai-quiz":AIItemView(item:LearningFixtures.item("quiz"))
        case "ai-plan":AIItemView(item:LearningFixtures.item("plan"))
        case "ai-notes":AIItemView(item:LearningFixtures.item("notes"))
        case "certificates","certificate-ready":CertificatesView()
        case "quiz-result":QuizPlayerView(item:LearningFixtures.item("quiz"),previewResult:LearningFixtures.result)
        case "tutor-ratings":TutorRatingsView(tutorID:GalleryFixture.peers[0].id)
        case "rate-session":RateSessionView(session:store.data.sessions.last!)
        case "plan","plan-complete","plan-empty":PlanView()
        case "activity","activity-empty":ActivityView()
        case "profile","profile-empty","social-profile":SocialProfileView()
        case "public-profile":SocialProfileView(userID:GalleryFixture.peers[0].id)
        case "profile-studio":ProfileStudioView()
        case "profile-progress":SocialProfileView(focusProgress:true)
        case "public-profile-progress":SocialProfileView(userID:GalleryFixture.peers[0].id,focusProgress:true)
        case "profile-banners","profile-banners-lower":BannerGalleryPreview()
        case "achievements":AchievementsView()
        case "community","community-empty":CommunityView()
        case "leaderboard","leaderboard-empty":LeaderboardView()
        case "followers":ConnectionsView(id:store.data.userID,following:false)
        case "inbox","inbox-empty","inbox-loading":InboxView()
        case "dm","dm-request","call-invitation","dm-loading","dm-failed","dm-attachments":DMView(id:"gallery-dm")
        case "video-call","voice-call":LiveCallView(call:PeerCall(id:"gallery-call",conversationID:"gallery-dm",kind:page=="video-call" ? "video":"voice",status:"accepted",isCaller:true,createdAt:Date(),secret:"preview"),peerName:"Ada Yılmaz")
        case "history":LearningHistoryView()
        case "tutor-program":TutorProgramView()
        case "tutor-workspace":TutorWorkspaceView()
        case "tutor-invitations":SessionsView(initialSegment:"Davetler")
        case "verification","email-code":AccountVerificationView()
        case "account-settings","account-logout":ProfileView()
        case "edit-profile":EditProfileView()
        case "weekly-goal":GoalSheet()
        case "privacy":PrivacyView()
        case "privacy-policy":PrivacyText()
        case "offer":OfferView()
        case "report-success":ReportView(peerName:"Ada Yılmaz",peerID:GalleryFixture.peers[0].id,initialSubmitted:true)
        case "report":ReportView(peerName:"Ada Yılmaz",peerID:GalleryFixture.peers[0].id)
        case "educator-assessment","educator-demo","educator-assessment-error","educator-assessment-loading":TutorApplyView(initialStep:4)
        case "educator-reviewing","educator-qualified","educator-manual","educator-unavailable","educator-needs-work":TutorApplyView()
        case "application-details":TutorApplyView(initialStep:2)
        case "application-availability":TutorApplyView(initialStep:3)
        case "application-sent":TutorApplyView(initialSubmitted:true)
        case "application","application-pending","application-approved","application-rejected":TutorApplyView()
        case "coordinator-reports":CoordinatorView(initialSegment:"Bildirimler")
        case "coordinator","coordinator-empty":CoordinatorView()
        case "application-review":ApplicationReviewView(application:{var a=GalleryFixture.application;a.teachingDemo=EducatorFixtures.demo;a.aiReview=EducatorFixtures.qualified;return a}())
        default:StatePanel(kind:.error,title:"Önizleme bulunamadı",message:page).padding(20)
        }
    }
}
private struct GalleryTabChrome:ViewModifier {
    let tab:RootTab?
    @ViewBuilder func body(content:Content)->some View {
        if let tab{
            content.safeAreaInset(edge:.bottom,spacing:0){PremiumTabBar(selected:.constant(tab))}
        }else{content}
    }
}

// Debug-only geometry/scroll inspection for headless environments. Sample fixtures
// use the production MainView container; no live account or API mutation is used.
struct LayoutAuditFrames:PreferenceKey {
    static var defaultValue:[String:CGRect]=[:]
    static func reduce(value:inout [String:CGRect],nextValue:()->[String:CGRect]){value.merge(nextValue(),uniquingKeysWith:{$1})}
}
struct LayoutAuditProbe:ViewModifier {
    @Environment(\.peerReduceMotion)private var currentMotion
    @ViewBuilder func body(content:Content)->some View {
        Group{if ProcessInfo.processInfo.arguments.contains("--large-text"){content.environment(\.dynamicTypeSize,.accessibility3)}else{content}}
            .environment(\.peerReduceMotion,currentMotion || ProcessInfo.processInfo.arguments.contains("--reduce-motion"))
            .onPreferenceChange(LayoutAuditFrames.self){LayoutInspector.frames=$0}
            .task{if ProcessInfo.processInfo.arguments.contains("--layout-audit-probe"){await LayoutInspector.run()}}
            .task{if ProcessInfo.processInfo.arguments.contains("--visual-asset-probe"){VisualAssetInspector.run();RoadJourneyInspector.run()}}
            .task{if ProcessInfo.processInfo.arguments.contains("--asset-pixel-probe"){AssetPixelInspector.run()}}
            .task{if ProcessInfo.processInfo.arguments.contains("--ai-repair-probe"){AIRepairInspector.run()}}
    }
}
@MainActor enum AssetPixelInspector {
    static func run() {
        let names = [
            "AchievementBadges", "CheckpointCollection", "GoogleMark", "LearningDecorations",
            "LearningRoadCollection", "PeerUpVisualKit", "PipBannerCollection",
            "PipScenarios", "ProfileBanners", "RoadWorlds"
        ]
        let originalScale = UITraitCollection(displayScale: 1)
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        var results: [String: [String: String]] = [:]
        for name in names {
            let artwork = BundledArtwork.image(name) ?? UIImage(named: name, in: .main, compatibleWith: originalScale)
            guard let image = artwork?.cgImage,
                  let digest = pixelDigest(image, dumpTo: documents.appendingPathComponent(name + ".rgba")) else { continue }
            results[name] = ["size": "\(image.width)x\(image.height)", "sha256": digest]
        }
        if let data = try? JSONEncoder().encode(results) {
            try? data.write(to: documents.appendingPathComponent("Asset-Pixels.json"), options: .atomic)
        }
    }

    private static func pixelDigest(_ image: CGImage, dumpTo url: URL) -> String? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var rgba = Data(count: image.width * image.height * 4)
        let rendered = rgba.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard rendered else { return nil }
        try? rgba.write(to: url)
        return SHA256.hash(data: rgba).map { String(format: "%02x", $0) }.joined()
    }
}
@MainActor enum AIRepairInspector {
    static func run(){
        let documents=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0]
        var checks:[String:Bool]=[:]
        do{
            let course=try APIClient.decoder.decode(AIJob<LearningCourse>.self,from:Data(contentsOf:documents.appendingPathComponent("AI-Study-Road.json")))
            let chat=try APIClient.decoder.decode(AIJob<LessonConversation>.self,from:Data(contentsOf:documents.appendingPathComponent("AI-Pip-Chat.json")))
            checks["liveCourseDecodes"]=course.status=="succeeded" && course.result?.lessons.count==6
            checks["liveCourseHasUnfinishedLessons"]=course.result?.completedLessons==0 && course.result?.lessons.first?.locked==false
            checks["livePipReplyDecodes"]=chat.status=="succeeded" && chat.result?.messages.count==1 && !(chat.result?.messages.first?.answer.isEmpty ?? true)
            checks["emptyArtworkUsesLargeSuppliedPoses"]=[PipPose.backpack,.cheer].allSatisfy{pose in PipArtCache.images.indices.contains(pose.rawValue) && PipArtCache.images[pose.rawValue].size.width>=240}
        }catch{checks["liveResponsesDecode"]=false}
        let result:[String:Any]=["passed":checks.values.allSatisfy{$0},"checks":checks,"syntheticDataOnly":true]
        if let data=try? JSONSerialization.data(withJSONObject:result,options:[.prettyPrinted,.sortedKeys]){try? data.write(to:documents.appendingPathComponent("AI-Repair-Native.json"),options:.atomic)}
    }
}
@MainActor enum VisualAssetInspector {
    static func run(){
        let results=VisualAssetCache.frames.keys.sorted().map{id -> [String:Any] in
            let image=VisualAssetCache.image(id)
            return ["id":id,"loaded":image != nil,"size":[Int(image?.size.width ?? 0),Int(image?.size.height ?? 0)]]
        }
        let report:[String:Any]=["frames":results,"passed":results.count==86 && results.allSatisfy{$0["loaded"] as? Bool == true},"count":results.count,"profileBannerIDs":ProfileBanner.pipCollection.map(\.rawValue),"roadThemes":RoadTheme.allCases.map(\.rawValue)]
        let url=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("Visual-Assets.json")
        if let data=try? JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]){try? data.write(to:url,options:.atomic)}
    }
}
/// Executes production geometry/compositing code in the installed app, independent
/// of Xcode's test-runner service. Uses only isolated fixture values.
@MainActor enum RoadJourneyInspector {
    static func recordReflow(before:[String:CGRect],after:[String:CGRect],removed:String,next:String,historyPreserved:Bool){
        let oldFront=before["road.node."+removed] ?? .zero,oldNext=before["road.node."+next] ?? .zero,newFront=after["road.node."+next] ?? .zero,dock=after["dock"] ?? .zero
        let checks=["completedNodeRemoved":after["road.node."+removed]==nil,"nextNodeEnlarged":newFront.width>oldNext.width,"foregroundSizeRestored":abs(newFront.width-oldFront.width)<1,"nextNodeVisible":newFront.minY>60 && newFront.maxY<dock.minY,"historyKept":historyPreserved]
        let report:[String:Any]=["checks":checks,"passed":checks.values.allSatisfy{$0},"productionMainView":true,"animated":!ProcessInfo.processInfo.arguments.contains("--reduce-motion"),"beforeNext":[oldNext.minX,oldNext.minY,oldNext.width,oldNext.height],"afterNext":[newFront.minX,newFront.minY,newFront.width,newFront.height]]
        let url=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("Road-Reflow.json")
        if let data=try? JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]){try? data.write(to:url,options:.atomic)}
    }
    static func run(){
        var checks:[String:Bool]=[:]
        func sample(_ done:Int)->LearningCourse{var c=CourseFixtures.course;c.completedLessons=done;for i in c.lessons.indices{c.lessons[i].completed=i<done;c.lessons[i].locked=i>done};return c}
        func stops(_ done:Int)->[RoadJourney.Stop]{let c=sample(done);return RoadJourney.stops(course:c,unit:CourseUnit(id:"probe",title:c.title,startIndex:0,lessonCount:c.lessons.count,completed:done==c.lessons.count))}
        let start=stops(0),before=stops(2),after=stops(3),final=stops(5)
        checks["progressChangesCourseValue"]=sample(2) != sample(3)
        checks["startUsesLesson"]=start.first?.artwork=="active-book"
        checks["onlyFinalLessonUsesFlag"]=start.filter(\.final).map(\.id)==[sample(0).lessons.last!.id] && start.last?.artwork=="finish"
        checks["passedNodeRemoved"]=after.count==3 && !after.contains{$0.id==before[0].id}
        checks["nextLessonMovesToFront"]=after.first?.id==before[1].id && after.first?.distance==0
        checks["nextLessonEnlarges"]=after.first!.size>before[1].size && after.first!.size==before.first!.size
        checks["historyPreserved"]=sample(3).lessons.count==6 && sample(3).lessons[2].completed
        checks["completedRoadClears"]=stops(6).isEmpty
        checks["flagLaunchesFinalLesson"]=final.count==1 && final[0].artwork=="finish" && !final[0].node.locked
        checks["perspectiveAndTapTargets"]=(1..<24).allSatisfy{RoadJourney.size(distance:$0)<=RoadJourney.size(distance:$0-1) && RoadJourney.size(distance:$0)>=48}
        checks["fullArtworkBounds"]=VisualAssetCache.frames.values.filter{$0.category=="checkpoint"}.allSatisfy{frame in guard let a=frame.anchor else{return false};return a[0]>0 && a[1]>0 && frame.rect[2]>a[0]+a[2] && frame.rect[3]>a[1]+a[3] && VisualAssetCache.image(frame.id) != nil}
        if let art=VisualAssetCache.image("checkpoint-active-book")?.cgImage,let bytes=art.dataProvider?.data {
            let data=Array(bytes as Data),w=art.width,h=art.height
            checks["haloHasNoTruncatedNeighbors"]=(0..<w).allSatisfy{data[$0*4+3]==0 && data[((h-1)*w+$0)*4+3]==0} && (0..<h).allSatisfy{data[($0*w)*4+3]==0 && data[($0*w+w-1)*4+3]==0} && data[((h/2)*w+w/2)*4+3]>0
        }else{checks["haloHasNoTruncatedNeighbors"]=false}
        let size=9;var pixels=[UInt8](repeating:255,count:size*size*4)
        for y in 2...6{for x in 2...6 where x==2 || x==6 || y==2 || y==6{let i=(y*size+x)*4;pixels[i]=20;pixels[i+1]=50;pixels[i+2]=150}}
        let provider=CGDataProvider(data:Data(pixels) as CFData)!
        let input=CGImage(width:size,height:size,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:size*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!
        let output=Array(CheckpointCompositing.image(input).dataProvider!.data! as Data)
        checks["whiteInteriorPreserved"]=output[3]==0 && output[(4*size+4)*4+3]==255 && output[(2*size+2)*4+3]==255
        let report:[String:Any]=["checks":checks,"passed":checks.values.allSatisfy{$0},"productionCode":true,"isolatedFixtures":true]
        let url=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("Road-Contract.json")
        if let data=try? JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]){try? data.write(to:url,options:.atomic)}
    }
}
@MainActor enum LayoutInspector {
    static var frames:[String:CGRect]=[:]
    static func run() async {
        guard GalleryFixture.page != nil else{return}
        try? await Task.sleep(for:.seconds(1))
        guard let window=UIApplication.shared.connectedScenes.compactMap({$0 as? UIWindowScene}).flatMap({$0.windows}).first(where:{$0.isKeyWindow}) else{return}
        func descendants(_ view:UIView)->[UIView]{[view]+view.subviews.flatMap{descendants($0)}}
        var presented=window.rootViewController
        while let next=presented?.presentedViewController,!next.isBeingDismissed{presented=next}
        let visibleRoot=presented?.view ?? window
        let scroll=descendants(visibleRoot).compactMap{$0 as? UIScrollView}.filter{view in
            !view.isHidden && view.alpha>0.01 && view.convert(view.bounds,to:window).intersects(window.bounds) && view.bounds.height>100 && view.contentSize.height+view.adjustedContentInset.top+view.adjustedContentInset.bottom>view.bounds.height
        }.max{a,b in a.bounds.width*a.bounds.height<b.bounds.width*b.bounds.height}
        let auth=AuthLayoutFixture.pages.contains(GalleryFixture.page ?? "")
        let initialFrames=frames
        let initialScrollRange=scroll.map{max(0,$0.contentSize.height-$0.bounds.height+$0.adjustedContentInset.top+$0.adjustedContentInset.bottom)} ?? 0
        var lastOffset:CGFloat = -1
        if let scroll{for _ in 0..<12{
            let bottom=max(-scroll.adjustedContentInset.top,scroll.contentSize.height-scroll.bounds.height+scroll.adjustedContentInset.bottom)
            scroll.setContentOffset(CGPoint(x:scroll.contentOffset.x,y:bottom),animated:false)
            window.layoutIfNeeded();try? await Task.sleep(for:.milliseconds(120))
            if abs(lastOffset-scroll.contentOffset.y)<0.5{break};lastOffset=scroll.contentOffset.y
        }}
        try? await Task.sleep(for:.milliseconds(200))
        let page=GalleryFixture.page ?? ""
        let onboarding=page.hasPrefix("onboarding-")
        let actions=["login":"action.auth","signup":"action.auth","auth-reset":"action.auth","auth-forgot":"action.auth","auth-code":"action.auth","login-error":"action.auth","ai-permission":"action.ai-permission","lesson-chat":"action.lesson-chat","account-logout":"action.logout","recap-editor":"action.recap-editor","recap":"action.recap","recap-tutor":"action.recap","pip":"action.lesson-chat","pip-empty":"action.lesson-chat","profile-banners":"action.banner","profile-studio":"action.profile","course-builder":"action.course","educator-demo":"action.application","application":"action.application","dm":"dm.composer","dm-request":"dm.composer","dm-failed":"dm.composer","dm-attachments":"dm.composer","dm-loading":"dm.composer","lesson-math":"action.lesson","lesson-live":"action.lesson","course-lesson":"action.lesson"]
        let endings=["login":"last.auth","signup":"last.auth","auth-reset":"last.auth","auth-forgot":"last.auth","auth-code":"last.auth","login-error":"last.auth","ai-permission":"last.ai-permission","lesson-chat":"last.lesson-chat","privacy":"last.privacy","account-logout":"last.logout","recap-editor":"last.recap-editor","recap":"last.recap","recap-tutor":"last.recap","pip":"last.lesson-chat","pip-empty":"last.lesson-chat","profile-banners":"last.banner","profile-studio":"last.profile","course-builder":"last.course","educator-demo":"last.application","account-settings":"last.settings","activity":"last.activity","activity-empty":"last.activity","tutors":"last.tutors","dm":"last.dm","dm-request":"last.dm","dm-failed":"last.dm","dm-attachments":"last.dm","verification":"last.verification","email-code":"last.verification","lesson-math":"last.lesson","lesson-live":"last.lesson","course-lesson":"last.lesson"]
        var failures:[String]=[]
        let modal=page.hasPrefix("lesson-tools-") || auth || onboarding || page=="road-worlds" || page=="recap-editor" || page=="account-logout" || page=="ai-permission" || page=="lesson-chat"
        let dock=modal ? CGRect(x:0,y:window.bounds.maxY-window.safeAreaInsets.bottom,width:window.bounds.width,height:window.safeAreaInsets.bottom):frames["dock"] ?? .zero
        if !modal && (dock.height<40 || dock.maxY>window.bounds.maxY+1){failures.append("Dock not fully visible")}
        let expected=page.hasPrefix("lesson-tools-") ? "action.lesson-tool":onboarding ? "action.onboarding":page.hasPrefix("checkpoint-") && page != "checkpoint-error" ? "action.checkpoint":actions[page]
        var contentBottom=dock.minY
        if let expected{
            if let frame=frames[expected],frame.height>20,frame.minY>=0,frame.maxY<=dock.minY+1{contentBottom=frame.minY}
            else{failures.append("Primary action hidden or overlapping dock: \(expected)")}
        }
        let expectedEnding=page=="saved-empty" ? "last.saved-tutors":page.hasPrefix("lesson-tools-") ? "last.lesson-tool":onboarding ? "last.onboarding":page.hasPrefix("checkpoint-") && page != "checkpoint-error" ? "last.checkpoint":page=="road-worlds" ? "last.road-worlds":page.hasPrefix("road-") || ["course-path","course-start","course-after","course-final","course-complete"].contains(page) ? "last.road":["home","home-first","home-tools","home-campaigns"].contains(page) ? "last.home":endings[page]
        if let ending=expectedEnding{
            if let frame=frames[ending],frame.height>0,frame.maxY<=contentBottom+2,frame.maxY>80{}else{failures.append("Bottom content not reachable: \(ending)")}
        }
        var authInitialVisibility:[String:Bool]=[:]
        if auth {
            if let google=initialFrames["auth.google"],let fields=initialFrames["auth.fields"],google.minY<fields.maxY{failures.append("Google button must be below native fields")}
            let availableBottom=initialFrames["action.auth"]?.minY ?? window.bounds.maxY
            var required=["auth.heading","auth.fields"]
            if ["login","signup","login-error"].contains(page){required.append("auth.google")}
            if page=="signup"{required.append("auth.terms")}
            for key in required {let frame=initialFrames[key] ?? .zero;authInitialVisibility[key]=frame.height>0 && frame.minY>=window.safeAreaInsets.top-1 && frame.maxY<=availableBottom+1}
            if !ProcessInfo.processInfo.arguments.contains("--large-text") && page != "login-error" {
                for (key,visible) in authInitialVisibility where !visible{failures.append("Initial auth element not visible without scrolling: \(key)")}
                if initialScrollRange>2{failures.append("Auth content requires scrolling at standard text size: \(initialScrollRange)")}
            }
        }
        let maxOffset=scroll.map{max(-$0.adjustedContentInset.top,$0.contentSize.height-$0.bounds.height+$0.adjustedContentInset.bottom)} ?? 0
        let reached=scroll.map{abs($0.contentOffset.y-maxOffset)<3} ?? true
        if !reached{failures.append("Scroll view did not reach its actual content bottom")}
        let rects=frames.mapValues{[Double($0.minX),Double($0.minY),Double($0.width),Double($0.height)]}
        let report:[String:Any]=["page":page,"initialAuthVisibility":authInitialVisibility,"initialScrollRange":Double(initialScrollRange),"largeText":ProcessInfo.processInfo.arguments.contains("--large-text"),"screen":[Double(window.bounds.width),Double(window.bounds.height)],"passed":failures.isEmpty,"failures":failures,"frames":rects,"scrollBottomReached":reached,"contentOffset":Double(scroll?.contentOffset.y ?? 0),"maximumOffset":Double(maxOffset)]
        let url=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("Layout-Audit.json")
        if let data=try? JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]){try? data.write(to:url,options:.atomic)}
    }
}
#endif
