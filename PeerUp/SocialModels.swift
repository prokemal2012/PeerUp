import SwiftUI
import Observation

struct ProfileBlock:Codable,Identifiable,Hashable,Sendable {var id=UUID().uuidString;var kind="text";var title="";var content=""}
struct SocialProfile:Codable,Sendable {
    var headline="";var bio="";var pronouns="";var avatarID:String?;var coverID:String?;var bannerID:String?
    var blocks:[ProfileBlock]=[];var discoverable=true;var leaderboardOptIn=false;var openDMs=false;var featuredBadges:[String]=[]
}
struct EarnedBadge:Codable,Identifiable,Sendable {var id:String;var progress:Int;var target:Int;var earnedAt:Date?}
struct ProfileLearningDay:Codable,Identifiable,Sendable {var day:String;var count:Int;var id:String{day}}
struct ProfileLearning:Codable,Sendable {var completedLessons:Int;var completedCourses:Int;var activeDays:Int;var weekly:[ProfileLearningDay]}
struct PublicProfile:Codable,Identifiable,Sendable {
    var id:String;var name:String;var username:String?=nil;var grade:Int;var needs:[String];var offers:[String];var role:String;var profile:SocialProfile;var achievements:[EarnedBadge];var followers:Int;var following:Int;var isFollowing:Bool;var completedSessions:Int;var isSample:Bool?;var bookingSubjects:[String]?;var days:[String]?;var start:String?;var end:String?;var format:String?
    var joinedAt:Date?;var learning:ProfileLearning?
    var bookingPeer:Peer{let subjects=bookingSubjects ?? Array(Set(offers+needs)).sorted();let available=subjects.isEmpty ? allSubjects:subjects;return Peer(id:id,name:name,subject:available.first ?? "Matematik",subjects:available,topic:profile.headline,needs:needs.joined(separator:" · "),grade:grade,days:days ?? weekDays,time:(start ?? "16:00")+"–"+(end ?? "19:00"),emoji:"",colorIndex:0,bio:profile.bio,format:format ?? "Çevrim içi",experience:"Akran çalışma oturumu",reviewed:role=="tutor",avatarID:profile.avatarID,isSample:isSample)}
}
struct BoardEntry:Decodable,Identifiable,Sendable {var id:String;var name:String;var avatarID:String?;var points:Int;var completedSessions:Int}
struct DirectMessage:Codable,Identifiable,Sendable,Equatable {var id:String;var kind:String;var text:String;var mediaID:String?;var date:Date;var isMine:Bool;var clientID:String?=nil}
struct PeerCall:Codable,Identifiable,Sendable,Equatable {var id:String;var conversationID:String;var kind:String;var status:String;var isCaller:Bool;var createdAt:Date;var secret:String?}
struct Conversation:Codable,Identifiable,Sendable,Equatable {var id:String;var peerID:String;var peerName:String;var avatarID:String?;var status:String;var isInitiator:Bool;var messages:[DirectMessage];var calls:[PeerCall];var isSummary:Bool?=nil;var hasEarlier:Bool?=nil}
struct MediaFile:Decodable,Sendable {var id:String;var mime:String;var data:String}
struct MediaID:Decodable,Sendable {var id:String}
struct UploadRequest:Encodable {var kind:String;var mime:String;var data:String}
struct DMRequest:Encodable {var kind:String;var text:String;var mediaID:String?;var clientID:String?=nil}

struct PendingDirectMessage:Identifiable {var id:String;var kind:String;var text:String;var mediaID:String?;var date=Date();var failed=false;var message:DirectMessage{DirectMessage(id:"pending-"+id,kind:kind,text:text,mediaID:mediaID,date:date,isMine:true,clientID:id)}}

