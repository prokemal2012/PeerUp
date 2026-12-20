import SwiftUI
import CryptoKit

// Versioned, account-scoped permission. General terms acceptance is deliberately
// separate: declining AI sharing never prevents tutoring, messaging or booking.
enum AIPrivacy {
    static let version = "2026-10-17-v1"
    static let disclosure = "Ders hedeflerin, seçtiğin öğrenme tercihleri, AI için yazdığın notlar, sorular, cevaplar ve öğretim örneğin; içerik hazırlamak ve geri bildirim vermek için OpenRouter’a ve seçilen modeli çalıştıran sağlayıcıya gönderilir. Kullanılan model NVIDIA Nemotron’dur."
    static let excluded = "Profil adın, yaşın, e-postan, fotoğrafların ve kişiden kişiye mesajların otomatik olarak gönderilmez. Yazdığın metne kişisel veya hassas bilgi ekleme."
    static let choice = "AI isteğe bağlıdır. İzin vermeden eğitmen bulabilir, rezervasyon yapabilir ve arkadaşlarınla çalışabilirsin. İznini Gizlilik ve güvenlik bölümünden geri alabilirsin. Geri almak, daha önce gönderilmiş içeriği sağlayıcılardan otomatik olarak silmez."
    @MainActor static func scope(_ store:AppStore)->String { (ClerkBridge.issuer ?? "preview")+"|"+store.data.userID }
    static func key(_ scope:String)->String {"peerup.ai-permission."+SHA256.hash(data:Data(scope.utf8)).map{String(format:"%02x",$0)}.joined()}
    static func allowed(_ scope:String,defaults:UserDefaults = .standard)->Bool {defaults.string(forKey:key(scope)) == version}
    static func set(_ allowed:Bool,scope:String,defaults:UserDefaults = .standard) {
        if allowed {defaults.set(version,forKey:key(scope));defaults.set(Date().timeIntervalSince1970,forKey:key(scope)+".date")}
        else {defaults.removeObject(forKey:key(scope));defaults.removeObject(forKey:key(scope)+".date")}
    }
}

@MainActor @Observable final class AIPermissionGate {
    var presented=false
    private var continuation:CheckedContinuation<Bool,Never>?
    private var pendingScope:String?
    func request(for store:AppStore) async ->Bool {
        guard !Task.isCancelled else{return false}
        let scope=AIPrivacy.scope(store)
        if AIPrivacy.allowed(scope){return true}
        guard continuation==nil else{return false}
        let granted=await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                self.continuation=continuation;pendingScope=scope;presented=true
                if Task.isCancelled{finish(false,store:store)}
            }
        } onCancel:{Task{@MainActor in self.finish(false,store:store)}}
        return granted && !Task.isCancelled && AIPrivacy.scope(store)==scope && AIPrivacy.allowed(scope)
    }
    func finish(_ granted:Bool,store:AppStore) {
        let scope=pendingScope
        let accepted=granted && scope==AIPrivacy.scope(store)
        if accepted,let scope{AIPrivacy.set(true,scope:scope)}
        presented=false;pendingScope=nil
        let waiting=continuation;continuation=nil;waiting?.resume(returning:accepted)
    }
    #if DEBUG
    func preview(){presented=true}
    #endif
}

private struct AIPermissionModifier:ViewModifier {
    @Environment(AppStore.self)private var store
    @Bindable var gate:AIPermissionGate
    func body(content:Content)->some View {
        content.sheet(isPresented:Binding(get:{gate.presented},set:{if !$0{gate.finish(false,store:store)}}),onDismiss:{gate.finish(false,store:store)}) {
            AIPermissionView {gate.finish($0,store:store)}
        }
        .onChange(of:store.data.userID){_,_ in gate.finish(false,store:store)}
        .onDisappear{gate.finish(false,store:store)}
    }
}
extension View {func aiPermissionPrompt(_ gate:AIPermissionGate)->some View {modifier(AIPermissionModifier(gate:gate))}}

