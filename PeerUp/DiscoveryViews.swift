import SwiftUI

struct DiscoveryPreferences:Hashable {
    var subject="Tümü"
    var day="Tümü"
    var format="Tümü"
}
enum TutorRanking {
    static func score(_ peer:Peer,profile:StudentProfile,preferences:DiscoveryPreferences)->Int {
        var score=0
        if peer.subjects.contains(where:profile.needs.contains){score+=4}
        if peer.days.contains(where:profile.days.contains){score+=3}
        if peer.format==profile.format || peer.format=="Her ikisi de"{score+=2}
        if peer.grade==profile.grade{score+=1}
        if preferences.subject != "Tümü" && peer.subjects.contains(preferences.subject){score+=5}
        return score
    }
    static func reasons(_ peer:Peer,profile:StudentProfile)->[String] {
        var result:[String]=[]
        if let subject=peer.subjects.first(where:profile.needs.contains){result.append(subject+" desteği")}
        if let day=peer.days.first(where:profile.days.contains){result.append(day+" ortak gün")}
        if peer.grade==profile.grade{result.append("Aynı sınıf düzeyi")}
        return result
    }
    static func matches(_ peer:Peer,search:String,preferences:DiscoveryPreferences)->Bool {
        (preferences.subject=="Tümü" || peer.subjects.contains(preferences.subject)) &&
        (preferences.day=="Tümü" || peer.days.contains(preferences.day)) &&
        (preferences.format=="Tümü" || peer.format==preferences.format || peer.format=="Her ikisi de") &&
        (search.isEmpty || (peer.name+" "+peer.topic+" "+peer.subjects.joined(separator:" ")).localizedCaseInsensitiveContains(search))
    }
}
struct TutorCard:View {
    @Environment(AppStore.self)private var store
    let peer:Peer
    var featured=false
    var body:some View {
        VStack(alignment:.leading,spacing:16){
            HStack(alignment:.top,spacing:14){
                MemberPhoto(id:peer.avatarID,name:peer.name,size:56,circle:true)
                VStack(alignment:.leading,spacing:5){
                    Text(peer.name).font(.headline)
                    Text(peer.subjects.prefix(3).joined(separator:" · ")).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    if let rating=peer.rating{HStack(spacing:4){Image(systemName:"star.fill").font(.caption2);Text(rating.formatted()+" (\(peer.ratingCount ?? 0))").font(.caption)}.foregroundStyle(.secondary)}
                }
                Spacer(minLength:0)
                Button{store.toggleSavedTutor(peer.id)}label:{Image(systemName:store.savedTutorIDs.contains(peer.id) ? "bookmark.fill":"bookmark").font(.system(size:20)).frame(width:44,height:44).foregroundStyle(store.savedTutorIDs.contains(peer.id) ? Theme.blue:Color.secondary)}.buttonStyle(PressButtonStyle()).accessibilityLabel(store.savedTutorIDs.contains(peer.id) ? "Kaydedilenlerden kaldır":"Eğitmeni kaydet")
            }
            Text(peer.topic).font(.title3.weight(.semibold)).fixedSize(horizontal:false,vertical:true)
            let reasons=TutorRanking.reasons(peer,profile:store.data.profile)
            if featured,!reasons.isEmpty{Label(reasons.prefix(2).joined(separator:" · "),systemImage:"checkmark.circle").font(.caption).foregroundStyle(Theme.blue)}
            VStack(alignment:.leading,spacing:8){
                Label(peer.days.joined(separator:" · ")+" · "+peer.time,systemImage:"calendar")
                Label(peer.format+" · "+peer.reviewLabel,systemImage:peer.format=="Okulda" ? "building.2":"video")
            }.font(.caption).foregroundStyle(.secondary)
            NavigationLink(value:Route.peer(peer)){
                HStack{Text("Profili gör");Spacer();Image(systemName:"arrow.right")}.font(.subheadline.weight(.semibold)).padding(.horizontal,16).frame(minHeight:48).foregroundStyle(.primary).background(Theme.canvas,in:RoundedRectangle(cornerRadius:12))
            }.buttonStyle(PressButtonStyle())
        }.padding(20).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:20)).overlay(RoundedRectangle(cornerRadius:20).strokeBorder(Color.primary.opacity(0.06)))
        .sensoryFeedback(.selection,trigger:store.savedTutorIDs.contains(peer.id))
    }
}