@MainActor @Observable final class SocialStore {
    weak var app:AppStore?
    var profiles:[String:PublicProfile]=[:]
    var people:[PublicProfile]=[]
    var leaderboard:[BoardEntry]=[]
    var connections:[String:[PublicProfile]]=[:]
    var conversations:[Conversation]=[]
    var error:String?
    var lastUnlocked:String?
    var busy=false
    var pending:[String:[PendingDirectMessage]]=[:]
    var drafts:[String:String]=[:]
    var conversationErrors:[String:String]=[:]
    var inboxError:String?
    var loadingInbox=false
    var sending:Set<String>=[]
    var loadingEarlier:Set<String>=[]
    private var revisions:[String:Int]=[:]
    private var actionLocks:Set<String>=[]
    private var allHistory:Set<String>=[]
    private let images=NSCache<NSString,UIImage>()
    var previewMedia:[String:Data]=[:]
    private var loading=Set<String>()
    private let cache=NSCache<NSString,NSData>()
    @ObservationIgnored private var mediaEpoch=0
    @ObservationIgnored private var mediaFlights:[String:Task<Data?,Never>]=[:]
    @ObservationIgnored private var imageFlights:[String:Task<UIImage?,Never>]=[:]
    var mine:PublicProfile?{guard let id=app?.data.userID else{return nil};return profiles[id]}
    func reset(){clearMediaCache();profiles=[:];previewMedia=[:];people=[];leaderboard=[];conversations=[];connections=[:];loading.removeAll();pending=[:];drafts=[:];conversationErrors=[:];inboxError=nil;loadingInbox=false;sending=[];loadingEarlier=[];revisions=[:];actionLocks=[];allHistory=[];error=nil;lastUnlocked=nil}
    func profile(_ id:String) async {let account=app?.data.userID;guard let app,!app.isScreenshotPreview,!loading.contains("profile"+id) else{return};loading.insert("profile"+id);defer{loading.remove("profile"+id)};do{let p:PublicProfile=try await app.socialRequest("GET",id==app.data.userID ? "/me/social":"/profiles/"+id);if app.data.userID==account && !Task.isCancelled{acceptProfile(p);error=nil}}catch{if let e=error as? APIError,[403,404].contains(e.statusCode ?? 0){profiles.removeValue(forKey:id)};if !Task.isCancelled && !(error is CancellationError){self.error=error.localizedDescription}}}
    func loadPeople() async {let account=app?.data.userID;guard let app,!app.isScreenshotPreview,!loading.contains("people") else{return};loading.insert("people");defer{loading.remove("people")};do{let result:[PublicProfile]=try await app.socialRequest("GET","/people");if app.data.userID==account && !Task.isCancelled{people=result;error=nil}}catch{if !Task.isCancelled && !(error is CancellationError){self.error=error.localizedDescription}}}
    func loadBoard() async {let account=app?.data.userID;guard let app,!app.isScreenshotPreview else{return};do{let result:[BoardEntry]=try await app.socialRequest("GET","/leaderboard");if app.data.userID==account && !Task.isCancelled{leaderboard=result;error=nil}}catch{if !(error is CancellationError){self.error=error.localizedDescription}}}
    func loadConnections(_ id:String,following:Bool) async{guard let app,!app.isScreenshotPreview else{return};do{let list:[PublicProfile]=try await app.socialRequest("GET","/profiles/"+id+(following ? "/following":"/followers"));connections[id+(following ? "following":"followers")]=list}catch{if !(error is CancellationError){self.error=error.localizedDescription}}}
    func save(_ p:SocialProfile) async ->Bool {guard let app,!busy else{return false};
        #if DEBUG
        if app.isScreenshotPreview{if var mine{mine.profile=p;acceptProfile(mine);error=nil;return true};return false}
        #endif
        busy=true;defer{busy=false};do{let result:PublicProfile=try await app.socialRequest("PATCH","/me/social",body:APIClient.encoder.encode(p));acceptProfile(result);error=nil;return true}catch{if !(error is CancellationError){self.error=error.localizedDescription};return false}}
    func follow(_ id:String) async {guard let app,!busy else{return};busy=true;defer{busy=false};do{let p:PublicProfile=try await app.socialRequest(profiles[id]?.isFollowing==true ? "DELETE":"POST","/follow/"+id,body:Data("{}".utf8));profiles[id]=p;await profile(app.data.userID)}catch{if !(error is CancellationError){self.error=error.localizedDescription}}}
    func loadInbox() async {
        let account=app?.data.userID
        guard let app,!app.isScreenshotPreview,!loading.contains("inbox") else{return}
        loading.insert("inbox");loadingInbox=true;let versions=revisions
        defer{loading.remove("inbox");loadingInbox=false}
        do{let result:[Conversation]=try await app.socialRequest("GET","/conversations")
            guard app.data.userID==account,!Task.isCancelled else{return}
            var next=conversations
            var positions=Dictionary(uniqueKeysWithValues:next.enumerated().map{($1.id,$0)})
            for value in result where revisions[value.id,default:0]==versions[value.id,default:0]{
                if let index=positions[value.id]{next[index]=merge(value,with:next[index])}
                else{positions[value.id]=next.count;next.append(value)}
                acknowledge(value)
            }
            let visible=Set(result.map(\.id));next.removeAll{!visible.contains($0.id) && !sending.contains($0.id) && revisions[$0.id,default:0]==versions[$0.id,default:0]}
            let order=Dictionary(uniqueKeysWithValues:result.enumerated().map{($1.id,$0)})
            next.sort{order[$0.id,default:Int.max]<order[$1.id,default:Int.max]}
            if next != conversations{conversations=next};inboxError=nil
        }catch{if app.data.userID==account,!Task.isCancelled,!(error is CancellationError){inboxError=error.localizedDescription}}
    }
    func openDM(_ id:String) async ->String? {guard let app,!actionLocks.contains("open-"+id) else{return nil}
        if app.isScreenshotPreview{if let c=conversations.first(where:{$0.peerID==id}){return c.id};let c=Conversation(id:UUID().uuidString,peerID:id,peerName:profiles[id]?.name ?? app.tutors.first{$0.id==id}?.name ?? "Örnek kullanıcı",avatarID:profiles[id]?.profile.avatarID,status:"accepted",isInitiator:true,messages:[DirectMessage(id:UUID().uuidString,kind:"text",text:"Bu bir örnek sohbet. Gerçek bir kişi yanıt vermiyor.",mediaID:nil,date:Date(),isMine:false)],calls:[]);update(c);return c.id}
        actionLocks.insert("open-"+id);defer{actionLocks.remove("open-"+id)}
        do{let c:Conversation=try await app.socialRequest("POST","/conversations",body:APIClient.encoder.encode(["peerID":id]));revisions[c.id,default:0]+=1;update(c);return c.id}catch{if !(error is CancellationError){self.error=error.localizedDescription};return nil}
    }
    func conversation(_ id:String) async {
        let account=app?.data.userID
        guard let app,!app.isScreenshotPreview,!loading.contains(id) else{return}
        loading.insert(id);let revision=revisions[id,default:0];defer{loading.remove(id)}
        do{let c:Conversation=try await app.socialRequest("GET","/conversations/"+id)
            guard app.data.userID==account,!Task.isCancelled,revisions[id,default:0]==revision else{return};update(c);conversationErrors[id]=nil
        }catch{guard app.data.userID==account,!Task.isCancelled,!(error is CancellationError) else{return};if let e=error as? APIError,[403,404].contains(e.statusCode ?? 0){conversations.removeAll{$0.id==id};pending[id]=nil;drafts[id]=nil};conversationErrors[id]=error.localizedDescription}
    }
    func earlier(_ id:String) async {
        guard let app,let first=conversations.first(where:{$0.id==id})?.messages.first,!loadingEarlier.contains(id),!allHistory.contains(id) else{return}
        loadingEarlier.insert(id);defer{loadingEarlier.remove(id)}
        do{let c:Conversation=try await app.socialRequest("GET","/conversations/"+id+"/before/"+first.id)
            if let i=conversations.firstIndex(where:{$0.id==id}){let existing=Set(conversations[i].messages.map(\.id));conversations[i].messages=c.messages.filter{!existing.contains($0.id)}+conversations[i].messages;conversations[i].hasEarlier=c.hasEarlier;if c.hasEarlier==false{allHistory.insert(id)}}
        }catch{if !(error is CancellationError){conversationErrors[id]=error.localizedDescription}}
    }
    func action<B:Encodable>(_ path:String,_ body:B) async ->Bool {
        guard let app,!actionLocks.contains(path) else{return false}
        actionLocks.insert(path);defer{actionLocks.remove(path)}
        let parts=path.split(separator:"/");let cid=parts.first=="conversations" && parts.count>1 ? String(parts[1]):nil
        if let cid{revisions[cid,default:0]+=1}
        do{let c:Conversation=try await app.socialRequest("POST",path,body:APIClient.encoder.encode(body));revisions[c.id,default:0]+=1;update(c);conversationErrors[c.id]=nil;return true}catch{if !(error is CancellationError){if let cid{conversationErrors[cid]=error.localizedDescription}else{self.error=error.localizedDescription}};return false}
    }
    func send(_ id:String,text:String,kind:String="text",media:String?=nil,clientID:String?=nil) async ->Bool {
        guard let app,!sending.contains(id) else{return false}
        let account=app.data.userID,key=clientID ?? UUID().uuidString
        if let i=pending[id]?.firstIndex(where:{$0.id==key}){pending[id]?[i].failed=false}else{pending[id,default:[]].append(PendingDirectMessage(id:key,kind:kind,text:text,mediaID:media))}
        sending.insert(id);revisions[id,default:0]+=1;defer{sending.remove(id)}
        do{
            if app.isScreenshotPreview{if let i=conversations.firstIndex(where:{$0.id==id}){conversations[i].messages.append(DirectMessage(id:UUID().uuidString,kind:kind,text:text,mediaID:media,date:Date(),isMine:true,clientID:key))}}
            else{let c:Conversation=try await app.socialRequest("POST","/conversations/"+id+"/messages",body:APIClient.encoder.encode(DMRequest(kind:kind,text:text,mediaID:media,clientID:key)));guard app.data.userID==account else{return false};update(c)}
            revisions[id,default:0]+=1;pending[id]?.removeAll{$0.id==key};conversationErrors[id]=nil;return true
        }catch{guard app.data.userID==account else{return false};if let i=pending[id]?.firstIndex(where:{$0.id==key}){pending[id]?[i].failed=true};if !(error is CancellationError){conversationErrors[id]=error.localizedDescription};return false}
    }
    func retry(_ id:String,message:PendingDirectMessage) async {_=await send(id,text:message.text,kind:message.kind,media:message.mediaID,clientID:message.id)}
    func discard(_ id:String,clientID:String){pending[id]?.removeAll{$0.id==clientID}}
    func upload(_ bytes:Data,kind:String="image") async ->String? {guard let app else{return nil};do{let r:MediaID=try await app.socialRequest("POST","/media",body:APIClient.encoder.encode(UploadRequest(kind:kind,mime:kind=="image" ? "image/jpeg":"audio/mp4",data:bytes.base64EncodedString())));return r.id}catch{if !(error is CancellationError){self.error=error.localizedDescription};return nil}}
    func media(_ id:String) async ->Data? {
        if let data=previewMedia[id]{return data}
        if let d=cache.object(forKey:id as NSString){return d as Data}
        if let flight=mediaFlights[id]{let epoch=mediaEpoch;let data=await flight.value;return mediaEpoch==epoch ? data:nil}
        guard let app,!app.isScreenshotPreview else{return nil}
        let account=app.data.userID,epoch=mediaEpoch
        let task=Task<Data?,Never>{
            do {
                let m:MediaFile=try await app.socialRequest("GET","/media/"+id)
                guard let data=await MediaPreparation.shared.decodeBase64(m.data),!Task.isCancelled,self.mediaEpoch==epoch,app.data.userID==account else{return nil}
                self.cache.totalCostLimit=AppResourceBudget.mediaBytes;self.cache.countLimit=48
                self.cache.setObject(data as NSData,forKey:id as NSString,cost:data.count)
                return data
            }catch{return nil}
        }
        mediaFlights[id]=task
        let data=await task.value
        guard mediaEpoch==epoch,app.data.userID==account else{return nil}
        mediaFlights[id]=nil
        return data
    }
    private func acceptProfile(_ p:PublicProfile){if p.id==app?.data.userID,let old=profiles[p.id]{let earned=Set(old.achievements.filter{$0.earnedAt != nil}.map(\.id));lastUnlocked=p.achievements.first{$0.earnedAt != nil && !earned.contains($0.id)}?.id ?? lastUnlocked};profiles[p.id]=p}
    func trimMediaCache(){cache.removeAllObjects();images.removeAllObjects()}
    func clearMediaCache(){mediaEpoch+=1;for task in mediaFlights.values{task.cancel()};for task in imageFlights.values{task.cancel()};mediaFlights=[:];imageFlights=[:];trimMediaCache()}
    func image(_ id:String,pixels:Int=1024) async ->UIImage? {
        // Nearby avatar sizes share a thumbnail instead of retaining tiny variations.
        let target=max(64,min(1024,((pixels+63)/64)*64)),key=id+"-"+String(target)
        if let image=images.object(forKey:key as NSString){return image}
        if let flight=imageFlights[key]{let epoch=mediaEpoch;let image=await flight.value;return mediaEpoch==epoch ? image:nil}
        let account=app?.data.userID,epoch=mediaEpoch
        let task=Task<UIImage?,Never>{
            guard let data=await self.media(id),!Task.isCancelled,
                  let image=await MediaPreparation.shared.thumbnail(data,pixels:target),
                  !Task.isCancelled,self.app?.data.userID==account,self.mediaEpoch==epoch else{return nil}
            self.images.totalCostLimit=AppResourceBudget.imageBytes;self.images.countLimit=80
            self.images.setObject(image,forKey:key as NSString,cost:(image.cgImage?.bytesPerRow ?? target*4)*(image.cgImage?.height ?? target))
            return image
        }
        imageFlights[key]=task
        let result=await task.value
        guard mediaEpoch==epoch,app?.data.userID==account else{return nil}
        imageFlights[key]=nil
        return result
    }
    func removeBlocked(_ peer:String){profiles[peer]=nil;people.removeAll{$0.id==peer};for c in conversations where c.peerID==peer{revisions[c.id,default:0]+=1;pending[c.id]=nil;drafts[c.id]=nil;conversationErrors[c.id]=nil};conversations.removeAll{$0.peerID==peer};clearMediaCache()}
    private func merge(_ incoming:Conversation,with old:Conversation)->Conversation {
        var c=incoming
        if c.isSummary==true{let ids=Set(old.messages.map(\.id));c.messages=old.messages+c.messages.filter{!ids.contains($0.id)};c.hasEarlier=old.hasEarlier;c.isSummary=old.isSummary}
        else{let ids=Set(c.messages.map(\.id));c.messages=old.messages.filter{!ids.contains($0.id)}+c.messages}
        if allHistory.contains(c.id){c.hasEarlier=false}
        return c
    }
    private func acknowledge(_ c:Conversation){
        let received=Set(c.messages.compactMap(\.clientID));pending[c.id]?.removeAll{received.contains($0.id)}
    }
    private func update(_ incoming:Conversation){
        if let i=conversations.firstIndex(where:{$0.id==incoming.id}){
            let merged=merge(incoming,with:conversations[i]);acknowledge(merged)
            guard merged != conversations[i] else{return}
            conversations[i]=merged
        }else{conversations.insert(incoming,at:0);acknowledge(incoming)}
        conversations.sort{($0.messages.last?.date ?? .distantPast)>($1.messages.last?.date ?? .distantPast)}
    }
}
