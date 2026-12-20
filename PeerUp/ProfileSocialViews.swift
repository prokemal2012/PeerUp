import SwiftUI
import PhotosUI
import AVKit
import Charts

struct SocialError:View {
    @Environment(AppStore.self)private var store
    var body:some View{if let error=store.social.error{HStack{Image(systemName:"exclamationmark.circle");Text(error).font(.caption);Spacer();Button{store.social.error=nil}label:{Image(systemName:"xmark")}.accessibilityLabel("Hata mesajını kapat")}.padding(14).foregroundStyle(.red).background(Color.red.opacity(0.05),in:RoundedRectangle(cornerRadius:16))}}
}
enum ProfileBanner:String,CaseIterable,Identifiable {
    case christmas,halloween,summer,winter,spring,math,science,english,music,space
    // Preserve all existing choices and custom uploads when adding the new collection.
    case sky,coast,dawn,ink
    case pipSky="pip-sky",pipAutumn="pip-autumn",pipNight="pip-night",pipSpring="pip-spring",pipGarden="pip-garden",pipCoast="pip-coast",pipIstanbul="pip-istanbul",pipWinter="pip-winter",pipLanterns="pip-lanterns",pipForest="pip-forest",pipStudy="pip-study",pipHoliday="pip-holiday",pipParis="pip-paris",pipMountain="pip-mountain",pipSpace="pip-space",pipVictory="pip-victory",pipRest="pip-rest",pipLake="pip-lake",pipDream="pip-dream",pipGraduation="pip-graduation"
    static let classics:[Self]=[.christmas,.halloween,.summer,.winter,.spring,.math,.science,.english,.music,.space]
    static let pipCollection:[Self]=[.pipSky,.pipAutumn,.pipNight,.pipSpring,.pipGarden,.pipCoast,.pipIstanbul,.pipWinter,.pipLanterns,.pipForest,.pipStudy,.pipHoliday,.pipParis,.pipMountain,.pipSpace,.pipVictory,.pipRest,.pipLake,.pipDream,.pipGraduation]
    static var allCases:[Self]{pipCollection+classics}
    var id:String{rawValue}
    var isPip:Bool{rawValue.hasPrefix("pip-")}
    var canonical:Self{switch self{case .sky:return .spring;case .coast:return .summer;case .dawn:return .math;case .ink:return .space;default:return self}}
    var title:String{switch self{
        case .christmas:return "Noel";case .halloween:return "Cadılar Bayramı";case .summer,.coast:return "Yaz";case .winter:return "Kış";case .spring,.sky:return "İlkbahar";case .math,.dawn:return "Matematik";case .science:return "Bilim";case .english:return "İngilizce";case .music:return "Müzik";case .space,.ink:return "Uzay"
        case .pipSky:return "Mavi gökyüzü";case .pipAutumn:return "Yaprakların arasında";case .pipNight:return "Yıldızlı gece";case .pipSpring:return "Baharın renkleri";case .pipGarden:return "Papatya bahçesi";case .pipCoast:return "Deniz kenarı";case .pipIstanbul:return "İstanbul’da gün batımı";case .pipWinter:return "Kar zamanı";case .pipLanterns:return "Dilek fenerleri";case .pipForest:return "Ormanda bir kitap";case .pipStudy:return "Çalışma köşem";case .pipHoliday:return "Tatil molası";case .pipParis:return "Paris’te bir gün";case .pipMountain:return "Dağlara doğru";case .pipSpace:return "Uzay yolculuğu";case .pipVictory:return "Birlikte kazandık";case .pipRest:return "Dinlenme vakti";case .pipLake:return "Göl kıyısı";case .pipDream:return "Hayallerin peşinde";case .pipGraduation:return "Mezuniyet günü"
    }}
    var index:Int{switch self{case .christmas:return 0;case .halloween:return 1;case .summer,.coast:return 2;case .winter:return 3;case .spring,.sky:return 4;case .math,.dawn:return 5;case .science:return 6;case .english:return 7;case .music:return 8;case .space,.ink:return 9;default:return 4}}
    var focalAlignment:Alignment{switch self{case .pipSpring,.pipCoast,.pipIstanbul,.pipWinter,.pipStudy:return .trailing;case .pipSpace,.pipVictory,.pipDream,.pipGraduation:return .center;default:return isPip ? .leading:.center}}
}
struct ProfileBannerArt:View {
    var banner:ProfileBanner = .spring
    private var image:UIImage?{
        if banner.isPip,let image=VisualAssetCache.image(banner.rawValue){return image}
        return LearningArtCache.banners.indices.contains(banner.index) ? LearningArtCache.banners[banner.index]:nil
    }
    var body:some View {
        GeometryReader{g in
            if let image{
                let scale=max(g.size.width/image.size.width,g.size.height/image.size.height)
                let width=image.size.width*scale,height=image.size.height*scale
                let focus:CGFloat=banner.focalAlignment == .trailing ? 1:banner.focalAlignment == .leading ? 0:0.5
                ZStack(alignment:.topLeading){Color.clear;Image(uiImage:image).resizable().interpolation(.high).frame(width:width,height:height).offset(x:-(width-g.size.width)*focus,y:-(height-g.size.height)/2)}.frame(width:g.size.width,height:g.size.height).clipped()
            }else{Color(uiColor:.systemGray6)}
        }.accessibilityHidden(true)
    }
}
struct ProfileBannerPicker:View {
    @Binding var draft:SocialProfile
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    @Environment(\.peerReduceMotion)private var reduced
    @State private var selected=ProfileBanner.spring
    @State private var collection="Tümü"
    private var visibleBanners:[ProfileBanner]{collection=="Pip ile" ? ProfileBanner.pipCollection:collection=="Klasik" ? ProfileBanner.classics:ProfileBanner.allCases}
    @State private var photo:PhotosPickerItem?
    @State private var uploading=false
    @State private var saving=false
    @State private var previewCustom=false
    @State private var customCoverID:String?
    var body:some View {
        ScrollViewReader{proxy in ScrollView{VStack(alignment:.leading,spacing:22){
            Text("Kendi ufkunu seç.").font(.largeTitle.bold())
            Text("Bir kapak seç veya kendi fotoğrafını yükle. Kaydettiğinde profilinde hemen görünür.").font(.subheadline).foregroundStyle(.secondary)
            Group{if previewCustom,let cover=customCoverID{MediaPhoto(id:cover)}else{ProfileBannerArt(banner:selected)}}.modifier(BannerAspect(wide:!previewCustom && selected.isPip,fallbackHeight:155)).clipShape(RoundedRectangle(cornerRadius:24))
            PhotosPicker(selection:$photo,matching:.images){HStack{Image(systemName:"photo.badge.plus");VStack(alignment:.leading,spacing:4){Text("Kendi kapağını yükle").font(.headline);Text("Fotoğraflarından bir görüntü seç.").font(.caption).foregroundStyle(.secondary)};Spacer();Image(systemName:"arrow.up")}.padding(18).foregroundStyle(.primary).background(.white,in:RoundedRectangle(cornerRadius:20))}.disabled(uploading || saving)
            if uploading{AppProgress("Kapağın yükleniyor…")}
            SubjectChips(values:["Tümü","Pip ile","Klasik"],selection:$collection).disabled(uploading || saving)
            Text(collection=="Klasik" ? "Sade, maskotsuz kapaklar.":"Pip’in 20 yeni dünyası ve klasik kapakların. Kendi fotoğrafını da kullanabilirsin.").font(.caption).foregroundStyle(.secondary)
            LazyVGrid(columns:[GridItem(.adaptive(minimum:150))],spacing:16){ForEach(visibleBanners){banner in
                Button{withAnimation(reduced ? nil:.snappy(duration:0.2)){selected=banner;previewCustom=false}}label:{VStack(alignment:.leading,spacing:10){ProfileBannerArt(banner:banner).modifier(BannerAspect(wide:banner.isPip,fallbackHeight:83)).clipShape(RoundedRectangle(cornerRadius:15));HStack{Text(banner.title).font(.subheadline.weight(.semibold));Spacer();Image(systemName:!previewCustom && selected==banner ? "checkmark.circle.fill":"circle").foregroundStyle(!previewCustom && selected==banner ? Theme.blue:Color.secondary)}}.padding(10).foregroundStyle(.primary).background(.white,in:RoundedRectangle(cornerRadius:20)).overlay(RoundedRectangle(cornerRadius:20).stroke(!previewCustom && selected==banner ? Theme.blue:Color.black.opacity(0.08),lineWidth:!previewCustom && selected==banner ? 2:1))}.buttonStyle(PressButtonStyle()).disabled(saving || uploading).accessibilityIdentifier("banner."+banner.rawValue).accessibilityAddTraits(!previewCustom && selected==banner ? .isSelected:[]).id(banner.id)
            }}
            Label("Seçimin kaydettiğinde uygulanır.",systemImage:"checkmark.shield").font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("banner.end").layoutAuditID("last.banner")
        }.padding(20)}.background(Theme.canvas).task{
            #if DEBUG
            if GalleryFixture.page=="profile-banners-lower"{try? await Task.sleep(for:.milliseconds(150));proxy.scrollTo("space",anchor:.bottom)}
            #endif
        }}.navigationTitle("Kapak tasarımları").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge:.bottom,spacing:0){BottomActionBar{SocialError();PrimaryButton(title:saving ? "Kaydediliyor…":"Kapağı kaydet",icon:"checkmark",isLoading:saving){Task{await save()}}.disabled(uploading || store.social.busy).accessibilityIdentifier("banner.save").layoutAuditID("action.banner")}}
        .onAppear{selected=(ProfileBanner(rawValue:draft.bannerID ?? "spring") ?? .spring).canonical;customCoverID=draft.coverID;previewCustom=draft.coverID != nil}
        .task(id:photo){guard let photo else{return};uploading=true;defer{uploading=false;self.photo=nil};if let bytes=try? await photo.loadTransferable(type:Data.self),let image=await MediaPreparation.shared.jpeg(bytes),let id=await store.social.upload(image){customCoverID=id;previewCustom=true}else if store.social.error==nil{store.social.error="Fotoğraf yüklenemedi. Başka bir görüntüyle yeniden dene."}}
        .sensoryFeedback(.selection,trigger:selected)
    }
    private func save() async {
        guard !saving,!uploading else{return};saving=true;defer{saving=false}
        var updated=draft
        updated.coverID=previewCustom ? customCoverID:nil
        updated.bannerID=previewCustom ? nil:selected.rawValue
        if await store.social.save(updated){draft=updated;dismiss()}
    }
}
struct ProfileBannerSettingsView:View {
    @Environment(AppStore.self)private var store
    @State private var draft=SocialProfile()
    @State private var ready=false
    var body:some View{Group{if ready{ProfileBannerPicker(draft:$draft)}else{StatePanel(kind:store.social.error==nil ? .loading:.error,title:"Kapağın hazırlanıyor",message:store.social.error ?? "Profilin yükleniyor.",actionTitle:"Yeniden dene"){Task{await load()}}.padding(20)}}.task{await load()}}
    private func load() async{await store.social.profile(store.data.userID);if let profile=store.social.mine{draft=profile.profile;ready=true}}
}

