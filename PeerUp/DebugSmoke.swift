#if DEBUG
import Foundation
import UIKit

// Runs only with the explicit --api-smoke-test launch argument on a disposable simulator.
@MainActor enum NativeSmoke {
    static func runAIPrivacy() async {
        let store=AppStore();store.isScreenshotPreview=true;store.data.userID="privacy-fixture-"+UUID().uuidString
        let firstScope=AIPrivacy.scope(store),secondScope=firstScope+"-other"
        defer{AIPrivacy.set(false,scope:firstScope);AIPrivacy.set(false,scope:secondScope)}
        var checks:[String:Bool]=[:]
        checks["permission defaults off"] = !AIPrivacy.allowed(firstScope)
        let gate=AIPermissionGate()
        let attempt=Task{await gate.request(for:store)}
        for _ in 0..<30{if gate.presented{break};await Task.yield()}
        checks["first use requires a decision"] = gate.presented
        gate.finish(true,store:store)
        checks["explicit approval persists"] = await attempt.value && AIPrivacy.allowed(firstScope)
        checks["permission is account scoped"] = !AIPrivacy.allowed(secondScope)
        checks["approved account skips repeated prompt"] = await gate.request(for:store) && !gate.presented
        AIPrivacy.set(false,scope:firstScope)
        checks["revocation clears consent"] = !AIPrivacy.allowed(firstScope)
        let declined=Task{await gate.request(for:store)}
        for _ in 0..<30{if gate.presented{break};await Task.yield()}
        gate.finish(false,store:store)
        checks["decline never grants consent"] = !(await declined.value) && !AIPrivacy.allowed(firstScope)
        let canceled=Task{await gate.request(for:store)}
        for _ in 0..<30{if gate.presented{break};await Task.yield()}
        canceled.cancel()
        checks["task cancellation closes prompt"] = !(await canceled.value) && !gate.presented
        let switched=Task{await gate.request(for:store)}
        for _ in 0..<30{if gate.presented{break};await Task.yield()}
        store.data.userID+="-other";gate.finish(true,store:store)
        checks["account switch rejects pending approval"] = !(await switched.value) && !AIPrivacy.allowed(firstScope) && !AIPrivacy.allowed(secondScope)
        let suite="peerup.endpoint-fixture."+UUID().uuidString
        if let defaults=UserDefaults(suiteName:suite){defer{defaults.removePersistentDomain(forName:suite)};defaults.set("https://untrusted.example",forKey:"peerup.backendURL");checks["saved endpoint cannot capture credentials"] = BackendAddress.resolve(bundled:"https://trusted.example",defaults:defaults).host=="trusted.example" && defaults.string(forKey:"peerup.backendURL")==nil}
        let origin=APIOriginGuard(origin:URL(string:"https://trusted.example")!)
        checks["same origin redirects allowed"] = origin.allows(URL(string:"https://trusted.example/me")!)
        checks["cross origin and downgrade redirects blocked"] = !origin.allows(URL(string:"https://other.example/me")!) && !origin.allows(URL(string:"http://trusted.example/me")!) && !origin.allows(URL(string:"https://trusted.example:8443/me")!)
        let report:[String:Any]=["passed":checks.count==12 && checks.values.allSatisfy{$0},"checks":checks,"realAccountsModified":false]
        let url=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("AI-Privacy-Audit.json")
        if let data=try? JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]){try? data.write(to:url,options:.atomic)}
    }
    static func runPipArt() {
        let images=PipArtCache.images
        let sizes=images.map{[$0.cgImage?.width ?? 0,$0.cgImage?.height ?? 0]}
        let noRuntime=Bundle.main.privateFrameworksURL.map{!FileManager.default.fileExists(atPath:$0.appendingPathComponent("RiveRuntime.framework").path)} ?? true
        let report:[String:Any]=["passed":images.count==18 && sizes.allSatisfy{$0[0]>150 && $0[1]>150} && noRuntime,"poseCount":images.count,"dimensions":sizes,"animationRuntimeAbsent":noRuntime,"source":"Unmodified user-supplied Pip sheet","rendering":"Still images cropped once in memory; no display link, rig, timer, or per-frame task"]
        let url=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("Pip-Art-Audit.json")
        if let data=try? JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]){try? data.write(to:url,options:.atomic)}
    }
    static func runRecap() async {
        var checks:[String:Bool]=[:];var failure=""
        let api=APIClient(baseURL:URL(string:"http://127.0.0.1:8793")!)
        do {
            struct Fixture:Decodable{var bookingID:String;var learnerToken:String;var tutorToken:String}
            struct Save:Encodable{var draft:RecapContent;var revision:Int;var publish:Bool}
            let fixture:Fixture=try await api.request("GET","/recap-fixture")
            let path="/bookings/"+fixture.bookingID+"/recap"
            let empty:LessonRecap=try await api.request("GET",path,token:fixture.learnerToken)
            checks["empty state decodes"] = !empty.isPublished && empty.content==nil && !empty.canEdit
            let task=RecapTask(title:"Çözümünü yerine koyarak kontrol et.")
            let content=RecapContent(summary:"Denklemlerde dengeyi koruduk.",feedback:"Güzel ilerleme.",takeaways:["İki tarafa aynı işlemi uygula."],tasks:[task])
            let draft:LessonRecap=try await api.request("PUT",path,body:APIClient.encoder.encode(Save(draft:content,revision:0,publish:false)),token:fixture.tutorToken)
            checks["tutor draft persists"] = draft.draft==content && draft.revision==1 && draft.canEdit
            let hidden:LessonRecap=try await api.request("GET",path,token:fixture.learnerToken)
            checks["draft private to tutor"] = hidden.draft==nil && hidden.content==nil && hidden.revision==0
            let published:LessonRecap=try await api.request("PUT",path,body:APIClient.encoder.encode(Save(draft:content,revision:1,publish:true)),token:fixture.tutorToken)
            checks["published date decodes"] = published.isPublished && published.publishedAt != nil && published.publishedRevision==2
            let checked:LessonRecap=try await api.request("PATCH",path+"/tasks/"+task.id,body:APIClient.encoder.encode(DoneRequest(done:true)),token:fixture.learnerToken)
            checks["learner completion persists"] = checked.content?.tasks.first?.done==true
            struct Note:Encodable{var note:String}
            let note:LessonRecap=try await api.request("POST",path+"/note",body:APIClient.encoder.encode(Note(note:"Son soruyu tekrar konuşabilir miyiz?")),token:fixture.learnerToken)
            let tutor:LessonRecap=try await api.request("GET",path,token:fixture.tutorToken)
            checks["follow-up shared with tutor"] = tutor.learnerNote==note.learnerNote && !note.learnerNote.isEmpty
            do{let _:LessonRecap=try await api.request("PUT",path,body:APIClient.encoder.encode(Save(draft:content,revision:0,publish:true)),token:fixture.tutorToken);checks["stale editor rejected"]=false}
            catch{checks["stale editor rejected"]=(error as? APIError)?.statusCode==409}
            do{let _:LessonRecap=try await api.request("GET",path);checks["anonymous recap rejected"]=false}
            catch{checks["anonymous recap rejected"]=(error as? APIError)?.statusCode==401}
        }catch{failure=error.localizedDescription}
        let report:[String:Any]=["passed":checks.count==8 && checks.values.allSatisfy{$0} && failure.isEmpty,"checks":checks,"error":failure,"scope":"Native APIClient against isolated loopback HTTP fixture; no real accounts"]
        let url=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("Recap-Native-Audit.json")
        if let data=try? JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]){try? data.write(to:url,options:.atomic)}
    }
    static func runRemoteAccess() async {
        var checks:[String:Bool]=[:];var failure=""
        let suite="peerup.remote-test."+UUID().uuidString
        guard let defaults=UserDefaults(suiteName:suite) else{return}
        defer{defaults.removePersistentDomain(forName:suite)}
        let shipped="https://peerup-fixture.example"
        defaults.set("http://Kemal-MacBook-Air.local:8787",forKey:"peerup.backendURL")
        checks["legacy LAN override migrates"]=BackendAddress.resolve(bundled:shipped,defaults:defaults).absoluteString==shipped
        defaults.set("https://custom-fixture.example",forKey:"peerup.backendURL")
        checks["legacy custom host ignored"]=BackendAddress.resolve(bundled:shipped,defaults:defaults).absoluteString==shipped
        defaults.set(shipped,forKey:"peerup.backendURL")
        checks["previous shipped endpoint follows update"]=BackendAddress.resolve(bundled:"https://new-fixture.example",defaults:defaults).absoluteString=="https://new-fixture.example"
        checks["unsafe origin rejected"]=BackendAddress.origin("http://public.example")==nil && BackendAddress.origin("https://user:password@public.example")==nil && BackendAddress.origin("https://public.example/path")==nil && BackendAddress.origin("http://a.10.1.2.3")==nil
        let client=APIClient()
        checks["native default uses public HTTPS"]=client.baseURL.scheme=="https" && !BackendAddress.isLocal(client.baseURL)
        do {
            let value:BackendHealth=try await client.request("GET","/health")
            checks["public health"]=value.status=="ok" && value.service=="PeerUp API"
            checks["same Clerk instance"]=value.auth=="clerk" && value.clerkIssuer==ClerkBridge.issuer
            struct Readiness:Decodable{var status:String}
            let ready:Readiness=try await client.request("GET","/ready")
            checks["remote database ready"]=ready.status=="ready"
            do{let _:AppData=try await client.request("GET","/me");checks["anonymous account rejected"]=false}
            catch{checks["anonymous account rejected"]=(error as? APIError)?.statusCode==401}
        }catch{failure=error.localizedDescription}
        let report:[String:Any]=["checks":checks,"passed":checks.count==9 && checks.values.allSatisfy{$0} && failure.isEmpty,"error":failure,"origin":client.baseURL.absoluteString,"physicalCellularDeviceTested":false]
        let url=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("remote-access-results.json")
        if let bytes=try? JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]){try? bytes.write(to:url,options:.atomic)}
    }
    static func runPerformance() async {
        var checks:[String:Bool]=[:];var failure=""
        let cache=APIResponseCache(limit:128),counter=PerformanceLoadCounter()
        do {
            let results=try await withThrowingTaskGroup(of:Data.self,returning:[Data].self){group in
                for _ in 0..<16{group.addTask{try await cache.value(key:"fixture-A/me",ttl:30){try await Task.sleep(for:.milliseconds(40));return await counter.load()}}}
                var values:[Data]=[];for try await value in group{values.append(value)};return values
            }
            checks["concurrent reads share one load"]=await counter.count==1 && results.count==16
            _=try await cache.value(key:"fixture-B/me",ttl:30){Data(repeating:2,count:128)}
            let old=await cache.cached(key:"fixture-A/me"),current=await cache.cached(key:"fixture-B/me")
            let stats=await cache.stats();checks["bounded account-scoped eviction"]=old==nil && current?.first==2 && stats.bytes<=128
            let stale=Task{try await cache.value(key:"old-session",ttl:30){await counter.markStarted();try? await Task.sleep(for:.seconds(2));return Data([9])}}
            while !(await counter.started){await Task.yield()}
            await cache.clear()
            do{_=try await stale.value;checks["reset fences in-flight responses"]=false}catch{checks["reset fences in-flight responses"]=error is CancellationError}
            let format=UIGraphicsImageRendererFormat();format.scale=1
            let renderer=UIGraphicsImageRenderer(size:CGSize(width:1800,height:1200),format:format)
            let bytes=renderer.jpegData(withCompressionQuality:0.8){context in UIColor.blue.setFill();context.fill(CGRect(x:0,y:0,width:1800,height:1200))}
            let store=AppStore();store.isScreenshotPreview=true;store.social.previewMedia["fixture"]=bytes
            async let a=store.social.image("fixture",pixels:100)
            async let b=store.social.image("fixture",pixels:120)
            let (first,second)=await(a,b)
            checks["thumbnail requests coalesce"]=first != nil && first===second
            checks["avatars are downsampled"]=first?.cgImage?.width==128 && (first?.cgImage?.height ?? 999)<=128
            store.social.reset();store.social.previewMedia["fixture"]=bytes
            let replacement=await store.social.image("fixture",pixels:100)
            checks["reset removes decoded media"]=replacement != nil && first !== replacement
            checks["corrupt images fail safely"]=await MediaPreparation.shared.thumbnail(Data([0,1,2]),pixels:128)==nil
            checks["live messages and media JSON stay uncached"]=APIResponseCache.ttl("/conversations/one")==nil && APIResponseCache.ttl("/media/one")==nil
            await cache.trim();let trimmed=await cache.stats();checks["memory trimming releases response data"]=trimmed.bytes==0
        }catch{failure=error.localizedDescription}
        let report:[String:Any]=["checks":checks,"passed":checks.count==9 && checks.values.allSatisfy{$0} && failure.isEmpty,"error":failure,"scope":"Native iOS simulator; fixture-only cache, concurrency and image pipeline checks"]
        let url=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("performance-results.json")
        if let bytes=try? JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]){try? bytes.write(to:url,options:.atomic)}
    }
    static func renderCertificatePreview() {
        if let url=try? CertificatePDF.make(LearningFixtures.certificate,api:"https://example.invalid"){let destination=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("PeerUp-Sample-Certificate.pdf");try? FileManager.default.removeItem(at:destination);try? FileManager.default.copyItem(at:url,to:destination)}
    }
    static func runClerkConnection() async {
        var checks:[String:Bool]=["configured":ClerkBridge.configured,"sdkLoaded":ClerkBridge.instance?.isLoaded==true]
        struct Health:Decodable{var status:String;var service:String;var auth:String;var clerkIssuer:String?}
        var connectionError=""
        do{let health:Health=try await APIClient().request("GET","/health");checks["backendHealthy"]=health.status=="ok";checks["clerkMode"]=health.auth=="clerk";checks["sameIssuer"]=health.clerkIssuer==ClerkBridge.issuer}catch{connectionError=error.localizedDescription}
        let report:[String:Any]=["checks":checks,"passed":checks.count==5 && checks.values.allSatisfy{$0},"error":connectionError,"liveSignInVerified":false]
        let url=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("clerk-connection-results.json")
        if let bytes=try? JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]){try? bytes.write(to:url,options:.atomic)}
    }
    static func runMessaging() async {
        var checks:[String:Bool]=[:];var failure=""
        let api=APIClient(baseURL:URL(string:"http://127.0.0.1:8788")!)
        let store=AppStore(api:api)
        var profile=StudentProfile();profile.name="DM native fixture";profile.age=16;profile.username="dm_"+String(UUID().uuidString.prefix(8)).lowercased()
        var peerToken:String?
        do {
            let registered=await store.register(email:"dm-\(UUID().uuidString)@test.peerup.local",password:"isolated-dm-fixture-password",profile:profile)
            checks["native registration"]=registered
            guard registered else{throw APIError(message:store.actionError ?? "Registration failed")}
            profile.username += "_peer"
            let peer:AuthResponse=try await api.request("POST","/auth/register",body:APIClient.encoder.encode(RegisterRequest(email:"peer-\(UUID().uuidString)@test.peerup.local",password:"isolated-dm-fixture-password",profile:profile,acceptedTerms:true)))
            peerToken=peer.token
            guard let cid=await store.social.openDM(peer.data.userID) else{throw APIError(message:"Conversation missing")}
            checks["pending consent"]=store.social.conversations.first{$0.id==cid}?.status=="pending"
            checks["intro sends"]=await store.social.send(cid,text:"Hello from native")
            let accepted:Conversation=try await api.request("POST","/conversations/"+cid+"/accept",body:Data("{}".utf8),token:peer.token)
            checks["peer accepted"]=accepted.status=="accepted"
            await store.social.conversation(cid)
            store.social.drafts[cid]="submitted draft"
            let send=Task{await store.social.send(cid,text:"A delivered message",clientID:"native-retry-001")}
            await Task.yield();store.social.drafts[cid]="New text typed during delivery"
            checks["native delivery"]=await send.value
            checks["new draft preserved"]=store.social.drafts[cid]=="New text typed during delivery"
            checks["pending removed after ack"]=store.social.pending[cid]?.isEmpty==true
            checks["same key retry acknowledged"]=await store.social.send(cid,text:"A delivered message",clientID:"native-retry-001")
            checks["retry no duplicate"]=store.social.conversations.first{$0.id==cid}?.messages.count==2
            checks["failed send reported"]=await store.social.send(cid,text:String(repeating:"x",count:2001))==false
            checks["failed content retained"]=store.social.pending[cid]?.first?.failed==true && store.social.pending[cid]?.first?.text.count==2001
            if let pending=store.social.pending[cid]?.first{store.social.discard(cid,clientID:pending.id)}
            checks["discard failed message"]=store.social.pending[cid]?.isEmpty==true
            await store.social.loadInbox()
            checks["inbox summary preserves full thread"]=store.social.conversations.first{$0.id==cid}?.messages.count==2
            let _:Conversation=try await api.request("POST","/conversations/"+cid+"/messages",body:APIClient.encoder.encode(DMRequest(kind:"text",text:"Peer reply",clientID:"native-peer-reply")),token:peer.token)
            await store.social.conversation(cid)
            checks["native polling gets reply"]=store.social.conversations.first{$0.id==cid}?.messages.last?.text=="Peer reply"
            await store.clearReadCache()
            checks["cache clear keeps draft"]=store.social.drafts[cid]=="New text typed during delivery"
            _=await store.block(peer.data.userID)
            checks["block purges conversation and draft"] = !store.social.conversations.contains{$0.id==cid} && store.social.drafts[cid]==nil
        }catch{failure=error.localizedDescription}
        if let peerToken{let _:EmptyResponse?=try? await api.request("DELETE","/me",token:peerToken)}
        checks["fixture cleanup"]=await store.deleteAccount()
        let report:[String:Any]=["passed":checks.count>=16 && checks.values.allSatisfy{$0},"checks":checks,"error":failure]
        let url=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("messaging-smoke-results.json")
        if let bytes=try? JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]){try? bytes.write(to:url,options:.atomic)}
    }
    static func run() async {
        var checks:[String:Bool]=[:]
        var failure=""
        let client=APIClient(baseURL:URL(string:ProcessInfo.processInfo.environment["PEERUP_SMOKE_API_URL"] ?? "http://localhost:8788")!)
        let store=AppStore(api:client)
        var profile=StudentProfile();profile.name="Native test fixture";profile.realName="Native Private Full Name";profile.age=16;profile.username="native_"+String(UUID().uuidString.replacingOccurrences(of:"-",with:"").prefix(8)).lowercased();profile.learningStyle="Görerek";profile.preferredMinutes=45
        let email="smoke-\(UUID().uuidString.lowercased())@test.peerup.local"
        checks["register"]=await store.register(email:email,password:"smoke-test-fixture-password",profile:profile)
        if checks["register"]==true {
            checks["keychain"]=TokenVault.read() != nil
            checks["snapshotDecode"]=store.data.email==email && store.data.onboarded
            profile.topic="Denklemler"
            checks["profile"]=await store.updateProfile(profile)
            checks["privateIdentityRoundTrip"]=store.data.profile.realName==profile.realName && store.data.profile.age==16
            checks["handleAndPreferencesRoundTrip"]=store.data.profile.username==profile.username && store.data.profile.learningStyle=="Görerek" && store.data.profile.preferredMinutes==45
            checks["plan"]=await store.createPlan(subject:"Matematik",topic:"Denklemler",minutes:45,goal:"Temelleri anlamak")
            checks["planDuration"]=store.data.plan?.duration==45
            if let step=store.data.plan?.steps.first {await store.toggleStep(step);checks["planStep"]=store.data.plan?.steps.first?.done==true}
            checks["goal"]=await store.setGoal(3)
            checks["goalPreferenceSync"]=store.data.profile.preferredGoal==3
            do {
                let result:AuthResponse=try await client.request("POST","/auth/login",body:APIClient.encoder.encode(LoginRequest(email:email,password:"smoke-test-fixture-password")))
                checks["login"]=result.data.userID==store.data.userID
            } catch { checks["login"]=false;failure=error.localizedDescription }
            do {
                let _:AuthResponse=try await client.request("POST","/auth/login",body:APIClient.encoder.encode(LoginRequest(email:email,password:"incorrect-password")))
                checks["invalidLoginRejected"]=false
            } catch {checks["invalidLoginRejected"]=true}
            let peers=GalleryFixture.peers
            checks["matchRanking"]=TutorRanking.score(peers[0],profile:profile,preferences:DiscoveryPreferences()) > TutorRanking.score(peers[2],profile:profile,preferences:DiscoveryPreferences())
            let filters=DiscoveryPreferences(subject:"Matematik",day:"Sal",format:"Çevrim içi")
            checks["discoveryFilters"]=TutorRanking.matches(peers[1],search:"",preferences:filters) && !TutorRanking.matches(peers[0],search:"",preferences:filters)
            checks["matchReasons"]=TutorRanking.reasons(peers[0],profile:profile).contains("Matematik desteği")
            store.toggleSavedTutor(peers[0].id)
            checks["savedTutor"]=store.savedTutorIDs.contains(peers[0].id)
            store.toggleSavedTutor(peers[0].id)
            await store.social.profile(store.data.userID)
            checks["socialProfileDecode"]=store.social.mine?.id==store.data.userID
            let renderer=UIGraphicsImageRenderer(size:CGSize(width:16,height:16))
            let jpeg=renderer.image{ctx in UIColor.systemBlue.setFill();ctx.fill(CGRect(x:0,y:0,width:16,height:16))}.jpegData(compressionQuality:0.7)!
            if let media=await store.social.upload(jpeg),var draft=store.social.mine?.profile {
                checks["photoUpload"]=true;draft.avatarID=media;draft.bio="Native profile fixture";draft.blocks=[ProfileBlock(kind:"text",title:"README",content:"**Learning**")]
                checks["richProfileSave"]=await store.social.save(draft)
                checks["earnedPhotoBadge"]=store.social.mine?.achievements.contains{$0.id=="hello" && $0.earnedAt != nil}==true
                let bytes=await store.social.media(media);checks["photoRoundTrip"]=bytes.flatMap{MediaTools.thumbnail($0)} != nil
            }
            do {
                var otherProfile=profile;otherProfile.username += "_peer"
                let other:AuthResponse=try await client.request("POST","/auth/register",body:APIClient.encoder.encode(RegisterRequest(email:"peer-\(UUID().uuidString)@test.peerup.local",password:"native-social-fixture-password",profile:otherProfile,acceptedTerms:true)))
                if let cid=await store.social.openDM(other.data.userID) {
                    checks["directMessageRequest"]=store.social.conversations.first{$0.id==cid}?.status=="pending"
                    checks["directMessageSend"]=await store.social.send(cid,text:"A native hello")
                    let accepted:Conversation=try await client.request("POST","/conversations/"+cid+"/accept",body:Data("{}".utf8),token:other.token)
                    checks["directMessageAccept"]=accepted.status=="accepted" && accepted.messages.count==1
                    _=await store.social.action("/conversations/"+cid+"/call",["kind":"voice"])
                    if let call=store.social.conversations.first(where:{$0.id==cid})?.calls.first {
                        let result:Conversation=try await client.request("POST","/calls/"+call.id+"/accept",body:Data("{}".utf8),token:other.token)
                        checks["callSignaling"]=result.calls.first?.status=="accepted" && result.calls.first?.secret != nil
                        _=await store.social.action("/calls/"+call.id+"/end",[String:String]())
                    }
                }
                let _:EmptyResponse=try await client.request("DELETE","/me",token:other.token)
            }catch{failure=error.localizedDescription}
            do {
                let summary:LearningSummary=try await client.request("GET","/learning",token:TokenVault.read());checks["learningSummary"]=summary.certificateTarget==20
                let body=AIStudyRequest(subject:"Matematik",topic:"Bileşke fonksiyonlar",duration:15,source:"",aiConsent:true)
                let quiz:LearningItem=try await client.request("POST","/ai/quiz",body:APIClient.encoder.encode(body),token:TokenVault.read());checks["liveAIQuiz"]=quiz.content.questions?.count==5;checks["quizAnswersHidden"]=quiz.content.questions?.allSatisfy{$0.correct==nil}==true
                let result:QuizResult=try await client.request("POST","/quizzes/"+quiz.id+"/submit",body:APIClient.encoder.encode(QuizSubmission(answers:[0,0,0,0,0])),token:TokenVault.read());checks["quizSubmission"]=result.total==5 && result.questions.count==5 && result.score==result.questions.filter{$0.correct==0}.count
                let notesBody=AIStudyRequest(subject:"Matematik",topic:"Fonksiyonlar",duration:15,source:"Bileşke fonksiyonlarda önce içteki fonksiyon uygulanır. f(x)=2x+1, g(x)=x+3 ise f(g(x))=2x+7 olur.",aiConsent:true)
                let notes:LearningItem=try await client.request("POST","/ai/notes",body:APIClient.encoder.encode(notesBody),token:TokenVault.read());checks["liveAINotes"] = !(notes.content.summary ?? "").isEmpty
                let plan:LearningItem=try await client.request("POST","/ai/plan",body:APIClient.encoder.encode(body),token:TokenVault.read());checks["liveAIPlan"]=plan.content.steps?.reduce(0,{$0+$1.minutes})==15
                let lesson:LearningItem=try await client.request("POST","/ai/lesson",body:APIClient.encoder.encode(body),token:TokenVault.read());checks["liveAITeacherLesson"]=lesson.content.sections?.count ?? 0 >= 3
                let conversation:LessonConversation=try await client.request("POST","/lessons/"+lesson.id+"/messages",body:APIClient.encoder.encode(LessonQuestion(question:"f(x)=2x+1, g(x)=x+3 için f(g(2)) nasıl bulunur?",turn:0,aiConsent:true)),token:TokenVault.read());checks["liveTeacherReply"]=conversation.messages.count==1 && !conversation.messages[0].answer.isEmpty
                let written:LearningItem=try await client.request("POST","/ai/written",body:APIClient.encoder.encode(body),token:TokenVault.read());checks["liveWrittenQuiz"]=written.content.questions?.count==5 && written.content.questions?.allSatisfy{$0.options.isEmpty}==true
                let writtenResult:WrittenResult=try await client.request("POST","/written-quizzes/"+written.id+"/submit",body:APIClient.encoder.encode(WrittenSubmission(answers:Array(repeating:"Önce içteki fonksiyon uygulanır. Sonra sonuç dıştaki fonksiyona girdi olur.",count:5),aiConsent:true)),token:TokenVault.read());checks["liveWrittenGrading"]=writtenResult.total==10 && writtenResult.grades.count==5
                let progress:LearningSummary=try await client.request("GET","/learning",token:TokenVault.read());checks["realProgressStats"]=progress.stats?.attempts==2 && progress.stats?.weekly.count==7
                let certificate=LearningCertificate(id:"sample-proof",name:"Sample Participant",lessons:20,issued:"2026-10-11",token:"sample-not-issued",title:"Sample Participation")
                let pdf=try CertificatePDF.make(certificate,api:client.baseURL.absoluteString);checks["nativeCertificatePDF"]=try Data(contentsOf:pdf).starts(with:Data("%PDF".utf8))
            }catch{failure=error.localizedDescription}
            checks["deleteAccount"]=await store.deleteAccount()
            checks["tokenRemoved"]=TokenVault.read()==nil
        } else {failure=store.actionError ?? "Registration failed"}
        if failure.isEmpty {failure=store.actionError ?? ""}
        let report:[String:Any]=["passed":checks.count>=40 && checks.values.allSatisfy{$0},"checks":checks,"error":failure]
        let url=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("native-smoke-results.json")
        if let bytes=try? JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]) {try? bytes.write(to:url,options:.atomic)}
    }
}

private actor PerformanceLoadCounter {
    private(set) var count=0
    private(set) var started=false
    func load()->Data {count+=1;return Data(repeating:7,count:32)}
    func markStarted(){started=true}
}
#endif