struct FinderView:View {
    @Environment(AppStore.self)private var store
    @State private var preferences=DiscoveryPreferences()
    @State private var showResults=false
    var body:some View {
        ScrollView{VStack(alignment:.leading,spacing:24){
            LearningIllustration(compact:true).frame(height:180)
            Text("Kiminle öğrenmek istersin?").font(.largeTitle.weight(.bold)).tracking(-0.8)
            Text("Dersini ve zamanını seç. Ortak dersleriniz, günleriniz ve sınıf düzeyiniz üzerinden birlikte keşfedelim.").font(.subheadline).foregroundStyle(.secondary)
            DiscoveryFilters(preferences:$preferences)
            Label("Önerilerin neden sana uygun olduğunu her profilde görebilirsin.",systemImage:"checkmark.shield").font(.caption).foregroundStyle(.secondary)
        }.padding(24)}.background(Theme.canvas).navigationTitle("Eğitmenini keşfet").navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge:.bottom){BottomActionBar{PrimaryButton(title:"Eğitmenleri göster"){showResults=true}.layoutAuditID("action.finder")}}
            .navigationDestination(isPresented:$showResults){MatchesView(preferences:preferences)}
            .onAppear{preferences.subject=store.data.profile.needs.first ?? "Tümü"}
    }
}
struct DiscoveryFilters:View {
    @Binding var preferences:DiscoveryPreferences
    var body:some View {VStack(alignment:.leading,spacing:20){Text("Hangi ders?").font(.headline);SubjectChips(values:["Tümü"]+allSubjects,selection:$preferences.subject);Text("Hangi gün?").font(.headline);SubjectChips(values:["Tümü"]+weekDays,selection:$preferences.day);Text("Nasıl çalışalım?").font(.headline);AppChoiceField("Öğrenme biçimi",selection:$preferences.format,options:["Tümü","Çevrim içi","Okulda"],segments:true)}.padding(20).background(.white,in:RoundedRectangle(cornerRadius:26))}
}
struct SavedTutorsView:View {
    @Environment(AppStore.self)private var store