struct SocialProfileView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    @State private var blockConfirm=false
    var userID:String?
    var focusProgress=false
    @State private var messageID:String?
    @State private var bookingPeer:Peer?
    private var id:String{userID ?? store.data.userID}
    private var mine:Bool{id==store.data.userID}
    var body:some View {
        ScrollViewReader{proxy in
            ScrollView {LazyVStack(alignment:.leading,spacing:22){
                SocialError()
                if let p=store.social.profiles[id] {
                    header(p)
                    if !p.profile.bio.isEmpty{Text(.init(p.profile.bio)).font(.body).lineSpacing(4)}
                    if let learning=p.learning{weekly(learning).id("progress")}
                    badges(p)
                    if !p.needs.isEmpty || !p.offers.isEmpty{subjects(p)}
                    ForEach(p.profile.blocks){ProfileBlockView(block:$0)}
                    if mine{accountLinks}else{NavigationLink("Sorun bildir",destination:ReportView(peerName:p.name,peerID:p.id)).font(.caption).frame(minHeight:44)}
                }else{StatePanel(kind:store.social.error==nil ? .loading:.error,title:store.social.error==nil ? "Bir merak daha…":"Profil açılamadı.",message:store.social.error==nil ? "Profil yükleniyor.":"Profil gizli, erişilemiyor veya bağlantı kesildi.",actionTitle:"Yenile"){Task{await store.social.profile(id)}}}
            }.padding(20)}.background(Theme.canvas)
            .task(id:id){await store.social.profile(id);if focusProgress{proxy.scrollTo("progress",anchor:.top)}}.peerRefreshable{await store.social.profile(id)}
        }.navigationTitle(mine ? "Profilim":"Profil").navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item:$messageID){DMView(id:$0)}.sheet(item:$bookingPeer){BookingView(peer:$0)}
        .toolbar{if !mine{ToolbarItem(placement:.topBarTrailing){Button{blockConfirm=true}label:{Image(systemName:"hand.raised")}.accessibilityLabel("Kişiyi engelle")}}}
        .alert("Bu kişi engellensin mi?",isPresented:$blockConfirm){Button("Vazgeç",role:.cancel){};Button("Engelle",role:.destructive){Task{if await store.block(id){dismiss()}}}}message:{Text("Yeni iletişim, takip ve rezervasyon kapatılır. Aktif aramalar sunucuda sonlandırılır.")}
    }
    private func header(_ p:PublicProfile)->some View {
        VStack(alignment:.leading,spacing:18) {
            ZStack{if let cover=p.profile.coverID{MediaPhoto(id:cover)}else{ProfileBannerArt(banner:ProfileBanner(rawValue:p.profile.bannerID ?? "sky") ?? .sky)}}
                .modifier(BannerAspect(wide:p.profile.coverID==nil && (ProfileBanner(rawValue:p.profile.bannerID ?? "sky")?.isPip ?? false),fallbackHeight:198)).clipShape(RoundedRectangle(cornerRadius:26))
                .overlay(alignment:.bottomTrailing){if mine{NavigationLink(value:Route.profileBanners){Image(systemName:"camera").font(.body.weight(.medium)).frame(width:44,height:44).foregroundStyle(.primary).background(.regularMaterial,in:Circle())}.buttonStyle(PressButtonStyle()).padding(10).accessibilityLabel("Kapağı değiştir").accessibilityIdentifier("profile.banner")}}
            HStack(alignment:.center,spacing:14){MemberPhoto(id:p.profile.avatarID,name:p.name,size:66);VStack(alignment:.leading,spacing:5){Text(p.name).font(.title2.bold());if let username=p.username,!username.isEmpty{Text("@"+username).font(.subheadline).foregroundStyle(.secondary)};if let joined=p.joinedAt{Text("Katıldı · "+joined.formatted(.dateTime.month(.abbreviated).year())).font(.caption).foregroundStyle(.secondary)}};Spacer()}
            if !p.profile.headline.isEmpty{Text(p.profile.headline).font(.subheadline).foregroundStyle(.secondary)}
            if !p.profile.pronouns.isEmpty{Text(p.profile.pronouns).font(.caption).foregroundStyle(.secondary)}
            HStack(spacing:0) {
                statistic("Ders",value:p.learning?.completedLessons ?? 0).frame(maxWidth:.infinity)
                Divider().frame(height:32)
                NavigationLink(value:Route.connections(p.id,true)){statistic("Takip",value:p.following)}.frame(maxWidth:.infinity)
                Divider().frame(height:32)
                NavigationLink(value:Route.connections(p.id,false)){statistic("Takipçi",value:p.followers)}.frame(maxWidth:.infinity)
            }.padding(.vertical,14).background(.white,in:RoundedRectangle(cornerRadius:18)).overlay(RoundedRectangle(cornerRadius:18).stroke(Color.black.opacity(0.07)))
            HStack(spacing:10){
                if mine {
                    NavigationLink(value:Route.profileStudio){Label("Profili düzenle",systemImage:"pencil").font(.headline).frame(maxWidth:.infinity).padding(16).foregroundStyle(.white).background(Theme.blue,in:RoundedRectangle(cornerRadius:17))}.buttonStyle(PressButtonStyle())
                }else{
                    Button{Task{await store.social.follow(id)}}label:{Label(p.isFollowing ? "Takip ediliyor":"Takip et",systemImage:p.isFollowing ? "person.badge.minus":"person.badge.plus").font(.headline).frame(maxWidth:.infinity).padding(16).foregroundStyle(p.isFollowing ? Theme.blue:.white).background(p.isFollowing ? Theme.accentSurface:Theme.blue,in:RoundedRectangle(cornerRadius:17))}.disabled(store.social.busy).buttonStyle(PressButtonStyle())
                    Button{Task{messageID=await store.social.openDM(id)}}label:{Image(systemName:"bubble.left.and.bubble.right").font(.title3).frame(width:52,height:54).background(.white,in:RoundedRectangle(cornerRadius:17))}.disabled(store.social.busy).accessibilityLabel("Mesaj gönder")
                }
                ShareLink(item:"\(p.name) · PeerUp\n\(p.profile.headline)\nLearn together, Rise together"){Image(systemName:"square.and.arrow.up").font(.title3).frame(width:52,height:54).background(.white,in:RoundedRectangle(cornerRadius:17))}.accessibilityLabel("Profili paylaş")
            }
            if !mine {
                Button{bookingPeer=p.bookingPeer}label:{Label("Birlikte çalışma planla",systemImage:"calendar.badge.plus").font(.subheadline.bold()).frame(maxWidth:.infinity).padding(15).background(.white,in:RoundedRectangle(cornerRadius:17))}.buttonStyle(PressButtonStyle())
                if p.isSample==true{Text("Örnek profil · Sohbet ve rezervasyon test içindir; gerçek kişi yanıt vermez.").font(.caption).foregroundStyle(.secondary)}
            }
        }
    }
    private func statistic(_ title:String,value:Int)->some View{VStack(spacing:5){Text(value.formatted()).font(.title3.bold()).foregroundStyle(.primary);Text(title).font(.caption).foregroundStyle(.secondary)}}
    private func weekly(_ s:ProfileLearning)->some View {
        VStack(alignment:.leading,spacing:18) {
            HStack{Text("Haftalık ilerleme").font(.title3.bold());Spacer();Image(systemName:"chart.xyaxis.line").foregroundStyle(Theme.blue)}
            HStack(spacing:12){Label("\(s.weekly.reduce(0){$0+$1.count}) ders",systemImage:"checkmark.seal.fill").foregroundStyle(Theme.blue);Spacer();Text("Son 7 gün").foregroundStyle(.secondary)}.font(.subheadline.weight(.semibold))
            Chart(s.weekly){day in
                LineMark(x:.value("Gün",day.day),y:.value("Ders",day.count)).foregroundStyle(Theme.blue).interpolationMethod(.monotone).lineStyle(StrokeStyle(lineWidth:3))
                PointMark(x:.value("Gün",day.day),y:.value("Ders",day.count)).foregroundStyle(Theme.blue).symbolSize(28)
            }.chartYScale(domain:0...max(2,(s.weekly.map(\.count).max() ?? 0)+1)).chartXAxis{AxisMarks{value in AxisValueLabel{if let day=value.as(String.self){Text(day.split(separator:"-").last.map(String.init) ?? day)}}}}.frame(height:145)
            HStack{Label("\(s.completedCourses) tamamlanan bölüm",systemImage:"map");Spacer();Text("\(s.activeDays) aktif gün")}.font(.caption).foregroundStyle(.secondary)
            if s.completedLessons==0{Text("İlk kısa pratiğinle bu çizgi hareketlenir.").font(.caption).foregroundStyle(.secondary)}
        }.padding(20).background(.white,in:RoundedRectangle(cornerRadius:24)).accessibilityElement(children:.combine)
    }
    private func subjects(_ p:PublicProfile)->some View {
        VStack(alignment:.leading,spacing:16){Text("Öğreniyor & paylaşıyor").font(.headline);ForEach([("Öğreniyor",p.needs),("Paylaşıyor",p.offers)],id:\.0){label,values in if !values.isEmpty{HStack(alignment:.top){Text(label).font(.caption).foregroundStyle(.secondary).frame(width:75,alignment:.leading);Text(values.joined(separator:" · ")).font(.subheadline.weight(.medium))}}}}.padding(20).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:24))
    }
    private func badges(_ p:PublicProfile)->some View {
        VStack(alignment:.leading,spacing:16){HStack{Text("İz bırakan rozetler").font(.title3.bold());Spacer();if mine{NavigationLink("Tümü",value:Route.achievements).font(.caption.bold())}};let earned=p.achievements.filter{$0.earnedAt != nil};let shown=p.profile.featuredBadges.isEmpty ? Array(earned.prefix(4)):earned.filter{p.profile.featuredBadges.contains($0.id)}
            if shown.isEmpty{HStack{Image(systemName:"seal").font(.title2).foregroundStyle(.tertiary);Text("İlk küçük adımın burada bir iz bırakacak.").font(.subheadline).foregroundStyle(.secondary)}}else{HStack(alignment:.top,spacing:6){ForEach(shown){badge in if let d=BadgeDefinition.all.first(where:{$0.id==badge.id}){VStack(spacing:7){BadgeMark(definition:d,size:68);Text(d.title).font(.caption2.weight(.medium)).multilineTextAlignment(.center)}.frame(maxWidth:.infinity)}}}}
        }.padding(20).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:24))
    }
    private var accountLinks:some View{VStack(spacing:0){link("Mesajlar",icon:"bubble.left.and.bubble.right",route:.inbox);link("Öğrenme geçmişi",icon:"clock.arrow.circlepath",route:.history);link("Topluluk",icon:"person.3",route:.community);link("Eğitmen alanı",icon:"graduationcap",route:.tutorWorkspace);link("Hesap ve gizlilik",icon:"gearshape",route:.settings)}.padding(8).background(.white,in:RoundedRectangle(cornerRadius:24))}
    private func link(_ title:String,icon:String,route:Route)->some View{NavigationLink(value:route){HStack{Label(title,systemImage:icon);Spacer();Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)}.font(.subheadline).padding(15)}}
}

