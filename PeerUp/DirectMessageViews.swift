import SwiftUI
import PhotosUI
import AVFoundation

struct InboxView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.scenePhase)private var scenePhase
    @Environment(\.isRootTabActive)private var tabActive
    @State private var filter="Tümü"
    @State private var search=""
    private var filtered:[Conversation]{store.social.conversations.filter{(filter != "İstekler" || ($0.status=="pending" && !$0.isInitiator)) && $0.status != "declined" && (search.isEmpty || $0.peerName.localizedCaseInsensitiveContains(search) || ($0.messages.last?.text.localizedCaseInsensitiveContains(search) ?? false))}}
    private var requests:Int{store.social.conversations.filter{$0.status=="pending" && !$0.isInitiator}.count}
    var body:some View {
        ScrollView{LazyVStack(alignment:.leading,spacing:23){
            HStack(alignment:.top){VStack(alignment:.leading,spacing:7){Text("Birlikte başlar.").font(.largeTitle.bold()).tracking(-0.8);Text("Sorular, fikirler, küçük merhabalar.").font(.subheadline).foregroundStyle(.secondary)};Spacer(minLength:4);NavigationLink(value:Route.community){Image(systemName:"square.and.pencil").font(.system(size:21,weight:.medium)).frame(width:44,height:44).background(Theme.soft,in:Circle())}.accessibilityLabel("Yeni sohbet")}
            AppSearchField(placeholder:"Kişi veya mesaj ara",text:$search)
            HStack{AppChoiceField("Sohbetler",selection:$filter,options:["Tümü","İstekler"],segments:true);if requests>0{Text("\(requests) istek").font(.caption.weight(.medium)).foregroundStyle(.secondary).fixedSize()}}
            if let error=store.social.inboxError{StatePanel(kind:.error,title:"Sohbetler yenilenemedi",message:error,actionTitle:"Yeniden dene"){Task{await store.social.loadInbox()}}}
            if store.social.loadingInbox && store.social.conversations.isEmpty{InboxSkeleton()}
            else if filtered.isEmpty{StatePanel(kind:.empty,title:search.isEmpty ? "İlk merhabaya yer var.":"Bir eşleşme bulamadık.",message:search.isEmpty ? "Bir öğrenme arkadaşının profilinden sohbet başlat.":"Başka bir isim veya kelime dene.",artwork:search.isEmpty ? .friends:.search);NavigationLink(value:Route.community){Label("Öğrenme arkadaşını bul",systemImage:"person.2").frame(maxWidth:.infinity)}.buttonStyle(AppActionStyle())}
            else{VStack(spacing:0){ForEach(filtered){c in NavigationLink(value:Route.dm(c.id)){InboxConversationRow(conversation:c)}.buttonStyle(PressButtonStyle());if c.id != filtered.last?.id{Divider().padding(.leading,74)}}}.padding(.horizontal,16).background(Theme.soft,in:RoundedRectangle(cornerRadius:24))}
        }.padding(20)}.background(Theme.canvas).navigationTitle("Mesajlar").navigationBarTitleDisplayMode(.inline)
        .peerRefreshable{await store.social.loadInbox()}
        .task(id:"\(scenePhase)-\(tabActive)"){guard scenePhase == .active && tabActive else{return};while !Task.isCancelled{await store.social.loadInbox();do{try await Task.sleep(for:.seconds(10))}catch{break}}}
    }
}
private struct InboxConversationRow:View {
    let conversation:Conversation
    private var snippet:String{if conversation.status=="pending"{return conversation.isInitiator ? "İsteğin yanıt bekliyor":"Sana bir sohbet isteği gönderdi"};guard let message=conversation.messages.last else{return "Bir merhaba yaz"};let prefix=message.isMine ? "Sen: ":"";return prefix+(message.kind=="voice" ? "Ses kaydı":message.kind=="image" ? "Fotoğraf":message.text)}
    var body:some View{HStack(spacing:14){MemberPhoto(id:conversation.avatarID,name:conversation.peerName,size:54);VStack(alignment:.leading,spacing:7){HStack(alignment:.firstTextBaseline){Text(conversation.peerName).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(1);Spacer(minLength:4);if let date=conversation.messages.last?.date{Text(Calendar.current.isDateInToday(date) ? date.formatted(date:.omitted,time:.shortened):date.formatted(.dateTime.day().month(.abbreviated))).font(.caption2).foregroundStyle(.tertiary)}};Text(snippet).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)};if conversation.calls.contains(where:{$0.status=="ringing" && !$0.isCaller}){Image(systemName:"phone.fill").foregroundStyle(Theme.blue)}else if conversation.status=="pending" && !conversation.isInitiator{Circle().fill(Theme.blue).frame(width:7,height:7)}}.padding(.vertical,19).frame(minHeight:87).contentShape(Rectangle())}
}
private struct DMBottomKey:PreferenceKey {static var defaultValue:CGFloat=0;static func reduce(value:inout CGFloat,nextValue:()->CGFloat){value=nextValue()}}
struct DMView:View {
    @Environment(\.peerReduceMotion)private var reduced
    @Environment(\.dynamicTypeSize)private var typeSize
    @Environment(AppStore.self)private var store
    @Environment(\.scenePhase)private var scenePhase
    @Environment(\.isRootTabActive)private var tabActive
    let id:String
    @State private var message=""
    @State private var photo:PhotosPickerItem?
    @State private var sendingMedia=false
    @State private var attachments=false
    @State private var voiceDraft:Data?
    @State private var liveCall:PeerCall?
    @State private var waitingCallID:String?
    @State private var historyAnchor:String?
    @State private var atBottom=true
    @State private var positioned=false
    @State private var newMessages=false
    @State private var localError:String?
    @FocusState private var typing:Bool
    @StateObject private var recorder=VoiceRecorder()
    init(id:String){self.id=id
        #if DEBUG
        if GalleryFixture.page=="dm-attachments"{_attachments=State(initialValue:true)}
        #endif
    }
    private var conversation:Conversation?{store.social.conversations.first{$0.id==id}}
    private var pending:[PendingDirectMessage]{store.social.pending[id] ?? []}
    private var sending:Bool{store.social.sending.contains(id)}
    private var tail:String{pending.last?.id ?? conversation?.messages.last?.id ?? "empty"}
    private var canSend:Bool{guard let c=conversation else{return false};return c.status=="accepted" || (c.status=="pending" && c.isInitiator && c.messages.isEmpty && pending.isEmpty)}
    private var waitingStatus:String?{conversation?.calls.first{$0.id==waitingCallID}?.status}
    var body:some View {
        VStack(spacing:0){
            GeometryReader{viewport in ScrollViewReader{proxy in
                ScrollView{LazyVStack(alignment:.leading,spacing:0){
                    if let c=conversation{transcript(c)}
                    else if let error=store.social.conversationErrors[id]{StatePanel(kind:.error,title:"Sohbet açılamadı",message:error,actionTitle:"Yeniden dene"){Task{await store.social.conversation(id)}}}
                    else{ChatSkeleton()}
                    Color.clear.frame(height:1).id("dm-bottom").layoutAuditID("last.dm").background(GeometryReader{g in Color.clear.preference(key:DMBottomKey.self,value:g.frame(in:.named("dm-scroll")).maxY)})
                }.padding(.horizontal,16).padding(.vertical,18)}
                .coordinateSpace(name:"dm-scroll").scrollDismissesKeyboard(.interactively)
                .onPreferenceChange(DMBottomKey.self){value in atBottom=value<=viewport.size.height+45;if atBottom{newMessages=false}}
                .onChange(of:tail){_,_ in if atBottom || !pending.isEmpty{withAnimation(reduced ? nil:.easeOut(duration:0.22)){proxy.scrollTo("dm-bottom",anchor:.bottom)}}else{newMessages=true}}
                .onChange(of:conversation?.messages.count){_,_ in position(proxy)}
                .onChange(of:conversation?.isSummary){_,_ in position(proxy)}
                .onChange(of:historyAnchor){_,anchor in if let anchor{proxy.scrollTo(anchor,anchor:.top);historyAnchor=nil}}
                .onChange(of:typing){_,on in if on && atBottom{Task{try? await Task.sleep(for:.milliseconds(250));guard !Task.isCancelled else{return};proxy.scrollTo("dm-bottom",anchor:.bottom)}}}
                .overlay(alignment:.bottom){if newMessages{Button{withAnimation(reduced ? nil:.default){proxy.scrollTo("dm-bottom",anchor:.bottom)};newMessages=false}label:{Label("Yeni mesajlar",systemImage:"arrow.down").font(.caption.weight(.semibold)).padding(.horizontal,16).padding(.vertical,12).background(.regularMaterial,in:Capsule()).shadow(color:.black.opacity(0.08),radius:10,y:3)}.padding(12)}}
                .task{await Task.yield();position(proxy)}
            }}
            composer.layoutAuditID("dm.composer")
        }.background(Theme.canvas).navigationTitle(conversation?.peerName ?? "Sohbet").navigationBarTitleDisplayMode(.inline)
        .toolbar{ToolbarItem(placement:.principal){header};ToolbarItem(placement:.topBarTrailing){callButtons}}
        .task(id:"\(scenePhase)-\(tabActive)"){guard scenePhase == .active && tabActive else{return};while !Task.isCancelled{await store.social.conversation(id);do{try await Task.sleep(for:.seconds(4))}catch{break}}}
        .task(id:photo){guard let photo else{return};sendingMedia=true;defer{sendingMedia=false;self.photo=nil};if let data=try? await photo.loadTransferable(type:Data.self),let jpeg=await MediaPreparation.shared.jpeg(data),let mid=await store.social.upload(jpeg){attachments=false;_=await store.social.send(id,text:"",kind:"image",media:mid)}else{localError=store.social.error ?? "Fotoğraf açılamadı. Başka bir görüntü seç."}}
        .fullScreenCover(item:$liveCall){LiveCallView(call:$0,peerName:conversation?.peerName ?? "PeerUp")}
        .onChange(of:waitingStatus){_,status in if status=="accepted",let call=conversation?.calls.first(where:{$0.id==waitingCallID}),liveCall==nil{waitingCallID=nil;liveCall=call}else if status=="ended"{waitingCallID=nil}}
        .onChange(of:recorder.finishedData){_,data in if let data{voiceDraft=data;recorder.finishedData=nil}}
        .onAppear{message=store.social.drafts[id] ?? ""}
        .onChange(of:message){_,text in if text.count>2000{message=String(text.prefix(2000))};store.social.drafts[id]=message}
        .onDisappear{recorder.cancel();store.social.drafts[id]=message}
    }
    private func position(_ proxy:ScrollViewProxy){if !positioned,let conversation,conversation.isSummary != true{proxy.scrollTo("dm-bottom",anchor:.bottom);positioned=true}}
    @ViewBuilder private var header:some View {
        if let c=conversation{NavigationLink(value:Route.publicProfile(c.peerID)){HStack(spacing:9){if !typeSize.isAccessibilitySize{MemberPhoto(id:c.avatarID,name:c.peerName,size:31)};VStack(alignment:.leading,spacing:2){Text(c.peerName).font(.subheadline.weight(.semibold)).lineLimit(1);if !typeSize.isAccessibilitySize{Text(c.status=="pending" ? "Sohbet isteği":"Profili görüntüle").font(.system(size:10,weight:.medium)).foregroundStyle(.secondary).lineLimit(1)}}}.foregroundStyle(.primary)}.frame(minHeight:44).buttonStyle(.plain).accessibilityLabel(c.peerName+", profili görüntüle")}
        else{Text("Sohbet").font(.headline)}
    }
    private var callButtons:some View{HStack(spacing:0){Button{invite("voice")}label:{Image(systemName:"phone").font(.system(size:18,weight:.medium)).frame(width:44,height:44)}.accessibilityLabel("Sesli ara");Button{invite("video")}label:{Image(systemName:"video").font(.system(size:19,weight:.medium)).frame(width:44,height:44)}.accessibilityLabel("Görüntülü ara")}.disabled(conversation?.status != "accepted")}
    @ViewBuilder private func transcript(_ c:Conversation)->some View {
        if c.status=="pending"{request(c).padding(.bottom,22)}
        if c.status=="declined"{StatePanel(kind:.empty,title:"Bu sohbet kapalı",message:"Sohbet isteği kabul edilmedi. Yeni mesaj gönderilemez.").padding(.bottom,20)}
        if c.hasEarlier==true && c.isSummary != true{Button{Task{let anchor=c.messages.first?.id;await store.social.earlier(id);if let anchor{historyAnchor=anchor}}}label:{HStack(spacing:8){if store.social.loadingEarlier.contains(id){AppProgress()}else{Image(systemName:"arrow.up")};Text("Önceki mesajları yükle")}.font(.caption.weight(.semibold)).frame(maxWidth:.infinity,minHeight:44)}.disabled(store.social.loadingEarlier.contains(id)).padding(.bottom,12)}
        ForEach(c.calls.filter{$0.status=="ringing" || $0.status=="accepted"}){call in callRow(call).padding(.bottom,18)}
        if c.messages.isEmpty && pending.isEmpty{VStack(spacing:13){MemberPhoto(id:c.avatarID,name:c.peerName,size:64);Text("Bir merhabayla başla.").font(.title3.weight(.semibold));Text("Bir soru sor. Birlikte bir fikir bul.").font(.subheadline).foregroundStyle(.secondary)}.frame(maxWidth:.infinity).padding(.vertical,45)}
        ForEach(Array(c.messages.enumerated()),id:\.element.id){index,m in
            let previous=index>0 ? c.messages[index-1]:nil
            let next=index+1<c.messages.count ? c.messages[index+1]:nil
            if previous==nil || !Calendar.current.isDate(previous!.date,inSameDayAs:m.date){Text(dayLabel(m.date)).font(.caption2.weight(.medium)).foregroundStyle(.secondary).frame(maxWidth:.infinity).padding(.top,8).padding(.bottom,24)}
            DMBubble(message:m,showsTime:next==nil || next?.isMine != m.isMine || abs(next!.date.timeIntervalSince(m.date))>120,acknowledged:next==nil && m.isMine).padding(.bottom,next?.isMine==m.isMine ? 5:15).id(m.id)
        }
        ForEach(pending){item in VStack(alignment:.trailing,spacing:7){DMBubble(message:item.message,showsTime:false);HStack(spacing:12){if item.failed{Image(systemName:"exclamationmark.circle.fill").foregroundStyle(.red);Button("Yeniden dene"){Task{await store.social.retry(id,message:item)}}.frame(minHeight:44).disabled(sending);Button("Kaldır"){store.social.discard(id,clientID:item.id)}.frame(minWidth:44,minHeight:44)}else{AppProgress();Text("Gönderiliyor").foregroundStyle(.secondary)}}.font(.caption).frame(maxWidth:.infinity,alignment:.trailing)}.padding(.top,8).padding(.bottom,15).id(item.id)}
    }
    private func dayLabel(_ date:Date)->String{if Calendar.current.isDateInToday(date){return "Bugün"};if Calendar.current.isDateInYesterday(date){return "Dün"};return date.formatted(.dateTime.day().month(.wide))}
    private func request(_ c:Conversation)->some View {
        VStack(alignment:.leading,spacing:13){Label(c.isInitiator ? "İsteğin yanıt bekliyor":"Yeni bir sohbet isteği",systemImage:"hand.wave").font(.subheadline.weight(.semibold));Text("Kabul edilene kadar bir tanışma mesajı gönderebilirsin.").font(.caption).foregroundStyle(.secondary)
            if !c.isInitiator{HStack{PrimaryButton(title:"Kabul et"){Task{_=await store.social.action("/conversations/"+id+"/accept",[String:String]())}};Button("Reddet",role:.destructive){Task{_=await store.social.action("/conversations/"+id+"/decline",[String:String]())}}.font(.subheadline).frame(minWidth:64,minHeight:44)}}
        }.padding(18).frame(maxWidth:.infinity,alignment:.leading).background(Theme.soft,in:RoundedRectangle(cornerRadius:22))
    }
    private func callRow(_ call:PeerCall)->some View {
        VStack(alignment:.leading,spacing:12) {
            Label(call.kind=="video" ? "Görüntülü görüşme":"Sesli görüşme",systemImage:call.kind=="video" ? "video":"phone").font(.headline)
            Text("İki cihaz aynı yerel ağda ve uygulama açık olmalı.").font(.caption).foregroundStyle(.secondary)
            HStack {
                if call.status=="accepted" {
                    Button("Görüşmeye katıl"){liveCall=call}
                } else if !call.isCaller {
                    Button("Kabul et") {
                        Task {
                            if await store.social.action("/calls/"+call.id+"/accept",[String:String]()),
                               let accepted=conversation?.calls.first(where:{$0.id==call.id && $0.status=="accepted"}) {
                                liveCall=accepted
                            }
                        }
                    }
                } else {
                    Text("Yanıt bekleniyor…").font(.caption)
                }
                Spacer()
                Button("Bitir",role:.destructive){Task{_=await store.social.action("/calls/"+call.id+"/end",[String:String]())}}
            }.font(.subheadline.weight(.semibold))
        }.padding(18).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:21))
    }

    private var composer:some View {
        VStack(spacing:10){
            if let error=localError ?? store.social.conversationErrors[id] ?? recorder.error{HStack(spacing:10){Image(systemName:"exclamationmark.circle");Text(error).fixedSize(horizontal:false,vertical:true);Spacer(minLength:0);Button{localError=nil;store.social.conversationErrors[id]=nil;recorder.error=nil}label:{Image(systemName:"xmark").frame(width:36,height:36)}.accessibilityLabel("Uyarıyı kapat")}.font(.caption).foregroundStyle(.red)}
            if attachments{attachmentTray.transition(reduced ? .opacity:.move(edge:.bottom).combined(with:.opacity))}
            if recorder.recording{HStack{Circle().fill(.red).frame(width:6,height:6);Text("Kaydediliyor · en fazla 60 saniye").font(.caption);Spacer();Button{voiceDraft=recorder.finish()}label:{Label("Durdur",systemImage:"stop.fill").font(.caption.weight(.semibold)).frame(minHeight:44)}}}
            if voiceDraft != nil{HStack(spacing:12){Image(systemName:"waveform").font(.title2).foregroundStyle(Theme.blue);Text("Ses kaydın hazır").font(.subheadline);Spacer(minLength:0);Button("Sil"){voiceDraft=nil}.font(.caption);Button{sendVoice()}label:{Image(systemName:"arrow.up").font(.headline).foregroundStyle(.white).frame(width:38,height:38).background(Theme.blue,in:Circle())}.accessibilityLabel("Ses kaydını gönder")}.padding(12).background(Theme.soft,in:RoundedRectangle(cornerRadius:19)).disabled(sending || sendingMedia)}
            HStack(alignment:.bottom,spacing:9){
                Button{withAnimation(reduced ? nil:.easeOut(duration:0.2)){attachments.toggle()}}label:{Image(systemName:attachments ? "xmark":"plus").font(.system(size:20,weight:.medium)).foregroundStyle(.secondary).frame(width:44,height:44)}.disabled(conversation?.status != "accepted").accessibilityLabel(attachments ? "Ekleri kapat":"Fotoğraf veya ses ekle").accessibilityIdentifier("dm.attachments")
                HStack(alignment:.bottom,spacing:5){TextField("Mesaj",text:$message,axis:.vertical).textFieldStyle(.plain).font(.body).lineLimit(1...5).focused($typing).padding(.leading,15).padding(.vertical,12).disabled(conversation?.status=="declined" || conversation==nil).accessibilityIdentifier("dm.draft")
                    Button{sendText()}label:{Image(systemName:"arrow.up").font(.system(size:16,weight:.semibold)).foregroundStyle(.white).frame(width:32,height:32).background(canSend && !message.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? Theme.blue:Color(uiColor:.systemGray3),in:Circle()).frame(width:43,height:44)}.disabled(sending || sendingMedia || message.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || !canSend).accessibilityLabel("Mesajı gönder").accessibilityIdentifier("dm.send")
                }.background(Theme.soft,in:RoundedRectangle(cornerRadius:24)).overlay{RoundedRectangle(cornerRadius:24).strokeBorder(Color.primary.opacity(0.065),lineWidth:1)}
            }
            if sendingMedia{AppProgress("Dosya gönderiliyor…").frame(maxWidth:.infinity,alignment:.leading)}
        }.padding(.horizontal,12).padding(.vertical,10).background(.ultraThinMaterial)
    }
    private var attachmentTray:some View{HStack(spacing:10){PhotosPicker(selection:$photo,matching:.images){Label("Fotoğraf",systemImage:"photo").font(.subheadline.weight(.medium)).frame(maxWidth:.infinity,minHeight:44).foregroundStyle(Theme.blue).background(Theme.soft,in:RoundedRectangle(cornerRadius:15))}.disabled(sending || sendingMedia);Button{if recorder.recording{voiceDraft=recorder.finish()}else{Task{await recorder.start()}}}label:{Label(recorder.recording ? "Durdur":"Ses kaydı",systemImage:recorder.recording ? "stop.fill":"waveform").font(.subheadline.weight(.medium)).frame(maxWidth:.infinity,minHeight:44).foregroundStyle(Theme.blue).background(Theme.soft,in:RoundedRectangle(cornerRadius:15))}.disabled(sending || sendingMedia || voiceDraft != nil)}.padding(.bottom,3)}
    private func sendText(){let text=message.trimmingCharacters(in:.whitespacesAndNewlines);guard canSend,!sending,!text.isEmpty else{return};message="";Task{_=await store.social.send(id,text:text)}}
    private func sendVoice(){guard let bytes=voiceDraft else{return};Task{sendingMedia=true;defer{sendingMedia=false};if let mid=await store.social.upload(bytes,kind:"voice"){voiceDraft=nil;attachments=false;_=await store.social.send(id,text:"",kind:"voice",media:mid)}else{localError=store.social.error ?? "Ses kaydı gönderilemedi. Yeniden deneyebilirsin."}}}
    private func invite(_ kind:String){Task{if await store.social.action("/conversations/"+id+"/call",["kind":kind]){waitingCallID=conversation?.calls.first(where:{$0.isCaller && $0.status=="ringing"})?.id}else{localError=store.social.conversationErrors[id] ?? store.social.error}}}
}
struct DMBubble:View {
    let message:DirectMessage
    var showsTime=true
    var acknowledged=false
    var body:some View{HStack(alignment:.bottom,spacing:0){if message.isMine{Spacer(minLength:34)};VStack(alignment:message.isMine ? .trailing:.leading,spacing:5){
        Group{if message.kind=="image",let id=message.mediaID{MediaPhoto(id:id).frame(maxWidth:235).frame(height:190).clipped().clipShape(RoundedRectangle(cornerRadius:20))}
        else if message.kind=="voice",let id=message.mediaID{VoicePlayback(id:id)}
        else{Text(message.text).font(.body).textSelection(.enabled).padding(.horizontal,15).padding(.vertical,11).foregroundStyle(message.isMine ? Color.white:Color.primary).background(message.isMine ? Theme.blue:Theme.soft,in:UnevenRoundedRectangle(topLeadingRadius:20,bottomLeadingRadius:message.isMine ? 20:6,bottomTrailingRadius:message.isMine ? 6:20,topTrailingRadius:20))}}
        if showsTime{Text(message.date.formatted(date:.omitted,time:.shortened)+(acknowledged ? " · Gönderildi":"")).font(.system(size:10,weight:.medium)).foregroundStyle(.secondary).padding(.horizontal,3)}
    }.frame(maxWidth:300,alignment:message.isMine ? .trailing:.leading);if !message.isMine{Spacer(minLength:34)}}.frame(maxWidth:.infinity,alignment:message.isMine ? .trailing:.leading)}
}
struct VoicePlayback:View {
    @Environment(AppStore.self)private var store
    var id:String
    @State private var player:AVAudioPlayer?
    @State private var playing=false
    @State private var loading=false
    @State private var playbackError=false
    @State private var playback:Task<Void,Never>?
    var body:some View{Button{toggle()}label:{HStack(spacing:12){Image(systemName:playing ? "pause.fill":"play.fill").font(.subheadline).frame(width:34,height:34).background(Theme.blue.opacity(0.1),in:Circle());VStack(alignment:.leading,spacing:4){Text(playbackError ? "Yeniden dene":loading ? "Yükleniyor…":"Ses kaydı").font(.subheadline.weight(.medium));Image(systemName:"waveform").font(.title2).foregroundStyle(Theme.blue)}}.padding(13).background(Theme.soft,in:RoundedRectangle(cornerRadius:20))}.disabled(loading).onDisappear{playback?.cancel();player?.stop();playing=false}}
    private func toggle(){playback?.cancel();if playing{player?.stop();playing=false;return};playback=Task{loading=true;defer{loading=false};guard let data=await store.social.media(id),!Task.isCancelled else{playbackError=true;return};do{try AVAudioSession.sharedInstance().setCategory(.playback);try AVAudioSession.sharedInstance().setActive(true);let audio=try AVAudioPlayer(data:data);player=audio;playing=audio.play();playbackError = !playing;loading=false;try await Task.sleep(for:.seconds(audio.duration));if !Task.isCancelled{playing=false}}catch{if !Task.isCancelled{playbackError=true;playing=false}}}}
}
@MainActor final class VoiceRecorder:ObservableObject {
    @Published var recording=false
    @Published var error:String?
    @Published var finishedData:Data?
    private var recorder:AVAudioRecorder?
    private var url:URL?
    private var timer:Task<Void,Never>?
    private var generation=0
    func start() async {generation+=1;let version=generation;let granted=await withCheckedContinuation{(c:CheckedContinuation<Bool,Never>) in AVAudioApplication.requestRecordPermission{c.resume(returning:$0)}};guard version==generation,!Task.isCancelled else{return};guard granted else{error="Ses kaydı için mikrofon izni gerekiyor. Ayarlar’dan izin verebilirsin.";return};do{error=nil;let session=AVAudioSession.sharedInstance();try session.setCategory(.playAndRecord,mode:.default,options:[.defaultToSpeaker]);try session.setActive(true);let u=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".m4a");url=u;recorder=try AVAudioRecorder(url:u,settings:[AVFormatIDKey:kAudioFormatMPEG4AAC,AVSampleRateKey:22050,AVNumberOfChannelsKey:1,AVEncoderBitRateKey:32000]);guard recorder?.record(forDuration:60)==true else{throw APIError(message:"Ses kaydı başlatılamadı. Mikrofonunu kontrol edip yeniden dene.")};recording=true;timer=Task{try? await Task.sleep(for:.seconds(60));if !Task.isCancelled{self.finishedData=self.finish()}}}catch{self.error=error.localizedDescription}}
    func finish()->Data?{timer?.cancel();recorder?.stop();recording=false;guard let url else{return nil};let data=try? Data(contentsOf:url);try? FileManager.default.removeItem(at:url);self.url=nil;recorder=nil;try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation);return data}
    func cancel(){generation+=1;timer?.cancel();recorder?.stop();recording=false;if let url{try? FileManager.default.removeItem(at:url)};url=nil;recorder=nil;try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)}
}