    private var saved: [Peer] {
        store.tutors.filter { store.savedTutorIDs.contains($0.id) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                if !saved.isEmpty {
                    ForEach(saved) { TutorCard(peer: $0) }
                } else if !store.savedTutorIDs.isEmpty, store.isLoadingTutors {
                    DiscoveryLoadingView()
                } else if !store.savedTutorIDs.isEmpty, let error = store.tutorError {
                    StatePanel(kind: .error, title: "Kaydedilenler yüklenemedi.", message: error, actionTitle: "Tekrar dene") {
                        Task { await store.loadTutors(force: true) }
                    }
                } else {
                    emptyState
                }
            }
            .frame(maxWidth: 540)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.canvas)
        .navigationTitle("Kaydedilenler")
        .navigationBarTitleDisplayMode(.inline)
        .task { await store.loadTutors() }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            PipImage(size: 124, pose: .hello)
                .frame(width: 156, height: 156)
                .background(Theme.accentSurface, in: Circle())
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "bookmark.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.blue)
                        .frame(width: 40, height: 40)
                        .background(.white, in: Circle())
                        .overlay(Circle().strokeBorder(Theme.blue.opacity(0.15)))
                        .padding(4)
                }
                .accessibilityHidden(true)

            VStack(spacing: 10) {
                Text("Henüz eğitmen kaydetmedin.")
                    .font(.title2.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Text("Bir eğitmenin yanındaki yer imi simgesine dokun. Kaydettiklerini burada bulabilirsin.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            NavigationLink(value: Route.matches) {
                Label("Eğitmenleri keşfet", systemImage: "arrow.right")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(Theme.blue)
                    .background(Theme.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(PressButtonStyle())
            .layoutAuditID("last.saved-tutors")
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(.white, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color.primary.opacity(0.06)))
    }
}
struct HowItWorksView:View {
    var body:some View {ScrollView{VStack(alignment:.leading,spacing:22){Text("İlk buluşmaya\nüç küçük adım.").font(.largeTitle.weight(.bold));ForEach(Array([("person.2","Birini keşfet","Ders, ortak gün ve öğrenme biçimine göre bir eğitmen seç."),("paperplane","İstek gönder","Uygun zamanı ve konuyu belirt. Rezervasyon henüz onaylanmış değildir."),("checkmark.seal","Birlikte başla","Eğitmen kabul ettiğinde Oturumlar’a eklenir. Mesajlarda ayrıntıları konuşun.")].enumerated()),id:\.offset){i,item in HStack(alignment:.top,spacing:16){Image(systemName:item.0).font(.title2).frame(width:48,height:48).background([Theme.blue,Theme.amber,Theme.sage][i],in:Circle());VStack(alignment:.leading,spacing:8){Text(item.1).font(.headline);Text(item.2).font(.subheadline).foregroundStyle(.secondary)}}.padding(20).background(.white,in:RoundedRectangle(cornerRadius:26))};Label("Güvende kal: özel kişisel bilgilerini paylaşma, okul buluşmalarını onaylı alanlarda yap.",systemImage:"lock.shield").font(.subheadline).foregroundStyle(.secondary)}.padding(22)}.background(Theme.canvas).navigationTitle("Nasıl çalışır?").navigationBarTitleDisplayMode(.inline)}
}
enum PanelKind {case loading,pending,error,empty,success}
struct StatePanel:View {
    let kind:PanelKind
    let title:String
    let message:String
    var artwork:EmptyArtwork?=nil
    var mascot:PipPose?=nil
    var actionTitle:String?=nil
    var action:(()->Void)?=nil
    private var pose:PipPose{switch kind{case .success:return .celebrate;case .error:return .thinking;case .pending:return .study;case .empty:return .sleepy;case .loading:return .laptop}}
    var body:some View{Group{
        if kind == .loading{VStack(alignment:.leading,spacing:18){AppProgress(title);Text(message).font(.subheadline).foregroundStyle(.secondary);SkeletonBlock(height:14);SkeletonBlock(width:155,height:14)}.padding(24).frame(maxWidth:.infinity,alignment:.leading).background(Theme.soft,in:RoundedRectangle(cornerRadius:24)).modifier(SkeletonPulse())}
        else{VStack(spacing:18){
            if let mascot{PipImage(size:136,pose:mascot)}else if let image=VisualAssetCache.image((artwork ?? (kind == .error ? .connection:kind == .success ? .dailyGoal:.lessons)).asset),kind != .pending{Image(uiImage:image).resizable().interpolation(.high).scaledToFit().frame(width:160,height:100).blendMode(.multiply).accessibilityHidden(true)}else{PipImage(size:112,pose:pose)}
            Text(title).font(.title2.weight(.bold)).multilineTextAlignment(.center);Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center);if let actionTitle,let action{Button(actionTitle,action:action).font(.headline).frame(minHeight:44)}}.padding(28).frame(maxWidth:.infinity).background(.white,in:RoundedRectangle(cornerRadius:28))}
    }}
}
struct DiscoveryLoadingView:View {
    var body:some View{VStack(alignment:.leading,spacing:18){AppProgress("Öğrenme arkadaşların hazırlanıyor…")
        ForEach(0..<2){_ in VStack(alignment:.leading,spacing:17){HStack(spacing:13){SkeletonBlock(width:52,height:52,radius:17);VStack(alignment:.leading,spacing:10){SkeletonBlock(width:130,height:16);SkeletonBlock(width:100,height:11)};Spacer(minLength:0)};SkeletonBlock(height:20);SkeletonBlock(width:190,height:14);HStack{SkeletonBlock(width:85,height:27,radius:13);SkeletonBlock(width:74,height:27,radius:13)};SkeletonBlock(height:45,radius:15)}.padding(21).background(Theme.soft,in:RoundedRectangle(cornerRadius:25))}
    }.modifier(SkeletonPulse()).accessibilityElement(children:.ignore).accessibilityLabel("Eğitmen profilleri yükleniyor")}
}