struct AIDisclosureNote:View {
    var body:some View {Label("AI ile hazırlanır. Paylaşım tercihini ilk kullanımda seçersin; daha sonra Gizlilik’ten değiştirebilirsin.",systemImage:"lock.shield").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
}

struct AIPermissionView:View {
    var decide:(Bool)->Void
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:24) {
                    HStack {Image(systemName:"hand.raised.fill").font(.system(size:30,weight:.medium)).foregroundStyle(Theme.blue).frame(width:68,height:68).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:22));Spacer();PipImage(size:86,pose:.thinking)}
                    VStack(alignment:.leading,spacing:10){Text("Paylaşım senin\nkontrolünde.").font(.largeTitle.bold()).tracking(-0.7);Text("Pip ile AI özelliklerini kullanmadan önce").font(.subheadline).foregroundStyle(.secondary)}
                    detail("Neler paylaşılır?",text:"Öğrenme hedefin, AI’ye yazdığın notlar, sorular, yanıtlar ve öğretim örnekleri; içerik üretmek için OpenRouter ve NVIDIA model sağlayıcısına gönderilir.",icon:"text.bubble")
                    detail("Neler paylaşılmaz?",text:"Profil adın, yaşın, e-postan, fotoğrafların ve kişiden kişiye mesajların otomatik gönderilmez. Metnine kişisel bilgi ekleme.",icon:"person.crop.circle.badge.checkmark")
                    detail("Her zaman seçebilirsin",text:"AI isteğe bağlıdır. İznini Gizlilik ve güvenlik’ten geri alabilirsin. Eğitmen ve rezervasyon özelliklerini izin vermeden de kullanabilirsin.",icon:"slider.horizontal.3")
                    Text("AI yanıtları yanlış olabilir. Sağlayıcıların saklama ve veri işleme kuralları kendi politikalarında açıklanır.").font(.caption).foregroundStyle(.secondary)
                    VStack(alignment:.leading,spacing:12){Link("OpenRouter gizlilik",destination:URL(string:"https://openrouter.ai/privacy")!);Link("Sağlayıcı politikaları",destination:URL(string:"https://openrouter.ai/docs/guides/privacy/provider-logging")!)}.font(.caption).frame(minHeight:44)
                    Text("İznini yalnızca bu hesap için bu cihazda hatırlarız.").font(.caption).foregroundStyle(.secondary).layoutAuditID("last.ai-permission")
                }.padding(24)
            }.background(Theme.canvas)
            .safeAreaInset(edge:.bottom,spacing:0){BottomActionBar{
                PrimaryButton(title:"İzin ver ve devam et",icon:"arrow.right"){decide(true)}.accessibilityIdentifier("ai.allow").layoutAuditID("action.ai-permission")
                Button("Şimdi değil"){decide(false)}.font(.subheadline.weight(.semibold)).frame(maxWidth:.infinity,minHeight:44).accessibilityIdentifier("ai.decline")
            }}
            .toolbar{ToolbarItem(placement:.topBarTrailing){Button{decide(false)}label:{Image(systemName:"xmark").font(.subheadline.weight(.semibold)).frame(width:44,height:44)}.accessibilityLabel("Paylaşmadan kapat")}}
            .navigationTitle("AI ve gizliliğin").navigationBarTitleDisplayMode(.inline)
            #if DEBUG
            .modifier(LayoutAuditProbe())
            #endif
        }.presentationDragIndicator(.visible)
    }
    private func detail(_ title:String,text:String,icon:String)->some View {HStack(alignment:.top,spacing:13){Image(systemName:icon).font(.body.weight(.medium)).foregroundStyle(Theme.blue).frame(width:24);VStack(alignment:.leading,spacing:7){Text(title).font(.headline);Text(text).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}}.padding(18).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:22))}
}
