import SwiftUI

struct BuddyView:View{
    @Environment(AppStore.self)private var store
    @State private var subject="Matematik"
    @State private var topic=""
    @State private var duration=30
    @State private var goal="Temelleri anlamak"
    @State private var showPlan=false
    var body:some View{AppForm{
        AppSection{Text("Bir hedef.\nBirkaç net adım.").font(.title2.weight(.semibold));Text("Konu ve süreni seç. Çalışmanı küçük parçalara böl.").foregroundStyle(.secondary)}
        AppSection("Çalışma tercihlerin"){AppChoiceField("Ders",selection:$subject,options:allSubjects);TextField("Konu",text:$topic);AppChoiceField("Süre",selection:$duration,options:[30,45,60],label:{"\($0) dakika"});AppChoiceField("Hedefin",selection:$goal,options:["Temelleri anlamak","Soru çözme pratiği","Sınava hazırlanmak","Konuyu anlatabilmek"])}
        AppSection{PrimaryButton(title:store.isBusy ? "Plan hazırlanıyor…":"Çalışma planımı oluştur"){Task{showPlan=await store.createPlan(subject:subject,topic:topic,minutes:duration,goal:goal)}}.disabled(store.isBusy || topic.isEmpty);if store.data.plan != nil{NavigationLink("Kaydedilen planı aç",value:Route.plan)}}
        AppSection{Text("Study Buddy bu sürümde kurallı çalışma şablonları üretir. AI plan, quiz ve not üretimi yeni öğrenme alanında OpenRouter ile çalışır. Planın hesabında saklanır.").font(.caption).foregroundStyle(.secondary)}
    }.navigationTitle("Study Buddy").navigationBarTitleDisplayMode(.inline).navigationDestination(isPresented:$showPlan){PlanView()}.onAppear{subject=store.data.profile.needs.first ?? "Matematik";topic=store.data.profile.topic;duration=store.data.profile.preferredMinutes}}
}
struct PlanView:View{
    @Environment(\.peerReduceMotion)private var reduceMotion
    @Environment(AppStore.self)private var store
    var body:some View{ScrollView{VStack(alignment:.leading,spacing:15){if let plan=store.data.plan{
        Text("Çalışma planı").font(.caption).foregroundStyle(.secondary);Text(plan.topic).font(.largeTitle.weight(.semibold));Text("\(plan.subject) · \(plan.duration) dakika · \(plan.goal)").font(.subheadline).foregroundStyle(.secondary)
        OutlinePanel{VStack(alignment:.leading,spacing:12){Text("Bugünkü adımlar").font(.headline);AppProgress(value:Double(plan.steps.filter(\.done).count),total:Double(plan.steps.count)).tint(Theme.purple);Text("\(plan.steps.filter(\.done).count) / \(plan.steps.count) tamamlandı").font(.caption).foregroundStyle(.secondary)}}
        if plan.steps.allSatisfy(\.done){StatePanel(kind:.success,title:"Bugünün adımlarını tamamladın!",message:"Kısa bir mola ver. Hazır olduğunda öğrendiklerini bir örnekle tekrar et.")}
        ForEach(plan.steps){step in Button{Task{await store.toggleStep(step)}}label:{HStack(alignment:.top,spacing:13){Image(systemName:step.done ? "checkmark.circle.fill":"circle").symbolEffect(.bounce,value:step.done && !reduceMotion).foregroundStyle(Theme.purple).font(.title2);VStack(alignment:.leading,spacing:7){Text(step.title).font(.headline).strikethrough(step.done);Text(step.detail).font(.subheadline).foregroundStyle(.secondary);Text("\(step.minutes) dakika").font(.caption).foregroundStyle(.secondary)};Spacer(minLength:0)}.padding(17).frame(maxWidth:.infinity,alignment:.leading).background(Color(uiColor:.secondarySystemBackground),in:RoundedRectangle(cornerRadius:18))}.buttonStyle(.plain).disabled(store.isBusy).accessibilityLabel("\(step.title), \(step.minutes) dakika, \(step.done ? "tamamlandı":"tamamlanmadı")")}
        NavigationLink("Bir eğitmenle uygula",value:Route.matches).frame(maxWidth:.infinity).padding(17).background(Color.primary,in:Capsule()).foregroundStyle(Color(uiColor:.systemBackground))
    }else{EmptyState(icon:"sparkles",title:"İlk planını oluştur.",subtitle:"Study Buddy ile küçük, uygulanabilir adımlar seç.")}}.padding(21)}.navigationTitle("Çalışma planın").navigationBarTitleDisplayMode(.inline)}
}
struct ProfileView:View {
    @Environment(AppStore.self)private var store
    @AppStorage("peerup.reduceMotion")private var reduceMotion=false
    @State private var edit=false
    @State private var goal=false
    @State private var logout=false
    @State private var clearing=false
    @State private var cacheSize="—"
    @State private var cacheNotice=false
    var body:some View {
        AppForm{
            HStack(spacing:16){MemberPhoto(id:store.social.mine?.profile.avatarID,name:store.data.profile.name,size:64);VStack(alignment:.leading,spacing:5){Text(store.data.profile.name).font(.title2.bold());Text("Sana ait bir öğrenme alanı.").font(.subheadline).foregroundStyle(.secondary)};Spacer();PipIllustration(size:44)}.padding(.vertical,6)
            AppSection("Hesabın"){
                setting("checkmark.shield","E-posta doğrulama","Clerk hesabındaki adresini doğrula",.accountVerification)
                Divider()
                NavigationLink(value:Route.profileStudio){SettingsRow(icon:"person.crop.circle",title:"Profil stüdyosu",detail:"Fotoğrafların, kapağın ve kendi sözlerin")}
                Divider();Button{edit=true}label:{SettingsRow(icon:"slider.horizontal.3",title:"Öğrenme tercihlerin",detail:"Dersler, sınıf ve uygun zamanların")}
                Divider();Button{goal=true}label:{SettingsRow(icon:"scope",title:"Haftalık hedefin",detail:"\(store.data.weeklyGoal) birlikte öğrenme oturumu")}
            }
            AppSection("Öğrenmeye devam et"){
                setting("timer","Odak alanı","Küçük bir işe, kesintisiz zaman ayır",.focus)
                Divider();setting("books.vertical","Kitaplığın","Dersler, pratikler ve kendi notların",.library)
                Divider();setting("sparkles","Pip ile öğren","Bir konu, sana özel bir yol",.workshop)
                Divider();setting("rosette","Belgelerin","Tamamladığın pratiklerin izleri",.certificates)
                Divider();setting("bookmark","Kaydettiğin eğitmenler",nil,.savedTutors)
            }
            AppSection("Birlikte"){
                setting("bubble.left.and.bubble.right","Mesajlar",nil,.inbox)
                Divider();setting("graduationcap","Eğitmen başvurusu","Bildiğini başka birine anlat",.tutorApply)
                Divider();setting("book.closed","Destek teklifi ekle",nil,.offer)
                if store.data.role=="admin"{Divider();setting("checkmark.shield","Koordinatör paneli",nil,.admin)}
                if let profile=store.social.mine{Divider();AppToggle("Yeni sohbetleri istek olmadan kabul et",isOn:Binding(get:{store.social.mine?.profile.openDMs ?? false},set:{value in var draft=profile.profile;draft.openDMs=value;Task{_=await store.social.save(draft)}})).disabled(store.social.busy);Text("Kapalıyken yeni kişiler önce sohbet isteği gönderir.").font(.caption).foregroundStyle(.secondary)}
                SocialError()
            }
            AppSection("Görünüm ve hız"){
                AppToggle("Animasyonları azalt",isOn:$reduceMotion)
                Divider();HStack(spacing:14){Image(systemName:"externaldrive").foregroundStyle(Theme.blue).frame(width:42,height:42).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:13));VStack(alignment:.leading,spacing:5){Text("Hızlı erişim önbelleği").font(.subheadline.weight(.semibold));Text(cacheNotice ? "Önbellek temizlendi":"Yanıt önbelleği · \(cacheSize)").font(.caption).foregroundStyle(.secondary)};Spacer();Button(clearing ? "Bir saniye…":"Temizle"){Task{clearing=true;await store.clearReadCache();cacheSize=await store.cacheDescription();cacheNotice=true;clearing=false}}.font(.caption.weight(.semibold)).disabled(clearing).accessibilityIdentifier("settings.clear-cache")}
                Text("Sık açılan sayfalar bellekte tutulur. Mesajlar ve aramalar canlı yenilenir. Önbelleği temizlemek hesap kayıtlarını silmez.").font(.caption).foregroundStyle(.secondary)
            }
            if !store.data.offers.isEmpty{AppSection("Paylaştıkların"){ForEach(store.data.offers){offer in HStack(alignment:.top,spacing:12){VStack(alignment:.leading,spacing:5){Text(offer.subject).font(.subheadline.bold());Text(offer.topic).font(.subheadline);if !offer.detail.isEmpty{Text(offer.detail).font(.caption).foregroundStyle(.secondary)}};Spacer();Button(role:.destructive){Task{await store.deleteOffer(offer.id)}}label:{Image(systemName:"trash").frame(width:44,height:44)}.accessibilityLabel("Teklifi sil")}}}}
            AppSection("Yardım ve güvenlik"){
                setting("lock.shield","Gizlilik ve verilerin",nil,.privacy)
                Divider();setting("questionmark.circle","Nasıl çalışır?",nil,.howItWorks)
            }
            AppSection{
                Button{logout=true}label:{SettingsRow(icon:"rectangle.portrait.and.arrow.right",title:"Çıkış yap",detail:"Kayıtların hesabında saklanır",destructive:true)}.accessibilityIdentifier("settings.logout")
                Text("PeerUp · Learn together, Rise together").font(.caption).foregroundStyle(.secondary).frame(maxWidth:.infinity).padding(.top,8).layoutAuditID("last.settings")
            }
        }.navigationTitle("Ayarlar").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented:$edit){EditProfileView()}.sheet(isPresented:$goal){GoalSheet()}
        .fullScreenCover(isPresented:$logout){LogoutConfirmationView().presentationBackground(.clear)}
        .task{cacheSize=await store.cacheDescription();await store.social.profile(store.data.userID)
            #if DEBUG
            if GalleryFixture.page=="account-logout"{logout=true}
            #endif
        }
    }
    private func setting(_ icon:String,_ title:String,_ detail:String?,_ route:Route)->some View {NavigationLink(value:route){SettingsRow(icon:icon,title:title,detail:detail)}}
}
struct LogoutConfirmationView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    @State private var busy=false
    @State private var error:String?
    var body:some View {
        GeometryReader{geometry in
            ZStack(alignment:.bottom){
                Color.black.opacity(0.38).ignoresSafeArea().onTapGesture{if !busy{dismiss()}}.accessibilityHidden(true)
                VStack(spacing:0){
                    HStack{Text("HESABIN").font(.system(size:11,weight:.semibold)).tracking(1.4).foregroundStyle(.secondary);Spacer();Button{dismiss()}label:{Image(systemName:"xmark").font(.system(size:13,weight:.semibold)).foregroundStyle(.primary).frame(width:40,height:40).background(Theme.canvas,in:Circle())}.buttonStyle(PressButtonStyle()).disabled(busy).accessibilityLabel("Çıkış penceresini kapat").accessibilityIdentifier("logout.close")}.padding(.horizontal,24).padding(.top,18)
                    ScrollView{
                        VStack(alignment:.leading,spacing:21){
                            HStack(alignment:.center,spacing:18){PipImage(size:96,pose:.backpack);VStack(alignment:.leading,spacing:7){Text("Kısa bir mola.").font(.system(.title,design:.default,weight:.bold)).tracking(-0.6);Text("Bir sonraki merakta\nyine buradayız.").font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}}
                            HStack(spacing:13){MemberPhoto(id:store.social.mine?.profile.avatarID,name:store.data.profile.name,size:44);VStack(alignment:.leading,spacing:4){Text(store.data.profile.name).font(.subheadline.weight(.semibold));Text(store.data.email).font(.caption).foregroundStyle(.secondary).lineLimit(2)};Spacer(minLength:0);Image(systemName:"lock.shield").foregroundStyle(.secondary)}.padding(15).frame(maxWidth:.infinity,alignment:.leading).background(Theme.canvas,in:RoundedRectangle(cornerRadius:19))
                            VStack(alignment:.leading,spacing:10){Text("Çıkış yapmak istiyor musun?").font(.headline);Text("Derslerin, mesajların ve ilerlemen hesabında güvende. Geri geldiğinde kaldığın yerden devam edebilirsin.").font(.subheadline).foregroundStyle(.secondary).lineSpacing(3).fixedSize(horizontal:false,vertical:true)}
                            if let error{Label(error,systemImage:"exclamationmark.circle").font(.subheadline).foregroundStyle(.red).accessibilityIdentifier("logout.error")}
                            Label("Hesabın ve kayıtların silinmez.",systemImage:"checkmark.shield").font(.caption).foregroundStyle(.secondary).layoutAuditID("last.logout")
                        }.padding(.horizontal,24).padding(.top,8).padding(.bottom,22)
                    }.scrollBounceBehavior(.basedOnSize)
                    .safeAreaInset(edge:.bottom,spacing:0){BottomActionBar{
                        Button{Task{await signOut()}}label:{HStack(spacing:10){if busy{AppProgress().tint(.white)};Text(busy ? "Çıkış yapılıyor…":"Çıkış yap").fixedSize(horizontal:false,vertical:true);if !busy{Image(systemName:"rectangle.portrait.and.arrow.right")}}.font(.headline).frame(maxWidth:.infinity,minHeight:24).padding(.vertical,15).padding(.horizontal,16).foregroundStyle(.white).background(Color(red:0.08,green:0.08,blue:0.09),in:RoundedRectangle(cornerRadius:17))}.buttonStyle(PressButtonStyle()).disabled(busy).accessibilityIdentifier("logout.confirm").layoutAuditID("action.logout")
                        Button{dismiss()}label:{Text("Burada kal").font(.subheadline.weight(.semibold)).frame(maxWidth:.infinity,minHeight:48).foregroundStyle(Theme.blue).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:17))}.buttonStyle(PressButtonStyle()).disabled(busy).accessibilityIdentifier("logout.cancel")
                    }}
                }.frame(maxWidth:500).frame(height:min(590,max(200,geometry.size.height-28))).background(.white,in:RoundedRectangle(cornerRadius:30,style:.continuous)).clipShape(RoundedRectangle(cornerRadius:30,style:.continuous)).shadow(color:.black.opacity(0.12),radius:30,y:12).padding(.horizontal,16).padding(.bottom,12)
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        }.interactiveDismissDisabled(busy).accessibilityAddTraits(.isModal)
        #if DEBUG
        .modifier(LayoutAuditProbe())
        #endif
    }
    @MainActor private func signOut() async {
        guard !busy else{return};busy=true;error=nil
        if await store.logout(){dismiss()}else{error=store.actionError ?? "Çıkış tamamlanamadı. Tekrar deneyebilirsin.";busy=false}
    }
}
struct EditProfileView:View{
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    @State private var profile=StudentProfile()
    var body:some View{NavigationStack{AppForm{
        AppSection("Özel kimlik bilgilerin"){TextField("Adın ve soyadın",text:$profile.realName).textContentType(.name);TextField("Yaşın",text:Binding(get:{profile.age.map(String.init) ?? ""},set:{profile.age=Int($0)})).keyboardType(.numberPad);Text("Gerçek adın ve yaşın yalnızca sana gösterilir.").font(.caption).foregroundStyle(.secondary)}
        AppSection("Öğrenme tercihlerin"){AppChoiceField("Nasıl öğrenirsin?",selection:$profile.learningStyle,options:["Görerek","Dinleyerek","Birlikte çözerek","Anlatarak"]);AppChoiceField("Tercih ettiğin süre",selection:$profile.preferredMinutes,options:[30,45,60],label:{"\($0) dakika"});AppStepper("Haftalık hedef · \(profile.preferredGoal)",value:$profile.preferredGoal,in:1...10)}
        AppSection("Görünen bilgiler"){TextField("Görünen ad",text:$profile.name);AppChoiceField("Sınıf",selection:$profile.grade,options:Array(9...12),label:{"\($0). sınıf"});TextField("Destek istediğin konu",text:$profile.topic)}
        AppSection("Destek almak istiyorum"){ForEach(allSubjects,id:\.self){subject in AppToggle(subject,isOn:subjectBinding(subject,need:true))}}
        AppSection("Destek verebilirim"){ForEach(allSubjects,id:\.self){subject in AppToggle(subject,isOn:subjectBinding(subject,need:false))}}
        AppSection("Uygun günler"){ForEach(weekDays,id:\.self){day in AppToggle(day,isOn:Binding(get:{profile.days.contains(day)},set:{selected in if selected{if !profile.days.contains(day){profile.days.append(day)}}else{profile.days.removeAll{$0==day}}}))};TextField("Başlangıç · HH:mm",text:$profile.start).keyboardType(.numbersAndPunctuation);TextField("Bitiş · HH:mm",text:$profile.end).keyboardType(.numbersAndPunctuation);AppChoiceField("Biçim",selection:$profile.format,options:["Çevrim içi","Okulda","Her ikisi de"])}
    }.navigationTitle("Profili düzenle").navigationBarTitleDisplayMode(.inline).toolbar{ToolbarItem(placement:.cancellationAction){Button("Vazgeç"){dismiss()}}}.safeAreaInset(edge:.bottom){BottomActionBar{if let error=store.actionError{Text(error).font(.caption).foregroundStyle(.red)};PrimaryButton(title:store.isBusy ? "Kaydediliyor…":"Tercihlerimi kaydet",icon:"checkmark"){Task{if await store.updateProfile(profile){dismiss()}}}.disabled(store.isBusy)}}.onAppear{profile=store.data.profile}}}
    private func subjectBinding(_ subject:String,need:Bool)->Binding<Bool>{Binding(get:{(need ? profile.needs:profile.offers).contains(subject)},set:{selected in if need{if selected{if !profile.needs.contains(subject){profile.needs.append(subject)}}else{profile.needs.removeAll{$0==subject}}}else{if selected{if !profile.offers.contains(subject){profile.offers.append(subject)}}else{profile.offers.removeAll{$0==subject}}}})}
}
struct GoalSheet:View{
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    @State private var goal=2
    var body:some View{NavigationStack{AppForm{AppSection{Text("Ulaşılabilir küçük bir hedef belirle.")};AppStepper("\(goal) öğrenme oturumu",value:$goal,in:1...10);AppSection{Text("İlerlemen bu haftanın tamamlanan oturumlarına göre hesaplanır.").font(.caption)}}.navigationTitle("Haftalık hedefin").navigationBarTitleDisplayMode(.inline).safeAreaInset(edge:.bottom){BottomActionBar{if let error=store.actionError{Text(error).font(.caption).foregroundStyle(.red)};PrimaryButton(title:store.isBusy ? "Kaydediliyor…":"Hedefimi kaydet",icon:"checkmark"){Task{if await store.setGoal(goal){dismiss()}}}.disabled(store.isBusy)}}.onAppear{goal=store.data.weeklyGoal}}.presentationDetents([.medium,.large])}
}
struct PrivacyText:View {
    var body:some View {
        ScrollView{VStack(alignment:.leading,spacing:24){
            Image(systemName:"hand.raised.fill").font(.system(size:34)).foregroundStyle(Theme.blue).padding(20).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:24)).accessibilityHidden(true)
            Text("Birlikte öğren,\ngüvenle paylaş.").font(.largeTitle.bold()).tracking(-0.7)
            Text("Kullanım koşulları ve gizlilik · 17 Ekim 2026").font(.caption).foregroundStyle(.secondary)
            section("Hesabın ve profilin","Giriş, parola ve e-posta doğrulaması Clerk tarafından yönetilir. Gerçek adın, yaşın ve e-postan hesabında özel tutulur. Görünen adın, profil fotoğrafın, biyografin, seçtiğin rozetler ve profil blokların görünürlük tercihlerine göre diğer kullanıcılara gösterilir. Profilinde veya mesajlarında hassas kimlik bilgisi paylaşma.")
            section("Birlikte çalışma","Rezervasyon ve oturum kayıtları katılımcılarıyla; doğrudan mesajlar sohbet katılımcılarıyla paylaşılır. Özel çalışma notların yalnızca sana görünür. Yeni sohbetler varsayılan olarak kabul edilmesi gereken isteklerdir. Kullanıcıları engelleyebilir ve uygunsuz davranışları bildirebilirsin. Taciz, nefret söylemi ve uygunsuz içerik yasaktır. Eğitmen onayı akademik yeterlilik veya okul kimliği garantisi değildir.")
            section("AI özellikleri ve veri paylaşımı",AIPrivacy.disclosure+"\n\n"+AIPrivacy.excluded+"\n\n"+AIPrivacy.choice)
            Text("Genel koşulları kabul etmek AI paylaşım izni vermez. İlk AI isteğinde ayrı bir izin ekranı gösterilir. AI geri bildirimi hata içerebilir; resmî sınav sonucu veya akredite eğitim belgesi değildir. Gönderilen içeriğin işlenmesi ve saklanması, ilgili sağlayıcının kurallarına da tabidir.").font(.subheadline).foregroundStyle(.secondary)
            VStack(alignment:.leading,spacing:6){Link("OpenRouter gizlilik politikası",destination:URL(string:"https://openrouter.ai/privacy")!);Link("AI sağlayıcılarının veri politikaları",destination:URL(string:"https://openrouter.ai/docs/guides/privacy/provider-logging")!);Link("Clerk gizlilik politikası",destination:URL(string:"https://clerk.com/legal/privacy")!)}.font(.subheadline).buttonStyle(.plain)
            section("Kamera, mikrofon ve fotoğraflar","İzinler yalnızca ilgili özelliği başlattığında istenir. Fotoğraf seçici yalnızca seçtiğin görselleri paylaşır. Sesli ve görüntülü aramalar aynı yerel ağda, uygulama açıkken çalışır. Bunlar acil arama hizmeti değildir. Bildirim veya takip izni kullanmak temel öğrenme özellikleri için zorunlu değildir.")
            section("Saklama, kontrol ve silme","Hesap, öğrenme, başvuru, rezervasyon ve mesaj verilerin PeerUp veritabanında saklanır. Bu kayıtlar hesabını silene kadar tutulur. Gizlilik ve güvenlik ekranından verilerini dışa aktarabilir, paylaşım iznini geri alabilir veya hesabını ve ilişkili uygulama kayıtlarını silebilirsin. Clerk hesabı silme adımı tamamlanamazsa uygulama yeniden denemene izin verir. Önceden paylaştığın dosyalar, başkalarının aldığı kopyalar ve üçüncü tarafların saklama politikaları bu işlemin kapsamı dışındadır. Önceden oluşturulmuş yedeklerdeki kayıtlar, çevrim içi hesabını sildiğinde anında kaldırılmaz.")
            section("Hizmet kapsamı","PeerUp birlikte öğrenme ve eğitim amaçlıdır. Katılım belgeleri akademik diploma veya bağımsız yeterlilik belgesi değildir. Uygulama reklam takibi yapmaz; Firebase Analytics etkin değildir. PeerUp, 13 yaş ve üzerindeki kullanıcılar içindir. Toplulukta herkese saygılı davran ve yalnızca paylaşma hakkına sahip olduğun içerikleri yükle.")
        }.padding(24).frame(maxWidth:720).frame(maxWidth:.infinity)}.background(Theme.canvas).navigationTitle("Koşullar ve gizlilik").navigationBarTitleDisplayMode(.inline)
    }
    private func section(_ title:String,_ text:String)->some View {VStack(alignment:.leading,spacing:10){Text(title).font(.title3.bold());Text(text).font(.subheadline).foregroundStyle(.secondary).lineSpacing(4).fixedSize(horizontal:false,vertical:true)}}
}
struct PrivacyView:View {
    @Environment(AppStore.self)private var store
    @State private var remove=false
    @State private var exportURL:URL?
    @State private var exporting=false
    @State private var error:String?
    @State private var aiAllowed=false
    @State private var aiPermission=AIPermissionGate()
    @State private var permissionNotice=false
    var body:some View {
        AppList{
            AppSection{HStack(spacing:15){Image(systemName:"hand.raised.fill").font(.title2).foregroundStyle(Theme.blue).frame(width:54,height:54).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:18));VStack(alignment:.leading,spacing:5){Text("Kontrol sende.").font(.title3.bold());Text("Ne paylaştığını ve ne sakladığını seç.").font(.subheadline).foregroundStyle(.secondary)}};NavigationLink{PrivacyText()}label:{SettingsRow(icon:"doc.text",title:"Koşullar ve gizlilik",detail:"Hangi veriyi, neden kullanıyoruz?")}}
            AppSection("AI paylaşım tercihin"){
                HStack{Label(aiAllowed ? "İzin verildi":"Paylaşım kapalı",systemImage:aiAllowed ? "checkmark.shield":"lock.shield").font(.headline);Spacer();Circle().fill(aiAllowed ? Theme.blue:Color.secondary.opacity(0.4)).frame(width:8,height:8).accessibilityHidden(true)}
                Text("Öğrenme içeriğin yalnızca AI özelliğini kullanmayı seçtiğinde OpenRouter ve model sağlayıcısına gönderilir. Bu tercih bu cihazdaki hesabına aittir.").font(.subheadline).foregroundStyle(.secondary)
                Button{if aiAllowed{AIPrivacy.set(false,scope:AIPrivacy.scope(store));aiAllowed=false;permissionNotice=true}else{Task{aiAllowed=await aiPermission.request(for:store);permissionNotice=false}}}label:{Text(aiAllowed ? "İzni geri al":"Paylaşım seçeneklerini incele").font(.subheadline.weight(.semibold)).frame(maxWidth:.infinity,minHeight:48).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:16))}.accessibilityIdentifier("privacy.ai-permission")
                if permissionNotice{Label("İznin geri alındı. Yeni AI isteği öncesinde tekrar soracağız.",systemImage:"checkmark.circle").font(.caption).foregroundStyle(.secondary)}
            }
            AppSection("Verilerin"){
                Button{Task{await exportData()}}label:{HStack{SettingsRow(icon:"square.and.arrow.up",title:exporting ? "Dosyan hazırlanıyor…":"Verilerimi dışa aktar",detail:"Hesabının bir kopyasını al");if exporting{AppProgress()}}}.disabled(exporting).accessibilityIdentifier("privacy.export")
                if let url=exportURL{ShareLink(item:url){Label("Hazır dosyayı paylaş veya kaydet",systemImage:"doc.badge.arrow.up").font(.subheadline.weight(.semibold)).frame(minHeight:44)}}
                Divider();Button{remove=true}label:{SettingsRow(icon:"trash",title:"Hesabımı sil",detail:"Hesabını ve ilişkili uygulama verilerini sil",destructive:true)}.disabled(store.isBusy)
            }
            AppSection("Engellediğin kişiler"){
                if store.data.blockedPeers.isEmpty{Label("Engellenmiş kişi yok",systemImage:"person.crop.circle.badge.checkmark").font(.subheadline).foregroundStyle(.secondary)}
                ForEach(store.data.blockedPeers,id:\.self){id in HStack{Text("Engellenmiş hesap");Spacer();Button("Engeli kaldır"){Task{await store.unblock(id)}}.font(.subheadline.weight(.semibold)).frame(minHeight:44).disabled(store.isBusy)}}
            }
            if let error{Label(error,systemImage:"exclamationmark.circle").font(.subheadline).foregroundStyle(.red)}
            Text("Gizlilik bir ayar değil, bir tercih hakkı.").font(.caption).foregroundStyle(.secondary).frame(maxWidth:.infinity).padding(.vertical,8).layoutAuditID("last.privacy")
        }.aiPermissionPrompt(aiPermission).navigationTitle("Gizlilik ve güvenlik").navigationBarTitleDisplayMode(.inline)
        .onAppear{aiAllowed=AIPrivacy.allowed(AIPrivacy.scope(store))}
        .sensoryFeedback(.selection,trigger:aiAllowed)
        .alert("Hesabın silinsin mi?",isPresented:$remove){Button("Vazgeç",role:.cancel){};Button("Hesabımı sil",role:.destructive){Task{_=await store.deleteAccount()}}}message:{Text("Hesabın, başvurun, oturumların, notların ve mesajların silinir. Bu işlem geri alınamaz.")}
    }
    private func exportData() async {guard !exporting else{return};exporting=true;error=nil;defer{exporting=false};do{exportURL=try await store.exportURL()}catch is CancellationError{}catch{self.error=error.localizedDescription}}
}
struct ReportView:View{
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    var peerName:String
    var peerID:String
    @State private var reason="Uygunsuz davranış"
    @State private var detail=""
    @State private var submitted=false
    init(peerName:String,peerID:String,initialSubmitted:Bool=false){self.peerName=peerName;self.peerID=peerID;_submitted=State(initialValue:initialSubmitted)}
    var body:some View{NavigationStack{AppForm{if submitted{AppSection{StatePanel(kind:.success,title:"Bildirimin alındı",message:"Koordinatör, bildirimi yönetim panelinde inceleyebilir.")}}else{AppSection{Text("\(peerName) ile öğrenme deneyimin hakkında.")};AppChoiceField("Neden",selection:$reason,options:["Uygunsuz davranış","Oturuma katılmama","Teknik sorun","Diğer"]);TextField("Açıklama",text:$detail,axis:.vertical).lineLimit(4...8);PrimaryButton(title:store.isBusy ? "Gönderiliyor…":"Bildirimi gönder"){Task{submitted=await store.report(peerID:peerID,reason:reason,detail:detail)}}.disabled(store.isBusy)}}.navigationTitle("Sorun bildir").navigationBarTitleDisplayMode(.inline).toolbar{ToolbarItem(placement:.confirmationAction){Button("Bitti"){dismiss()}}}}}
}