struct MediaPhoto:View {
    @Environment(AppStore.self)private var store
    var id:String
    @State private var image:UIImage?
    var body:some View {GeometryReader{geometry in ZStack{if let image{Image(uiImage:image).resizable().scaledToFill().frame(width:geometry.size.width,height:geometry.size.height,alignment:.center).clipped()}else{Theme.blue.opacity(0.2);Image(systemName:"photo").foregroundStyle(.secondary)}}.frame(width:geometry.size.width,height:geometry.size.height,alignment:.center).clipped()}.task(id:id){image=nil;image=await store.social.image(id)}}
}
struct ProfileBlockView:View {
    let block:ProfileBlock
    @State private var playing=false
    var body:some View {VStack(alignment:.leading,spacing:12){if !block.title.isEmpty{Text(block.title).font(.headline)};switch block.kind{case "image":MediaPhoto(id:block.content).frame(height:220).clipped().clipShape(RoundedRectangle(cornerRadius:20));case "link","embed":if let u=URL(string:block.content){if block.kind=="embed" && u.pathExtension.lowercased()=="mp4"{Button{playing=true}label:{Label("Videoyu oynat · \(u.host ?? "medya")",systemImage:"play.rectangle.fill").font(.headline).frame(maxWidth:.infinity).padding(25).background(Theme.blue.opacity(0.25),in:RoundedRectangle(cornerRadius:20))}.sheet(isPresented:$playing){EmbeddedVideo(url:u)}}else{Link(destination:u){HStack{Image(systemName:block.kind=="embed" ? "play.rectangle":"link").font(.title2);VStack(alignment:.leading,spacing:5){Text(u.host ?? "Bağlantı").font(.headline);Text(block.content).font(.caption).lineLimit(2).foregroundStyle(.secondary)};Spacer();Image(systemName:"arrow.up.right")}.padding(18).background(Theme.blue.opacity(0.2),in:RoundedRectangle(cornerRadius:20))}}};default:Text(.init(block.content)).font(.body)}}.padding(18).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:26))}
}
struct EmbeddedVideo:View {var url:URL;@State private var player:AVPlayer?;var body:some View{VideoPlayer(player:player).onAppear{player=AVPlayer(url:url);player?.play()}.onDisappear{player?.pause();player=nil}}}
struct ProfileStudioView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    @State private var draft=SocialProfile()
    @State private var item:PhotosPickerItem?
    @State private var photoTarget="avatar"
    @State private var uploading=false
    @State private var saved=false
    @State private var loaded=false
    @State private var editMode=EditMode.inactive
    var body:some View {AppList{AppSection{Text("Burası senin köşen.").font(.title2.weight(.bold));Text("Bir fotoğraf, kendi sözlerin ve öğrendiklerinden birkaç iz.").font(.subheadline).foregroundStyle(.secondary);SocialError()};photos;identity;content;achievementPicker;privacy;AppSection{NavigationLink("Derslerini ve uygun zamanlarını düzenle",destination:EditProfileView()).layoutAuditID("last.profile")}}.navigationTitle("Profil stüdyosu").navigationBarTitleDisplayMode(.inline).safeAreaInset(edge:.bottom,spacing:0){BottomActionBar{SocialError();PrimaryButton(title:store.social.busy ? "Kaydediliyor…":"Profili kaydet",icon:"checkmark",isLoading:store.social.busy){Task{saved=await store.social.save(draft);if saved{dismiss()}}}.disabled(uploading).accessibilityIdentifier("profile.save").layoutAuditID("action.profile")}}.toolbar{ToolbarItem(placement:.topBarTrailing){Button(editMode.isEditing ? "Bitti":"Sırala"){withAnimation{editMode=editMode.isEditing ? .inactive:.active}}}}.environment(\.editMode,$editMode).task{guard !loaded else{return};await store.social.profile(store.data.userID);if let p=store.social.mine{draft=p.profile;loaded=true}}.task(id:item){guard let item else{return};let target=photoTarget;uploading=true;defer{uploading=false;self.item=nil};if let data=try? await item.loadTransferable(type:Data.self),let jpeg=await MediaPreparation.shared.jpeg(data),let id=await store.social.upload(jpeg){if target=="avatar"{draft.avatarID=id}else if target=="cover"{draft.coverID=id;draft.bannerID=nil}else if let i=draft.blocks.firstIndex(where:{$0.id==target}){draft.blocks[i].content=id}}else if store.social.error==nil{store.social.error="Fotoğraf açılamadı. Farklı bir görüntüyle yeniden dene."}}.sensoryFeedback(.success,trigger:saved)}
    private func selection(_ target:String)->Binding<PhotosPickerItem?>{Binding(get:{nil},set:{photoTarget=target;item=$0})}
    private var photos:some View {AppSection("Fotoğrafların"){ZStack{if let cover=draft.coverID{MediaPhoto(id:cover)}else{ProfileBannerArt(banner:ProfileBanner(rawValue:draft.bannerID ?? "sky") ?? .sky)}}.modifier(BannerAspect(wide:draft.coverID==nil && (ProfileBanner(rawValue:draft.bannerID ?? "sky")?.isPip ?? false),fallbackHeight:150)).clipShape(RoundedRectangle(cornerRadius:20));NavigationLink(destination:ProfileBannerPicker(draft:$draft)){Label("Kapak koleksiyonundan seç",systemImage:"photo.on.rectangle.angled")};HStack{MemberPhoto(id:draft.avatarID,name:store.data.profile.name,size:66);VStack(alignment:.leading,spacing:10){PhotosPicker(selection:selection("avatar"),matching:.images){Label("Profil fotoğrafı seç",systemImage:"person.crop.circle.badge.plus")};PhotosPicker(selection:selection("cover"),matching:.images){Label("Kapak fotoğrafı seç",systemImage:"photo")}}}.disabled(uploading);if uploading{AppProgress("Fotoğraf hazırlanıyor…")};if draft.avatarID != nil{Button("Profil fotoğrafını kaldır",role:.destructive){draft.avatarID=nil}};if draft.coverID != nil{Button("Kapağı kaldır",role:.destructive){draft.coverID=nil}};Text("Seçilen fotoğraf küçültülür; konum gibi dosya metaverileri yeniden çizim sırasında kaldırılır.").font(.caption).foregroundStyle(.secondary)}}
    private var identity:some View {AppSection("Kendi sözlerinle"){TextField("Kısa başlık",text:$draft.headline);TextField("Hitap tercihin (isteğe bağlı)",text:$draft.pronouns);TextField("Biyografin · Markdown kullanabilirsin",text:$draft.bio,axis:.vertical).lineLimit(4...10)}}
    private var content:some View {AppSection("Profil blokların · Sırala ile düzenle"){ForEach($draft.blocks){$b in VStack(alignment:.leading,spacing:12){HStack{Text("Profil bloğu").font(.caption.weight(.semibold)).foregroundStyle(.secondary);Spacer();if editMode.isEditing{Button{moveBlock(b.id,-1)}label:{Image(systemName:"arrow.up").frame(width:36,height:36)}.accessibilityLabel("Bloğu yukarı taşı");Button{moveBlock(b.id,1)}label:{Image(systemName:"arrow.down").frame(width:36,height:36)}.accessibilityLabel("Bloğu aşağı taşı")};Button(role:.destructive){draft.blocks.removeAll{$0.id==b.id}}label:{Image(systemName:"trash").frame(width:36,height:36)}.accessibilityLabel("Bloğu sil")};AppChoiceField("Blok türü",selection:$b.kind,choices:[AppChoice(value:"text",title:"Metin"),AppChoice(value:"link",title:"Bağlantı"),AppChoice(value:"image",title:"Fotoğraf"),AppChoice(value:"embed",title:"Embed")]);TextField("Başlık",text:$b.title);if b.kind=="image"{PhotosPicker(selection:selection(b.id),matching:.images){Label(b.content.isEmpty ? "Fotoğraf ekle":"Fotoğrafı değiştir",systemImage:"photo")}.disabled(uploading)}else{TextField(b.kind=="text" ? "İçerik · Markdown":"https:// bağlantısı",text:$b.content,axis:.vertical).lineLimit(2...8).textInputAutocapitalization(b.kind=="text" ? .sentences:.never);if b.kind=="embed"{Text("HTTPS MP4 videoları uygulama içinde oynatılır. Diğer medya bağlantıları bir embed kartı olarak görünür ve dokununca açılır.").font(.caption).foregroundStyle(.secondary)}}}.padding(.vertical,8)}.onDelete{draft.blocks.remove(atOffsets:$0)}.onMove{draft.blocks.move(fromOffsets:$0,toOffset:$1)};if draft.blocks.count<12{Button{draft.blocks.append(ProfileBlock())}label:{Label("Bir blok daha ekle",systemImage:"plus.circle")}}}}
    private func moveBlock(_ id:String,_ offset:Int){guard let index=draft.blocks.firstIndex(where:{$0.id==id}),draft.blocks.indices.contains(index+offset) else{return};draft.blocks.swapAt(index,index+offset)}
    private var achievementPicker:some View {AppSection("Öne çıkan rozetlerin · en fazla 4"){ForEach(store.social.mine?.achievements.filter{$0.earnedAt != nil} ?? []){badge in if let d=BadgeDefinition.all.first(where:{$0.id==badge.id}){AppToggle(isOn:Binding(get:{draft.featuredBadges.contains(badge.id)},set:{if $0 && draft.featuredBadges.count<4{draft.featuredBadges.append(badge.id)}else{draft.featuredBadges.removeAll{$0==badge.id}}})){HStack{BadgeMark(definition:d,size:36);Text(d.title)}}}};if store.social.mine?.achievements.contains(where:{$0.earnedAt != nil}) != true{Text("Kazanılan rozetler burada seçilebilir. Rozetler tamamladığın eylemlerle verilir.").font(.caption).foregroundStyle(.secondary)}}}
    private var privacy:some View {AppSection("Senin tercihin"){AppToggle("Profilim toplulukta görünsün",isOn:$draft.discoverable);AppToggle("Haftalık öğrenme tablosuna katıl",isOn:$draft.leaderboardOptIn);AppToggle("Yeni mesajları istek olmadan kabul et",isOn:$draft.openDMs).accessibilityIdentifier("profile.last-field");Text("Bu tercih kapalıysa karşılıklı takipleşmediğin kişiler bir sohbet isteği gönderir. Aramalar yalnızca kabul edilen sohbetlerde açılır.").font(.caption).foregroundStyle(.secondary)}}
}
struct AchievementsView:View {
    @Environment(AppStore.self)private var store
    var body:some View{ScrollView{LazyVStack(alignment:.leading,spacing:22){HStack{PipIllustration(size:84);VStack(alignment:.leading,spacing:8){Text("Her küçük adım\nbir iz bırakır.").font(.title2.weight(.bold));Text("Kazanılan rozetler hesabında kalır.").font(.caption).foregroundStyle(.secondary)}};NavigationLink("Bütün rozetleri keşfet",value:Route.badgeGuide).font(.subheadline.weight(.semibold));SocialError();LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:12){ForEach(BadgeDefinition.all){d in let b=store.social.mine?.achievements.first{$0.id==d.id};let earned=b?.earnedAt != nil;VStack(alignment:.leading,spacing:14){BadgeMark(definition:d,size:72,earned:earned);Text(d.title).font(.headline);Text(d.detail).font(.caption).foregroundStyle(.secondary);if let date=b?.earnedAt{Label(date.formatted(date:.abbreviated,time:.omitted),systemImage:"checkmark").font(.caption2)}else{AppProgress(value:Double(b?.progress ?? 0),total:Double(max(1,b?.target ?? 1))).tint(Theme.black);Text("\(b?.progress ?? 0) / \(b?.target ?? 1)").font(.caption2)}}.padding(18).frame(maxWidth:.infinity,minHeight:225,alignment:.topLeading).background(.white,in:RoundedRectangle(cornerRadius:26))}}}.padding(20)}.background(Theme.canvas).navigationTitle("İz bırakan rozetler").navigationBarTitleDisplayMode(.inline).task{await store.social.profile(store.data.userID)}.peerRefreshable{await store.social.profile(store.data.userID)}}
}
