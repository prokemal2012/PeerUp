
import SwiftUI
import AVFoundation
import MultipeerConnectivity
import CoreImage
import CryptoKit

// Foreground local-network media. Invitations are authorized by the API; transports require
// the participant-only room secret and MCSession encryption. No media is stored on the server.
// Delegate state is immutable after start; transport flags use a lock, audio uses a serial queue, UI publications use the main queue.
final class NearbyCallEngine:NSObject,ObservableObject,@unchecked Sendable,MCSessionDelegate,MCNearbyServiceAdvertiserDelegate,MCNearbyServiceBrowserDelegate,AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published var status="İzinler ve bağlantı hazırlanıyor…"
    @Published var remoteImage:UIImage?
    @Published var connected=false
    @Published var muted=false
    @Published var needsSettings=false
    @Published var cameraEnabled=true
    @Published var cameraAvailable=false
    @Published var cameraFacingFront=true
    @Published var remoteCameraOff=false
    @Published var speaker=false
    @Published var cameraMessage:String?
    @Published var connectedAt:Date?
    var previewSession:AVCaptureSession {capture}
    private var videoEnabled=true
    private var videoCall=false
    private var frontCamera=true
    private var peer:MCPeerID!
    private var session:MCSession!
    private var advertiser:MCNearbyServiceAdvertiser?
    private var browser:MCNearbyServiceBrowser?
    private let capture=AVCaptureSession()
    private let cameraQueue=DispatchQueue(label:"peerup.camera")
    private let audioQueue=DispatchQueue(label:"peerup.audio")
    private let lock=NSLock()
    private var stopped=false
    private var secret=""
    private var room=""
    private var muteState=false
    private var authenticated=Set<MCPeerID>()
    private var challenges:[MCPeerID:String]=[:]
    private var lastFrame=0.0
    private let audio=AVAudioEngine()
    private let player=AVAudioPlayerNode()
    private var tapped=false
    private var queuedAudio=0
    private let wireFormat=AVAudioFormat(standardFormatWithSampleRate:16000,channels:1)!
    private let ci=CIContext(options:[.cacheIntermediates:false])
    @MainActor func start(_ call:PeerCall) async {
        guard session == nil else{return}
        guard let secret=call.secret else{status="Arama henüz kabul edilmedi.";return}
        self.secret=secret;room=call.id;videoCall=call.kind=="video";speaker=videoCall
        let mic=await withCheckedContinuation{(c:CheckedContinuation<Bool,Never>) in AVAudioApplication.requestRecordPermission{c.resume(returning:$0)}}
        guard !Task.isCancelled,!isStopped() else{return}
        guard mic else{needsSettings=true;status="Mikrofon izni gerekli. Ayarlar’dan izin vererek yeniden katıl.";return}
        if videoCall {
            let allowed=await AVCaptureDevice.requestAccess(for:.video)
            if !allowed{needsSettings=true;cameraMessage="Kamera kapalı. Ayarlar’dan izin vererek kameranı açabilirsin.";cameraEnabled=false;lock.withLock{videoEnabled=false}}
        }
        guard !Task.isCancelled,!isStopped() else{return}
        peer=MCPeerID(displayName:UUID().uuidString);session=MCSession(peer:peer,securityIdentity:nil,encryptionPreference:.required);session.delegate=self
        if call.isCaller {browser=MCNearbyServiceBrowser(peer:peer,serviceType:"peerup-call");browser?.delegate=self;browser?.startBrowsingForPeers()}else{advertiser=MCNearbyServiceAdvertiser(peer:peer,discoveryInfo:["room":room,"proof":digest("advertise"+room+peer.displayName)],serviceType:"peerup-call");advertiser?.delegate=self;advertiser?.startAdvertisingPeer()}
        status="Diğer cihaz bekleniyor. İkiniz de bu ekrana katılın."
        do {try prepareAudio();if videoCall && cameraEnabled{cameraQueue.async{self.prepareVideo()}}}catch{status="Ses donanımı açılamadı: "+error.localizedDescription;stop()}
    }
    private func isStopped()->Bool{lock.lock();defer{lock.unlock()};return stopped}
    private func digest(_ text:String)->String{Data(HMAC<SHA256>.authenticationCode(for:Data(text.utf8),using:SymmetricKey(data:Data(secret.utf8)))).base64EncodedString()}
    private func prepareAudio() throws {
        let shared=AVAudioSession.sharedInstance();try shared.setCategory(.playAndRecord,mode:videoCall ? .videoChat:.voiceChat,options:videoCall ? [.defaultToSpeaker,.allowBluetoothHFP]:[.allowBluetoothHFP]);try shared.setActive(true)
        let input=audio.inputNode;try input.setVoiceProcessingEnabled(true)
        let format=input.outputFormat(forBus:0)
        guard format.sampleRate>0,let converter=AVAudioConverter(from:format,to:wireFormat) else{throw APIError(message:"Mikrofon kullanılamıyor.")}
        audio.attach(player);audio.connect(player,to:audio.mainMixerNode,format:wireFormat)
        input.installTap(onBus:0,bufferSize:2048,format:format){[weak self]buffer,_ in
            guard let self else{return};self.lock.lock();let allowed = !self.stopped && !self.muteState;self.lock.unlock();guard allowed,let converted=AVAudioPCMBuffer(pcmFormat:self.wireFormat,frameCapacity:4096) else{return}
            var supplied=false;var error:NSError?
            converter.convert(to:converted,error:&error){_,status in if supplied{status.pointee = .noDataNow;return nil};supplied=true;status.pointee = .haveData;return buffer}
            guard error==nil,converted.frameLength>0,let samples=converted.floatChannelData?[0] else{return}
            var packet=Data([1]);packet.append(Data(bytes:samples,count:Int(converted.frameLength)*4));self.send(packet)
        };tapped=true;try audio.start();player.play()
    }
    private func prepareVideo(){guard !isStopped() else{return};capture.beginConfiguration();capture.sessionPreset = .vga640x480
        guard let camera=AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:.front),let input=try? AVCaptureDeviceInput(device:camera),capture.canAddInput(input) else{capture.commitConfiguration();DispatchQueue.main.async{self.cameraMessage="Bu cihazda kamera bulunamadı. Sesli görüşmeye devam edebilirsin.";self.cameraEnabled=false;self.lock.withLock{self.videoEnabled=false}};return}
        capture.addInput(input);let output=AVCaptureVideoDataOutput();output.alwaysDiscardsLateVideoFrames=true;output.setSampleBufferDelegate(self,queue:cameraQueue);if capture.canAddOutput(output){capture.addOutput(output);if let connection=output.connection(with:.video),connection.isVideoRotationAngleSupported(90){connection.videoRotationAngle=90}};capture.commitConfiguration();capture.startRunning();DispatchQueue.main.async{guard !self.isStopped() else{return};self.cameraAvailable=true}
    }
    func captureOutput(_ output:AVCaptureOutput,didOutput sampleBuffer:CMSampleBuffer,from connection:AVCaptureConnection){let time=ProcessInfo.processInfo.systemUptime;guard lock.withLock({videoEnabled && !stopped}),time-lastFrame>0.066,let buffer=CMSampleBufferGetImageBuffer(sampleBuffer) else{return};lastFrame=time;let image=CIImage(cvPixelBuffer:buffer).transformed(by:CGAffineTransform(scaleX:0.5,y:0.5));guard let cg=ci.createCGImage(image,from:image.extent),let jpeg=UIImage(cgImage:cg).jpegData(compressionQuality:0.4) else{return};var packet=Data([2]);packet.append(jpeg);send(packet)}
    private func send(_ data:Data){lock.lock();let done=stopped;lock.unlock();guard !done,let session,data.count<100000 else{return};lock.lock();let peers=session.connectedPeers.filter{authenticated.contains($0)};lock.unlock();guard !peers.isEmpty else{return};try? session.send(data,toPeers:peers,with:.unreliable)}
    @MainActor func toggleMute(){lock.lock();muteState.toggle();let value=muteState;lock.unlock();muted=value}
    @MainActor func toggleSpeaker(){do{try AVAudioSession.sharedInstance().overrideOutputAudioPort(speaker ? .none:.speaker);speaker.toggle()}catch{status="Ses çıkışı değiştirilemedi. "+error.localizedDescription}}
    @MainActor func toggleCamera(){guard cameraAvailable else{return};cameraEnabled.toggle();lock.withLock{videoEnabled=cameraEnabled};let enabled=cameraEnabled;cameraQueue.async{guard !self.isStopped() else{return};if enabled && !self.capture.isRunning{self.capture.startRunning()}else if !enabled && self.capture.isRunning{self.capture.stopRunning()}};sendCameraState()}
    @MainActor func flipCamera(){guard cameraAvailable,cameraEnabled else{return};cameraQueue.async{
        guard !self.isStopped(),let old=self.capture.inputs.first as? AVCaptureDeviceInput else{return}
        let position:AVCaptureDevice.Position=self.frontCamera ? .back:.front
        guard let device=AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:position),let next=try? AVCaptureDeviceInput(device:device) else{return}
        self.capture.beginConfiguration();self.capture.removeInput(old)
        if self.capture.canAddInput(next){self.capture.addInput(next);self.frontCamera.toggle()}else{self.capture.addInput(old)}
        for output in self.capture.outputs{if let c=output.connection(with:.video),c.isVideoRotationAngleSupported(90){c.videoRotationAngle=90}}
        self.capture.commitConfiguration();let front=self.frontCamera;DispatchQueue.main.async{self.cameraFacingFront=front}
    }}
    private func sendCameraState(){guard videoCall else{return};let on=lock.withLock{videoEnabled};guard let session else{return};let peers=lock.withLock{session.connectedPeers.filter{authenticated.contains($0)}};guard !peers.isEmpty else{return};try? session.send(Data([3,on ? 1:0]),toPeers:peers,with:.reliable)}
    func stop(){lock.lock();if stopped{lock.unlock();return};stopped=true;lock.unlock();browser?.stopBrowsingForPeers();advertiser?.stopAdvertisingPeer();session?.disconnect();if tapped{audio.inputNode.removeTap(onBus:0);tapped=false};player.stop();audio.stop();cameraQueue.async{if self.capture.isRunning{self.capture.stopRunning()}};try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)}
    func advertiser(_ advertiser:MCNearbyServiceAdvertiser,didReceiveInvitationFromPeer peerID:MCPeerID,withContext context:Data?,invitationHandler:@escaping(Bool,MCSession?)->Void){let valid=context==Data(digest("invite"+room+peerID.displayName).utf8) && session.connectedPeers.isEmpty;invitationHandler(valid,valid ? session:nil)}
    func advertiser(_ advertiser:MCNearbyServiceAdvertiser,didNotStartAdvertisingPeer error:Error){DispatchQueue.main.async{self.status="Yerel ağ keşfi açılamadı. Ağ iznini ve Wi‑Fi bağlantını kontrol et."}}
    func browser(_ browser:MCNearbyServiceBrowser,foundPeer peerID:MCPeerID,withDiscoveryInfo info:[String:String]?){if info?["room"]==room && info?["proof"]==digest("advertise"+room+peerID.displayName) && session.connectedPeers.isEmpty{browser.invitePeer(peerID,to:session,withContext:Data(digest("invite"+room+peer.displayName).utf8),timeout:20)}}
    func browser(_ browser:MCNearbyServiceBrowser,lostPeer peerID:MCPeerID){}
    func browser(_ browser:MCNearbyServiceBrowser,didNotStartBrowsingForPeers error:Error){DispatchQueue.main.async{self.status="Yerel ağ keşfi açılamadı. Ayarlar’daki yerel ağ iznini kontrol et."}}
    func session(_ session:MCSession,peer peerID:MCPeerID,didChange state:MCSessionState){if state == .connected{let nonce=UUID().uuidString;lock.lock();challenges[peerID]=nonce;lock.unlock();authPacket(["kind":"challenge","nonce":nonce],to:peerID)}else if state == .notConnected{lock.lock();authenticated.remove(peerID);challenges.removeValue(forKey:peerID);lock.unlock()};DispatchQueue.main.async{guard !self.isStopped() else{return};self.connected=false;self.connectedAt=nil;self.status=state == .connected ? "Katılımcı doğrulanıyor…":state == .connecting ? "Bağlanıyor…":"Bağlantı kesildi veya diğer cihaz bekleniyor."}}
    private func authPacket(_ value:[String:String],to peer:MCPeerID){guard let body=try? JSONSerialization.data(withJSONObject:value) else{return};var packet=Data([0]);packet.append(body);try? session.send(packet,toPeers:[peer],with:.reliable)}
    private func authenticate(_ data:Data,peer:MCPeerID){guard data.count<512,let value=try? JSONSerialization.jsonObject(with:data) as? [String:String] else{return};let key=SymmetricKey(data:Data(secret.utf8));if value["kind"]=="challenge",let nonce=value["nonce"],nonce.count==36{let tag=Data(HMAC<SHA256>.authenticationCode(for:Data((room+nonce).utf8),using:key)).base64EncodedString();authPacket(["kind":"proof","tag":tag],to:peer)}else if value["kind"]=="proof",let tag=value["tag"],let bytes=Data(base64Encoded:tag){lock.lock();let nonce=challenges[peer];lock.unlock();if let nonce,HMAC<SHA256>.isValidAuthenticationCode(bytes,authenticating:Data((room+nonce).utf8),using:key){lock.lock();authenticated.insert(peer);challenges.removeValue(forKey:peer);lock.unlock();self.sendCameraState();DispatchQueue.main.async{guard !self.isStopped() else{return};self.connected=true;self.connectedAt=Date();self.status="Bağlandı"}}}}

    func session(_ session:MCSession,didReceive data:Data,fromPeer peerID:MCPeerID){guard data.count>1 else{return};let payload=Data(data.dropFirst());if data.first==0{authenticate(payload,peer:peerID);return};lock.lock();let valid=authenticated.contains(peerID);lock.unlock();guard valid else{return};if data.first==3 && payload.count==1{DispatchQueue.main.async{self.remoteCameraOff=payload.first==0;if self.remoteCameraOff{self.remoteImage=nil}}}else if data.first==2{guard let image=MediaTools.thumbnail(payload) else{return};DispatchQueue.main.async{guard !self.isStopped(),!self.remoteCameraOff else{return};self.remoteImage=image}}else if data.first==1 && payload.count%4==0 && payload.count<=16384{audioQueue.async{guard self.audio.isRunning,self.queuedAudio<8,let buffer=AVAudioPCMBuffer(pcmFormat:self.wireFormat,frameCapacity:AVAudioFrameCount(payload.count/4)),let samples=buffer.floatChannelData?[0] else{return};buffer.frameLength=AVAudioFrameCount(payload.count/4);payload.copyBytes(to:UnsafeMutableRawBufferPointer(start:samples,count:payload.count));self.queuedAudio+=1;self.player.scheduleBuffer(buffer){[weak engine=self] in guard let engine else{return};engine.audioQueue.async{[weak engine] in guard let engine else{return};engine.queuedAudio=max(0,engine.queuedAudio-1)}}}}}
    func session(_ session:MCSession,didReceive stream:InputStream,withName streamName:String,fromPeer peerID:MCPeerID){}
    func session(_ session:MCSession,didStartReceivingResourceWithName resourceName:String,fromPeer peerID:MCPeerID,with progress:Progress){}
    func session(_ session:MCSession,didFinishReceivingResourceWithName resourceName:String,fromPeer peerID:MCPeerID,at localURL:URL?,withError error:Error?){}
}
// Preview uses AVCaptureVideoPreviewLayer; video never has to pass through SwiftUI as local JPEG frames.
struct CallCameraPreview:UIViewRepresentable {
    let session:AVCaptureSession
    final class Surface:UIView {override class var layerClass:AnyClass{AVCaptureVideoPreviewLayer.self};var preview:AVCaptureVideoPreviewLayer{layer as! AVCaptureVideoPreviewLayer}}
    func makeUIView(context:Context)->Surface{let v=Surface();v.preview.session=session;v.preview.videoGravity = .resizeAspectFill;return v}
    func updateUIView(_ view:Surface,context:Context){if let c=view.preview.connection{if c.isVideoRotationAngleSupported(90){c.videoRotationAngle=90};if c.isVideoMirroringSupported{c.automaticallyAdjustsVideoMirroring=true}}}
}
struct LiveCallView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    @Environment(\.scenePhase)private var scenePhase
    let call:PeerCall
    let peerName:String
    @StateObject private var engine=NearbyCallEngine()
    @State private var ended=false
    private var video:Bool{call.kind=="video"}
    var body:some View {
        ZStack {
            Color(red:0.045,green:0.045,blue:0.05).ignoresSafeArea()
            if video {videoSurface}
            VStack(spacing:0){header;if video{HStack{Spacer();selfPreview}.padding(.horizontal,22).padding(.top,20)};Spacer();if !video{voiceIdentity;Spacer()};controls}.padding(.top,8).padding(.bottom,18)
        }.foregroundStyle(.white).preferredColorScheme(.dark)
        .task{if !store.isScreenshotPreview{await engine.start(call)}}
        .task{guard !store.isScreenshotPreview else{return};while !Task.isCancelled && !ended{await store.social.conversation(call.conversationID);if let current=store.social.conversations.first(where:{$0.id==call.conversationID})?.calls.first(where:{$0.id==call.id}),current.status != "accepted"{finish(notify:false);break};do{try await Task.sleep(for:.seconds(3))}catch{break}}}
        .onChange(of:scenePhase){_,value in if value == .background{finish()}}
        .onDisappear{engine.stop()}
    }
    private var header:some View{VStack(spacing:8){HStack{Image(systemName:video ? "video.fill":"phone.fill").foregroundStyle(.white.opacity(0.7));Text(video ? "PeerUp Video":"PeerUp Sesli").font(.subheadline.weight(.semibold));Spacer();Image(systemName:"lock.shield.fill").foregroundStyle(.white.opacity(0.6))}.padding(.horizontal,24);if video{Text(peerName).font(.title2.weight(.semibold));duration};if engine.needsSettings{Button("İzinler için Ayarlar’ı aç"){if let url=URL(string:UIApplication.openSettingsURLString){UIApplication.shared.open(url)}}.font(.caption.weight(.semibold)).padding(10).background(.white.opacity(0.1),in:Capsule())}}.padding(.vertical,16).background(video ? Color.black.opacity(0.3):Color.clear)}
    @ViewBuilder private var videoSurface:some View{if let image=engine.remoteImage,!engine.remoteCameraOff{GeometryReader{g in Image(uiImage:image).resizable().scaledToFill().frame(width:g.size.width,height:g.size.height).clipped()}.ignoresSafeArea()}else{VStack(spacing:18){Circle().fill(.white.opacity(0.08)).frame(width:128,height:128).overlay(Text(initials).font(.system(size:46,weight:.medium,design:.rounded)));Text(engine.remoteCameraOff ? "Karşı tarafın kamerası kapalı":"Görüntü bekleniyor…").font(.subheadline).foregroundStyle(.white.opacity(0.65))}.frame(maxWidth:.infinity,maxHeight:.infinity)}}
    private var selfPreview:some View{ZStack{Color.black.opacity(0.7);if engine.cameraAvailable && engine.cameraEnabled{CallCameraPreview(session:engine.previewSession)}else{VStack(spacing:8){Image(systemName:"video.slash.fill").font(.title2);Text(store.isScreenshotPreview ? "Kamera önizlemesi":engine.cameraMessage ?? "Kamera kapalı").font(.caption2).multilineTextAlignment(.center)}}}.frame(width:112,height:158).clipShape(RoundedRectangle(cornerRadius:22)).overlay(RoundedRectangle(cornerRadius:22).stroke(.white.opacity(0.3))).overlay(alignment:.bottomLeading){if engine.cameraEnabled && engine.cameraAvailable{Text(engine.cameraFacingFront ? "Sen":"Arka kamera").font(.caption2.bold()).padding(8).shadow(radius:3)}}.shadow(color:.black.opacity(0.2),radius:15,y:5).accessibilityLabel("Kendi kamera önizlemen")}
    private var voiceIdentity:some View{VStack(spacing:20){ZStack{Circle().stroke(.white.opacity(0.06),lineWidth:1).frame(width:190,height:190);Circle().fill(.white.opacity(0.08)).frame(width:148,height:148);Text(initials).font(.system(size:54,weight:.semibold,design:.rounded))};Text(peerName).font(.system(.largeTitle,design:.rounded,weight:.semibold));duration;Text(engine.connected ? "Birlikte öğrenmek için buradasınız.":"İkiniz de görüşmeye katıldığınızda bağlanır.").font(.subheadline).foregroundStyle(.white.opacity(0.55)).multilineTextAlignment(.center)}}
    private var initials:String{peerName.split(separator:" ").prefix(2).compactMap(\.first).map(String.init).joined()}
    @ViewBuilder private var duration:some View{if let began=engine.connectedAt{TimelineView(.periodic(from:.now,by:1)){context in let seconds=max(0,Int(context.date.timeIntervalSince(began)));Text(String(format:"%02d:%02d",seconds/60,seconds%60)).font(.subheadline.monospacedDigit()).foregroundStyle(.white.opacity(0.7))}}else{Text(store.isScreenshotPreview ? "Bağlantı önizlemesi":engine.status).font(.caption).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center).padding(.horizontal,24)}}
    private var controls:some View{VStack(spacing:18){HStack(alignment:.top,spacing:24){control(engine.muted ? "mic.slash.fill":"mic.fill",title:engine.muted ? "Sesi aç":"Sessiz",active:engine.muted){engine.toggleMute()};if video{control(engine.cameraEnabled ? "video.fill":"video.slash.fill",title:"Kamera",active:!engine.cameraEnabled,disabled:!engine.cameraAvailable){engine.toggleCamera()};control("arrow.triangle.2.circlepath.camera",title:"Çevir",disabled:!engine.cameraAvailable || !engine.cameraEnabled){engine.flipCamera()}}else{control(engine.speaker ? "speaker.wave.3.fill":"speaker.fill",title:"Hoparlör",active:engine.speaker){engine.toggleSpeaker()}};control("phone.down.fill",title:"Bitir",destructive:true){finish()}};Text("Şifreli yerel görüşme · aynı Wi‑Fi ağı").font(.caption2).foregroundStyle(.white.opacity(0.45))}.padding(.horizontal,18).padding(.vertical,20).frame(maxWidth:.infinity).background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:32)).padding(.horizontal,16)}
    private func control(_ icon:String,title:String,active:Bool=false,destructive:Bool=false,disabled:Bool=false,action:@escaping()->Void)->some View{Button(action:action){VStack(spacing:9){Image(systemName:icon).font(.system(size:22,weight:.medium)).frame(width:58,height:58).foregroundStyle(active && !destructive ? .black:.white).background(destructive ? Color.red:active ? .white:.white.opacity(0.13),in:Circle());Text(title).font(.caption2.weight(.medium)).foregroundStyle(.white.opacity(0.8))}}.buttonStyle(PressButtonStyle()).disabled(disabled).opacity(disabled ? 0.4:1).accessibilityLabel(title)}
    private func finish(notify:Bool=true){guard !ended else{return};ended=true;engine.stop();if notify{Task{_=await store.social.action("/calls/"+call.id+"/end",[String:String]())}};dismiss()}
}
