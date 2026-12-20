import SwiftUI
import Observation

enum OnboardingProfilePolicy {
    static func username(_ value:String)->String{value.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()}
    static func validUsername(_ value:String)->Bool{username(value).range(of:"^[a-z][a-z0-9_]{2,23}$",options:.regularExpression) != nil}
    static func fullName(_ value:String)->String{value.split(whereSeparator:{$0.isWhitespace}).joined(separator:" ")}
    static func validFullName(_ value:String)->Bool {
        let name=fullName(value),parts=name.split(separator:" ")
        return name.count<=80 && parts.count>=2 && parts.allSatisfy{part in part.contains(where:{$0.isLetter}) && !part.contains(where:{$0.isNumber})}
    }
    static func validAge(_ value:Int?)->Bool{value.map{(13...99).contains($0)} == true}
}

struct StudentProfile: Codable {
    var name = ""
    var realName = ""
    var username = ""
    var age:Int?
    var learningStyle = "Birlikte çözerek"
    var preferredMinutes = 30
    var preferredGoal = 2
    var grade = 11
    var needs = ["Matematik"]
    var offers = ["Fransızca"]
    var topic = "Fonksiyonlar"
    var days = ["Pzt", "Çar"]
    var start = "16:00"
    var end = "18:00"
    var format = "Çevrim içi"
    init() {}
    enum CodingKeys:String,CodingKey{case name,realName,username,age,learningStyle,preferredMinutes,preferredGoal,grade,needs,offers,topic,days,start,end,format}
    init(from decoder:Decoder)throws{let c=try decoder.container(keyedBy:CodingKeys.self);name=try c.decodeIfPresent(String.self,forKey:.name) ?? "";realName=try c.decodeIfPresent(String.self,forKey:.realName) ?? "";username=try c.decodeIfPresent(String.self,forKey:.username) ?? "";age=try c.decodeIfPresent(Int.self,forKey:.age);learningStyle=try c.decodeIfPresent(String.self,forKey:.learningStyle) ?? "Birlikte çözerek";preferredMinutes=try c.decodeIfPresent(Int.self,forKey:.preferredMinutes) ?? 30;preferredGoal=try c.decodeIfPresent(Int.self,forKey:.preferredGoal) ?? 2;grade=try c.decodeIfPresent(Int.self,forKey:.grade) ?? 11;needs=try c.decodeIfPresent([String].self,forKey:.needs) ?? [];offers=try c.decodeIfPresent([String].self,forKey:.offers) ?? [];topic=try c.decodeIfPresent(String.self,forKey:.topic) ?? "";days=try c.decodeIfPresent([String].self,forKey:.days) ?? [];start=try c.decodeIfPresent(String.self,forKey:.start) ?? "16:00";end=try c.decodeIfPresent(String.self,forKey:.end) ?? "18:00";format=try c.decodeIfPresent(String.self,forKey:.format) ?? "Çevrim içi"}

}
struct Peer: Identifiable, Hashable, Decodable {
    let id: String
    let name: String
    let subject: String
    let subjects: [String]
    let topic: String
    let needs: String
    let grade: Int
    let days: [String]
    let time: String
    let emoji: String
    let colorIndex: Int
    let bio: String
    let format: String
    let experience: String
    let reviewed: Bool
    var avatarID:String?=nil
    var reviewSource:String?=nil
    var reviewLabel:String{isSample == true ? "Örnek profil":reviewSource=="ai" ? "AI öğretim kontrolü":"Koordinatör onaylı"}
    var rating:Double?=nil
    var ratingCount:Int?=nil
    var isSample:Bool?=nil
}
enum SessionStatus: String, Codable, CaseIterable {
    case pending = "Yanıt bekleniyor", scheduled = "Planlandı", completed = "Tamamlandı", cancelled = "İptal edildi", incoming = "Davet", declined = "Reddedildi"
}
struct SessionMessage: Identifiable, Codable {
    var id: String
    var senderName: String
    var text: String
    var date: Date
    var isMine: Bool
}
struct StudySession: Identifiable, Codable {
    var id: UUID
    var peerName: String
    var peerID: String
    var isTutor: Bool
    var subject: String
    var topic: String
    var date: Date
    var duration: Int
    var format: String
    var status: SessionStatus
    var notes: String
    var reflection: String
    var feedback: String
    var completedAt: Date?
    var messages: [SessionMessage]
}
struct StudyStep: Identifiable, Codable {
    var id: UUID
    var title: String
    var detail: String
    var minutes: Int
    var done: Bool
}
struct StudyPlan: Codable {
    var subject: String
    var topic: String
    var goal: String
    var steps: [StudyStep]
    var duration: Int { steps.reduce(0) { $0 + $1.minutes } }
}
struct SupportOffer: Identifiable, Codable {
    var id: UUID = UUID()
    var subject: String
    var topic: String
    var detail: String
}
struct SafetyReport: Codable {
    var peer: String
    var reason: String
    var detail: String
}
struct TutorApplication: Codable, Identifiable {
    var id = ""
    var subjects: [String]
    var headline: String
    var bio: String
    var experience: String
    var days: [String]
    var start: String
    var end: String
    var format: String
    var status = "pending"
    var reviewNote = ""
    var createdAt = ""
    var userID: String?
    var name: String?
    var email: String?
    var assessmentID: String?
    var assessmentAnswers: [Int]?
    var teachingDemo: String?
    var aiConsent: Bool?
    var aiReview: EducatorAIReview?
}
struct AdminReport: Decodable, Identifiable {
    var id: String
    var reason: String
    var detail: String
    var status: String
    var created: String
}
struct AppData: Codable {
    var onboarded = false
    var profile = StudentProfile()
    var weeklyGoal = 2
    var sessions: [StudySession] = []
    var plan: StudyPlan?
    var offers: [SupportOffer] = []
    var reports: [SafetyReport] = []
    var blockedPeers: [String] = []
    var userID = ""
    var role = "student"
    var email = ""
    var tutorApplication: TutorApplication?
}
@MainActor @Observable final class AppStore {
    var data = AppData()
    let social=SocialStore()
    var tutors: [Peer] = []
    var applications: [TutorApplication] = []
    var adminReports: [AdminReport] = []
    var persistenceError: String?
    var launchPreview:CachedLaunchPreview?
    private let launchCache:LaunchPreviewCache
    var isLoading = false
    var isBusy = false
    var isOffline = false
    var pendingClerkDeletion=false
    var authStartupError:String?
    private var syncingClerk=false
    var actionError: String?
    private(set) var enrollmentErrorCode:Int?
    var statusMessage: String?
    private var isRefreshing = false
    var isLoadingTutors = false
    var tutorError: String?
    private var savedRevision=0
    var isScreenshotPreview=false
    var screenshotSavedIDs:[String]=[]
    var savedTutorIDs:[String]{ _=savedRevision;if isScreenshotPreview{return screenshotSavedIDs};return UserDefaults.standard.stringArray(forKey:"peerup.saved."+data.userID) ?? [] }
    func toggleSavedTutor(_ id:String){var ids=savedTutorIDs;if ids.contains(id){ids.removeAll{$0==id}}else{ids.append(id)};if isScreenshotPreview{screenshotSavedIDs=ids}else{UserDefaults.standard.set(ids,forKey:"peerup.saved."+data.userID)};savedRevision+=1}
    private var lastRefresh: Date?
    private var lastTutorLoad: Date?
    private var token: String?
    private var api: APIClient
    private var requestEpoch=0
    var serverURL: String { api.baseURL.absoluteString }
    init(api: APIClient = APIClient(),launchCache:LaunchPreviewCache=LaunchPreviewCache()) {
        self.api = api
        self.launchCache=launchCache
        self.social.app=self
        #if DEBUG
        if GalleryFixture.page != nil {isScreenshotPreview=true;GalleryFixture.populate(self);return}
        if ProcessInfo.processInfo.arguments.contains("--design-preview") {
            data.onboarded=true;data.profile.name="Zeynep";data.profile.topic="Fonksiyonlar"
            data.plan=StudyPlan(subject:"Matematik",topic:"Fonksiyonlar",goal:"Temelleri anlamak",steps:[StudyStep(id:UUID(),title:"Hatırla",detail:"",minutes:5,done:true),StudyStep(id:UUID(),title:"İncele",detail:"",minutes:10,done:true),StudyStep(id:UUID(),title:"Uygula",detail:"",minutes:10,done:false),StudyStep(id:UUID(),title:"Değerlendir",detail:"",minutes:5,done:false)])
            return
        }
        #endif
        if ClerkBridge.configured && !ClerkBridge.preview{isLoading=true;return}
        token=TokenVault.read()
        if token != nil {
            isLoading=true
            Task { await refresh(); isLoading=false }
        }
    }
    func socialRequest<R:Decodable & Sendable>(_ method:String,_ path:String,body:Data?=nil,fresh:Bool=false) async throws ->R {let expected=token;let epoch=requestEpoch;do{let value:R=try await api.request(method,path,body:body,token:expected,fresh:fresh);guard token==expected && epoch==requestEpoch else{throw CancellationError()};return value}catch{guard token==expected && epoch==requestEpoch else{throw CancellationError()};expireIfNeeded(error);throw error}}
    func cachedResponse<R:Decodable & Sendable>(_ path:String) async ->R?{let expected=token;let epoch=requestEpoch;let value:R?=await api.cached(path,token:expected);guard token==expected && epoch==requestEpoch else{return nil};return value}
    private func expireIfNeeded(_ error:Error){if (error as? APIError)?.statusCode==401{requestEpoch+=1;let client=api,launch=launchCache;launchPreview=nil;isLoading=false;syncingClerk=false;authStartupError="Oturumun doğrulanamadı. Clerk bağlantısını yenileyip tekrar dene.";Task{await client.clearCache();await launch.removeAll()};social.reset();TokenVault.remove();token=nil;data=AppData();tutors=[];applications=[];adminReports=[];lastRefresh=nil;lastTutorLoad=nil;isOffline=false;actionError="Oturumun sona erdi. Tekrar giriş yap."}}
    func waitForClerk() async {
        guard ClerkBridge.configured,!ClerkBridge.preview else{return}
        for _ in 0..<30 {
            if ClerkBridge.instance?.isLoaded==true {await syncClerkUser();return}
            do{try await Task.sleep(for:.milliseconds(500))}catch{return}
        }
        if ClerkBridge.instance?.isLoaded != true {isLoading=false;authStartupError="Giriş hizmetine bağlanılamadı. İnternet bağlantını kontrol edip yeniden dene."}
    }
    func retryClerk() async {
        guard let clerk=ClerkBridge.instance,!isBusy else{return}
        isBusy=true;authStartupError=nil;isLoading=true
        defer{isBusy=false;isLoading=false}
        do{_=try await clerk.refreshEnvironment();_=try await clerk.refreshClient();await syncClerkUser()}catch{authStartupError="Giriş bağlantısı tamamlanamadı. İnternetini ve Clerk Native API ayarını kontrol edip yeniden dene."}
    }
    func syncClerkUser() async {
        guard !isScreenshotPreview,ClerkBridge.configured,!ClerkBridge.preview,ClerkBridge.instance?.isLoaded==true else{return}
        guard let id=ClerkBridge.userID else{requestEpoch+=1;syncingClerk=false;authStartupError=nil;launchPreview=nil;social.reset();token=nil;data=AppData();tutors=[];isLoading=false;await launchCache.removeAll();return}
        let expected="clerk:"+id
        guard !syncingClerk || token != expected else{return};syncingClerk=true
        authStartupError=nil
        if token != expected{requestEpoch+=1;launchPreview=nil;social.reset();data=AppData();tutors=[];isLoading=true}
        token=expected;let epoch=requestEpoch
        defer{if token==expected && requestEpoch==epoch{isLoading=false;syncingClerk=false}}
        if launchPreview==nil{let preview=await launchCache.read(scope:launchScope(expected));guard token==expected,requestEpoch==epoch else{return};launchPreview=preview}
        do {
            let result:AppData=try await api.request("GET","/me",token:expected,fresh:true)
            guard token==expected,requestEpoch==epoch else{return}
            data=result;lastRefresh=Date();isLoading=false;isOffline=false
            await cacheLaunchPreview()
        }catch{
            guard token==expected,requestEpoch==epoch,!(error is CancellationError) else{return}
            if (error as? APIError)?.statusCode==410{pendingClerkDeletion=true;data=AppData();social.reset();launchPreview=nil;await launchCache.removeAll()}
            else if (error as? APIError)?.statusCode==401{expireIfNeeded(error)}
            else if (error as? APIError)?.statusCode==409{launchPreview=nil;await launchCache.removeAll()}
            else{authStartupError=error.localizedDescription}
        }
    }
    private func launchScope(_ token:String)->String{api.baseURL.absoluteString+"|"+token}
    private func cacheLaunchPreview() async {
        guard !isScreenshotPreview,data.onboarded,let token,token.hasPrefix("clerk:") else{return}
        let preview=CachedLaunchPreview(displayName:String(data.profile.name.prefix(100)),weeklyGoal:min(10,max(1,data.weeklyGoal)),completedSessions:weeklyCompleted,updatedAt:Date(),completedPractices:launchPreview?.completedPractices,accuracy:launchPreview?.accuracy)
        launchPreview=preview;await launchCache.write(preview,scope:launchScope(token))
    }
    func cachedRead<R:Decodable & Sendable>(_ path:String) async ->R?{let epoch=requestEpoch,account=token;let result:R?=await api.cached(path,token:account);guard epoch==requestEpoch,account==token else{return nil};return result}
    func rememberHomeSummary(_ summary:LearningSummary) async {
        guard !isScreenshotPreview,let token,token.hasPrefix("clerk:"),data.onboarded else{return}
        let preview=CachedLaunchPreview(displayName:String(data.profile.name.prefix(100)),weeklyGoal:min(10,max(1,data.weeklyGoal)),completedSessions:weeklyCompleted,updatedAt:Date(),completedPractices:summary.completedLessons,accuracy:summary.stats?.accuracy)
        launchPreview=preview;await launchCache.write(preview,scope:launchScope(token))
    }
    func save() { /* Remote writes are explicit, never silently simulated. */ }
    func register(email:String,password:String,profile:StudentProfile) async -> Bool {
        enrollmentErrorCode=nil
        if !ClerkBridge.preview {
            guard !isBusy else{return false}
            guard ClerkBridge.configured,let id=ClerkBridge.userID else{actionError="Önce Clerk ile giriş yap.";return false}
            isBusy=true;actionError=nil;let epoch=requestEpoch;defer{isBusy=false}
            do {
                let result:AppData=try await api.request("POST","/auth/clerk",body:APIClient.encoder.encode(ClerkEnrollment(profile:profile,acceptedTerms:true)),token:"clerk:"+id)
                guard ClerkBridge.userID==id,requestEpoch==epoch else{return false}
                token="clerk:"+id;data=result;lastRefresh=Date();lastTutorLoad=nil;await cacheLaunchPreview();return true
            }catch{guard ClerkBridge.userID==id,requestEpoch==epoch else{return false};enrollmentErrorCode=(error as? APIError)?.statusCode;actionError=error.localizedDescription;return false}
        }
        return await authenticate(path:"/auth/register", body:RegisterRequest(email:email,password:password,profile:profile,acceptedTerms:true))
    }
    func usernameAvailable(_ value:String) async throws ->Bool {
        if isScreenshotPreview{return true}
        guard let id=ClerkBridge.userID else{throw APIError(message:"Önce hesabına giriş yap.",statusCode:401)}
        struct Request:Encodable{let username:String};struct Response:Decodable,Sendable{let available:Bool}
        let result:Response=try await api.request("POST","/auth/username-check",body:APIClient.encoder.encode(Request(username:OnboardingProfilePolicy.username(value))),token:"clerk:"+id)
        guard ClerkBridge.userID==id else{throw CancellationError()}
        return result.available
    }
    func login(email:String,password:String) async -> Bool {
        guard ClerkBridge.preview else{actionError="Girişini Clerk ekranından tamamla.";return false}
        return await authenticate(path:"/auth/login", body:LoginRequest(email:email,password:password))
    }
    private func authenticate<B:Encodable>(path:String,body:B) async -> Bool {
        guard !isBusy else { return false }
        isBusy=true;actionError=nil;defer{isBusy=false}
        do {
            let result:AuthResponse=try await api.request("POST",path,body:APIClient.encoder.encode(body))
            try TokenVault.save(result.token);social.reset();token=result.token;data=result.data;lastRefresh=Date();lastTutorLoad=nil
            isOffline=false;return true
        } catch { actionError=error.localizedDescription;return false }
    }
    func refreshIfNeeded() async {
        guard lastRefresh.map({ Date().timeIntervalSince($0) < 15 }) != true else { return }
        await refresh()
    }
    func refresh() async {
        guard !isScreenshotPreview, let token, !isRefreshing else { return }
        isRefreshing=true; defer { isRefreshing=false }
        do {
            let result:AppData=try await api.request("GET","/me",token:token,fresh:true)
            guard self.token==token else{return};data=result;lastRefresh=Date();isOffline=false;actionError=nil;await cacheLaunchPreview()
        } catch { if !Task.isCancelled && !(error is CancellationError) && self.token==token { if (error as? APIError)?.statusCode==401{expireIfNeeded(error)}else{isOffline=true;actionError=error.localizedDescription} } }
    }
    func loadTutors(force: Bool = false) async {
        guard !isScreenshotPreview, !isLoadingTutors else { return }
        guard force || lastTutorLoad.map({Date().timeIntervalSince($0) < 30}) != true else { return }
        isLoadingTutors=true;tutorError=nil;defer{isLoadingTutors=false}
        do { let account=token;let epoch=requestEpoch;let result:[Peer]=try await api.request("GET","/tutors",token:account,fresh:force);guard token==account && epoch==requestEpoch else{return};tutors=result;lastTutorLoad=Date() }
        catch { if !Task.isCancelled && !(error is CancellationError) { tutorError=error.localizedDescription } }
    }
    @discardableResult func mutate<B:Encodable>(_ method:String,_ path:String,_ body:B,key:String?=nil) async -> Bool {
        guard !isBusy else { return false }
        let account=token,epoch=requestEpoch
        isBusy=true;actionError=nil;defer{isBusy=false}
        do { let snapshot:AppData=try await api.request(method,path,body:APIClient.encoder.encode(body),token:account,key:key);guard token==account,requestEpoch==epoch else{return false};data=snapshot;lastRefresh=Date();isOffline=false;await cacheLaunchPreview();if path.hasPrefix("/plans") || path.hasSuffix("/complete") || ["/me/profile","/me/goal","/tutor-application"].contains(path){await social.profile(snapshot.userID)};return true }
        catch { if token==account,requestEpoch==epoch,!(error is CancellationError){actionError=error.localizedDescription};return false }
    }
    func updateProfile(_ profile:StudentProfile) async -> Bool { await mutate("PATCH","/me/profile",profile) }
    func book(_ request:BookingRequest,key:String) async -> Bool {
        if isScreenshotPreview{let peer=tutors.first{$0.id==request.tutorID};data.sessions.append(StudySession(id:UUID(),peerName:peer?.name ?? social.profiles[request.tutorID]?.name ?? "Örnek kullanıcı",peerID:request.tutorID,isTutor:false,subject:request.subject,topic:request.topic,date:request.date,duration:request.duration,format:request.format,status:.scheduled,notes:"Örnek test oturumu · gerçek görüşme değildir",reflection:"",feedback:"",completedAt:nil,messages:[]));return true}
        return await mutate("POST","/bookings",request,key:key)
    }
    func sessionAction(_ id:UUID,_ action:String) async -> Bool { if isScreenshotPreview,let i=data.sessions.firstIndex(where:{$0.id==id}){data.sessions[i].status=action=="accept" ? .scheduled:action=="decline" ? .declined:.cancelled;return true};return await mutate("POST","/bookings/\(id.uuidString)/\(action)",[String:String]()) }
    func saveNotes(_ id:UUID,_ notes:String) async -> Bool { await mutate("POST","/bookings/\(id.uuidString)/notes",NotesRequest(notes:notes)) }
    func sendMessage(_ id:UUID,_ text:String) async -> Bool { await mutate("POST","/bookings/\(id.uuidString)/messages",TextRequest(text:text)) }
    func complete(_ id:UUID,reflection:String,feedback:String) async -> Bool { await mutate("POST","/bookings/\(id.uuidString)/complete",ReflectionRequest(reflection:reflection,feedback:feedback)) }
    func createPlan(subject:String,topic:String,minutes:Int,goal:String) async -> Bool { await mutate("POST","/plans",PlanRequest(subject:subject,topic:topic,duration:minutes,goal:goal)) }
    func toggleStep(_ step:StudyStep) async { if isScreenshotPreview,let index=data.plan?.steps.firstIndex(where:{$0.id==step.id}){data.plan?.steps[index].done.toggle();return};_=await mutate("PATCH","/plans/steps/\(step.id.uuidString)",DoneRequest(done:!step.done)) }
    func apply(_ application:TutorApplication) async -> Bool { await mutate("POST","/tutor-application",application) }
    func block(_ id:String) async -> Bool { let ok=await mutate("POST","/blocks/\(id)",[String:String]());if ok {social.removeBlocked(id);await loadTutors(force:true)};return ok }
    func unblock(_ id:String) async { if await mutate("DELETE","/blocks/\(id)",[String:String]()) {await loadTutors(force:true)} }
    func addOffer(_ offer:SupportOffer) async -> Bool { await mutate("POST","/offers",offer) }
    func deleteOffer(_ id:UUID) async { _=await mutate("DELETE","/offers/\(id.uuidString)",[String:String]()) }
    func setGoal(_ value:Int) async -> Bool { await mutate("PUT","/me/goal",GoalRequest(target:value)) }
    func report(peerID:String,reason:String,detail:String) async -> Bool {
        isBusy=true;actionError=nil;defer{isBusy=false}
        do { let _:EmptyResponse=try await api.request("POST","/reports",body:APIClient.encoder.encode(ReportRequest(peerID:peerID,reason:reason,detail:detail)),token:token);return true }
        catch { actionError=error.localizedDescription;return false }
    }
    func loadAdmin() async {
        guard !isScreenshotPreview, data.role=="admin" else { return }
        do { applications=try await api.request("GET","/admin/applications",token:token);adminReports=try await api.request("GET","/admin/reports",token:token) }
        catch { actionError=error.localizedDescription }
    }
    func review(_ id:String,approved:Bool,note:String) async -> Bool {
        isBusy=true;actionError=nil;defer{isBusy=false}
        do { let _:EmptyResponse=try await api.request("POST","/admin/applications/\(id)",body:APIClient.encoder.encode(ReviewDecision(status:approved ? "approved":"rejected",reviewNote:note)),token:token);await loadAdmin();return true }
        catch { actionError=error.localizedDescription;return false }
    }
    func resolveReport(_ id:String) async {
        do { let _:EmptyResponse=try await api.request("POST","/admin/reports/\(id)",body:APIClient.encoder.encode(["status":"resolved"]),token:token);await loadAdmin() }
        catch { actionError=error.localizedDescription }
    }
    @discardableResult func logout() async -> Bool {
        if isScreenshotPreview{social.reset();isScreenshotPreview=false;data=AppData();tutors=[];await syncClerkUser();return true}
        guard let token else{return true}
        actionError=nil
        if token.hasPrefix("clerk:"),let clerk=ClerkBridge.instance{do{try await clerk.auth.signOut()}catch{actionError=error.localizedDescription;return false}}
        do { let _:EmptyResponse=try await api.request("POST","/auth/logout",token:token) } catch { /* Revocation failure is displayed; local credentials can still be removed. */ }
        requestEpoch+=1;syncingClerk=false;await api.clearCache();await launchCache.removeAll();launchPreview=nil;social.reset();TokenVault.remove();self.token=nil;data=AppData();tutors=[];lastRefresh=nil;lastTutorLoad=nil
        return true
    }
    func deleteAccount() async -> Bool {
        let deletingUserID=data.userID
        requestEpoch+=1;syncingClerk=false;await api.clearCache();await launchCache.removeAll();launchPreview=nil
        isBusy=true;actionError=nil;defer{isBusy=false}
        do { let _:EmptyResponse=try await api.request("DELETE","/me",token:token);AIPrivacy.set(false,scope:AIPrivacy.scope(self));UserDefaults.standard.removeObject(forKey:"peerup.saved."+deletingUserID);for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix("peerup.preparation."+deletingUserID+"."){UserDefaults.standard.removeObject(forKey:key)};if token?.hasPrefix("clerk:")==true,let user=ClerkBridge.instance?.user{do{_=try await user.delete()}catch{pendingClerkDeletion=true;data=AppData();social.reset();actionError="PeerUp kayıtların silindi. Clerk hesabı silinemedi; aynı ekrandan tekrar dene. "+error.localizedDescription;return false}};UserDefaults.standard.removeObject(forKey:"peerup.saved."+data.userID);for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix("peerup.preparation."+data.userID+"."){UserDefaults.standard.removeObject(forKey:key)};pendingClerkDeletion=false;social.reset();TokenVault.remove();token=nil;data=AppData();tutors=[];lastRefresh=nil;lastTutorLoad=nil;return true }
        catch { actionError=error.localizedDescription;return false }
    }
    func exportURL() async throws -> URL {
        let bytes=try await api.raw("GET","/me/export",token:token)
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("PeerUp-verilerim.json")
        try bytes.write(to:url,options:.atomic);return url
    }
    func clearReadCache() async {await api.clearCache();await launchCache.removeAll();launchPreview=nil;social.clearMediaCache();lastRefresh=nil;lastTutorLoad=nil}
    func reduceMemory() async {social.trimMediaCache();await api.cache.trim()}
    func cacheDescription() async ->String {let value=await api.cache.stats();return ByteCountFormatter.string(fromByteCount:Int64(value.bytes),countStyle:.memory)}
    func session(_ id:UUID)->StudySession?{data.sessions.first{$0.id==id}}
    var weeklyCompleted:Int{
        guard let week=Calendar.current.dateInterval(of:.weekOfYear,for:Date()) else{return 0}
        return data.sessions.filter{$0.status == .completed && $0.completedAt.map(week.contains)==true}.count
    }
    var nextSession:StudySession?{data.sessions.filter{$0.status == .scheduled && $0.date>=Date()}.sorted{$0.date<$1.date}.first}
    var matches:[Peer]{let interests=data.profile.needs;return tutors.sorted{(interests.contains($0.subject) ? 1:0)>(interests.contains($1.subject) ? 1:0)}}
}
enum Route:Hashable{case accountVerification,badgeGuide,pip,courses,courseBuilder,course(String),courseLesson(String,String),courseTutors(String),focus,library,workshop,learningItem(String),certificates,ratings(String),tutorInvitations,connections(String,Bool),publicProfile(String),profileStudio,profileBanners,achievements,community,leaderboard,inbox,dm(String),history,tutorWorkspace,tutorProgram,settings,matches,finder,savedTutors,howItWorks,studyGuide,prepare(UUID),peer(Peer),sessions,session(UUID),messages(UUID),recap(UUID),reflection(UUID),offer,buddy,plan,profile,privacy,tutorApply,admin}
let allSubjects=["Matematik","Fizik","Kimya","Biyoloji","Türkçe","Edebiyat","Tarih","Coğrafya","İngilizce","Fransızca","Bilgisayar","Felsefe"]
let weekDays=["Pzt","Sal","Çar","Per","Cum","Cmt","Paz"]

struct ClerkEnrollment:Encodable {var profile:StudentProfile;var acceptedTerms:Bool}