struct RequestSentView:View {
    @Environment(\.peerReduceMotion)private var reduceMotion
    var name:String
    var subject:String
    var date:Date
    var duration:Int
    var done:()->Void
    @State private var appeared=false
    var body:some View {ScrollView{VStack(spacing:24){ZStack{Circle().fill(Theme.sage.opacity(0.5)).frame(width:136,height:136);Circle().stroke(Theme.sage,lineWidth:2).frame(width:160,height:160);Image(systemName:"checkmark").font(.system(size:55,weight:.bold)).scaleEffect(appeared || reduceMotion ? 1:0.5).opacity(appeared || reduceMotion ? 1:0)}.padding(.top,35);Text("İsteğin gönderildi!").font(.largeTitle.weight(.bold)).multilineTextAlignment(.center);Text(name+" yanıt verdiğinde rezervasyon durumunu Oturumlar’da görebilirsin.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center);OutlinePanel{VStack(alignment:.leading,spacing:14){Label(subject,systemImage:"book.closed").font(.headline);Label(date.formatted(date:.abbreviated,time:.shortened),systemImage:"calendar");Label("\(duration) dakika",systemImage:"clock");Text("Yanıt bekleniyor · Henüz onaylanmadı").font(.caption.weight(.semibold)).padding(10).background(Theme.amber.opacity(0.3),in:Capsule())}};HStack(alignment:.top,spacing:12){Image(systemName:"bell");Text("Bu sürümde bildirimler uygulama içinde görünür. Oturumlar bölümünü yenileyerek yanıtı kontrol et.").font(.caption).foregroundStyle(.secondary)};PrimaryButton(title:"Harika, devam et",action:done)}.padding(24)}.background(Theme.canvas).navigationTitle("İstek gönderildi").navigationBarTitleDisplayMode(.inline).onAppear{withAnimation(reduceMotion ? nil:.spring(duration:0.4,bounce:0.25)){appeared=true}}.sensoryFeedback(.success,trigger:appeared)}
}

struct StudyGuideView:View {
    var body:some View {ScrollView{VStack(alignment:.leading,spacing:22){LearningIllustration(compact:true).frame(height:150);Text("İyi bir oturum,\nküçük bir hazırlıkla başlar.").font(.largeTitle.weight(.bold));ForEach(Array([("scope","Tek bir hedef seç","Bugün hangi soruya cevap bulmak istiyorsun? Bir cümleyle yaz."),("questionmark.bubble","Takıldığın yeri getir","Çözmeye çalıştığın örneği ve zorlandığın adımı paylaş."),("bubble.left.and.bubble.right","Kendi kelimelerinle anlat","Bir örneği çözdükten sonra nasıl düşündüğünü arkadaşına anlat."),("flag.checkered","Sonraki adımı belirle","Oturumun sonunda tek başına deneyeceğin küçük bir alıştırma seç.")].enumerated()),id:\.offset){i,item in HStack(alignment:.top,spacing:14){Image(systemName:item.0).font(.title3).frame(width:42,height:42).background(Theme.blue.opacity(0.4),in:Circle());VStack(alignment:.leading,spacing:8){Text(item.1).font(.headline);Text(item.2).font(.subheadline).foregroundStyle(.secondary)}}.padding(18).background(.white,in:RoundedRectangle(cornerRadius:24))}}.padding(22)}.background(Theme.canvas).navigationTitle("Çalışma rehberi").navigationBarTitleDisplayMode(.inline)}
}
struct SessionPreparationView:View {
    @Environment(AppStore.self)private var store
    let id:UUID
    var previewComplete=false
    private let items=["Çalışmak istediğim konuyu belirledim","Bir örnek veya soru hazırladım","Zorlandığım noktayı not aldım","Buluşma zamanı ve biçimini kontrol ettim"]
    @State private var checked:[Int]=[]
    var body:some View {ScrollView{VStack(alignment:.leading,spacing:22){Text("Buluşmaya hazırsın.").font(.largeTitle.weight(.bold));Text("Bu küçük hazırlık listesi yalnızca bu cihazdaki hesabına ait. Eğitmeninle paylaşılmaz.").font(.subheadline).foregroundStyle(.secondary);AppProgress(value:Double(checked.count),total:Double(items.count)).tint(Theme.black);ForEach(items.indices,id:\.self){i in Button{if checked.contains(i){checked.removeAll{$0==i}}else{checked.append(i)};if !store.isScreenshotPreview{UserDefaults.standard.set(checked,forKey:key)}}label:{HStack(spacing:14){Image(systemName:checked.contains(i) ? "checkmark.circle.fill":"circle").font(.title2);Text(items[i]).font(.subheadline.weight(.medium));Spacer()}.padding(20).background(checked.contains(i) ? Theme.sage.opacity(0.55):.white,in:RoundedRectangle(cornerRadius:24))}.buttonStyle(PressButtonStyle()).accessibilityAddTraits(checked.contains(i) ? .isSelected:[])};if checked.count==items.count{StatePanel(kind:.success,title:"Güzel bir başlangıç!",message:"Hazırlığın tamam. Oturumda küçük adımlarla ilerle.")};NavigationLink("Çalışma rehberini oku",value:Route.studyGuide).font(.headline).frame(minHeight:44)}.padding(22)}.background(Theme.canvas).navigationTitle("Oturuma hazırlan").navigationBarTitleDisplayMode(.inline).onAppear{checked=store.isScreenshotPreview ? (previewComplete ? Array(items.indices):[0,1]) : (UserDefaults.standard.array(forKey:key) as? [Int] ?? [])}.sensoryFeedback(.selection,trigger:checked)}
    private var key:String{"peerup.preparation."+store.data.userID+"."+id.uuidString}
}
