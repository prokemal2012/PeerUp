import SwiftUI

/// Clerk owns authentication. These steps create only the student's learning profile.
struct OnboardingView:View {
    @Environment(AppStore.self) private var store
    @Environment(\.peerReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var step=0
    @State private var profile:StudentProfile={var p=StudentProfile();p.needs=[];p.offers=[];p.topic="";p.days=[];return p}()
    @State private var ageText=""
    @State private var accepted=false
    @State private var intent="Destek al"
    @State private var error=""
    @State private var checkingUsername=false
    @State private var verifiedUsername:String?
    @State private var returnToReview=false
    @State private var showPrivacy=false
    @State private var startTime=Self.defaultTime(hour:16)
    @State private var endTime=Self.defaultTime(hour:18)
    @State private var selectionCount=0
    @State private var showAllSubjects=false
    @FocusState private var focus:Input?
    private enum Input:Hashable{case username,fullName,age,topic}
    private let titles=["","Sana nasıl ulaşalım?","Biraz seni tanıyalım","Ne öğrenmek istersin?","Sana uygun bir hedef","Ne zaman uygunsun?","Hazırsan başlayalım"]
    // Start with the learner’s goal. Account details follow once the purpose is clear.
    private let stepOrder=[0,3,4,1,2,5,6]
    private var position:Int{stepOrder.firstIndex(of:step) ?? 0}
    private let subtitles=["","Arkadaşların seni bu adla bulacak.","Adın ve yaşın aramızda kalır.","Bir alan seç. İlk adımı birlikte atalım.","Küçük bir hedef, güzel bir başlangıç.","Birlikte çalışmak için zamanını seçelim.","Seçimlerin hazır. İyi bir başlangıç olacak."]
    private let labels=["","Profilin","Seni tanıyalım","İlgi alanların","Hedefin","Zamanın","Son kontrol"]
    init(){
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--onboarding-preview") || GalleryFixture.page?.hasPrefix("onboarding-")==true {
            let pages=["onboarding-intro":0,"onboarding-username":1,"onboarding-error":1,"onboarding-account":2,"onboarding-subjects":3,"onboarding-goal":4,"onboarding-availability":5,"onboarding-review":6]
            _step=State(initialValue:pages[GalleryFixture.page ?? ""] ?? 3)
            var p=StudentProfile();p.name="Zeynep";p.realName="Zeynep Yılmaz";p.username="zeynep_ogreniyor";p.age=16;p.needs=["Matematik","Fizik"];p.offers=[]
            _profile=State(initialValue:p);_ageText=State(initialValue:"16")
            if GalleryFixture.page=="onboarding-error"{_error=State(initialValue:"Bu kullanıcı adı alınmış. Sonuna sana özel bir şey eklemeyi deneyebilirsin.")}
        }
        #endif
    }
    private var busy:Bool{store.isBusy || checkingUsername}
    var body:some View {
        NavigationStack {
            VStack(spacing:0){
                if step>0{progressHeader}
                ScrollViewReader{proxy in
                    ScrollView {
                        VStack(alignment:.leading,spacing:24){
                            Color.clear.frame(height:1).id("onboarding-top")
                            if step==0{welcome}else{
                                stepHeading
                                if !error.isEmpty{Label(error,systemImage:"exclamationmark.circle.fill").font(.subheadline).foregroundStyle(.red).padding(14).frame(maxWidth:.infinity,alignment:.leading).background(Color.red.opacity(0.06),in:RoundedRectangle(cornerRadius:16)).accessibilityLabel("Hata: "+error).accessibilityIdentifier("onboarding.error")}
                                Group{switch step{case 1:publicIdentity;case 2:privateIdentity;case 3:interests;case 4:goalFields;case 5:availability;default:review}}
                            }
                            Color.clear.frame(height:1).layoutAuditID("last.onboarding")
                        }.padding(.horizontal,24).padding(.top,step==0 ? 20:12).padding(.bottom,24).frame(maxWidth:560).frame(maxWidth:.infinity).disabled(busy).id(step)
                            .transition(.opacity.combined(with:.offset(x:reduceMotion ? 0:12)))
                    }.scrollDismissesKeyboard(.interactively).scrollIndicators(.hidden)
                        .onChange(of:step){_,_ in proxy.scrollTo("onboarding-top",anchor:.top)}
                        .onChange(of:error){_,value in if !value.isEmpty{withAnimation(reduceMotion ? nil:.easeOut(duration:0.2)){proxy.scrollTo("onboarding-top",anchor:.top)}}}
                }
            }.background(OnboardingPalette.background).toolbar(.hidden,for:.navigationBar)
                .safeAreaInset(edge:.bottom,spacing:0){footer}
                .toolbar{ToolbarItemGroup(placement:.keyboard){Spacer();Button("Bitti"){focus=nil}}}
                .sensoryFeedback(.selection,trigger:selectionCount)
                .sensoryFeedback(.success,trigger:step==6)
                .sheet(isPresented:$showPrivacy){NavigationStack{PrivacyText().toolbar{ToolbarItem(placement:.confirmationAction){Button("Bitti"){showPrivacy=false}}}}}
                .environment(\.colorScheme,.light).tint(Theme.blue)
        }
    }
    private var progressHeader:some View {
        VStack(spacing:8){
            HStack(spacing:14){
                Button{if returnToReview{returnToReview=false;move(to:6)}else{move(to:stepOrder[max(0,position-1)])}}label:{Image(systemName:returnToReview ? "xmark":"chevron.left").font(.body.weight(.semibold)).frame(width:44,height:44).background(Theme.canvas,in:Circle())}.buttonStyle(PressButtonStyle()).accessibilityLabel(returnToReview ? "Son kontrole dön":"Önceki adım").disabled(busy)
                VStack(alignment:.leading,spacing:7){
                    HStack{Text(labels[step]).font(.caption.weight(.semibold));Spacer();Text("\(position) / 6").font(.caption).monospacedDigit().foregroundStyle(.secondary)}
                    GeometryReader{g in ZStack(alignment:.leading){Capsule().fill(Color.primary.opacity(0.07));Capsule().fill(Theme.blue).frame(width:g.size.width*Double(position)/6)}}.frame(height:8).animation(reduceMotion ? nil:PeerMotion.transition,value:step).accessibilityLabel("Profil oluşturma").accessibilityValue("6 adımdan \(position)")
                }.accessibilityElement(children:.combine)
            }.foregroundStyle(.primary)
        }.padding(.horizontal,20).padding(.vertical,8).frame(maxWidth:600).frame(maxWidth:.infinity).layoutAuditID("onboarding.progress")
    }
    private var stepHeading:some View {
        VStack(alignment:.leading,spacing:24){
            HStack(alignment:.center,spacing:12){PipImage(size:72,pose:PipPose.onboarding(step));PipSpeech(text:subtitles[step])}
            Text(titles[step]).font(.largeTitle.weight(.bold)).tracking(-0.6).fixedSize(horizontal:false,vertical:true)
        }.layoutAuditID("onboarding.heading")
    }
    private var canContinue:Bool {
        switch step{case 1:return OnboardingProfilePolicy.validUsername(profile.username);case 2:return OnboardingProfilePolicy.validFullName(profile.realName) && OnboardingProfilePolicy.validAge(Int(ageText));case 3:return !profile.needs.isEmpty || !profile.offers.isEmpty;case 5:return !profile.days.isEmpty && endTime>startTime;case 6:return accepted;default:return true}
    }
    private var footerHint:String {
        if returnToReview{return "Diğer seçimlerin olduğu gibi kalır."}
        switch step{case 0:return "Learn together, Rise together";case 1:return "Giriş hesabın değişmez. Bu, herkese açık profil adın.";case 2:return "13 yaş ve üzeri için. Adın ve yaşın özel kalır.";case 3:return profile.needs.isEmpty && profile.offers.isEmpty ? "Bir veya birkaç alan seçebilirsin.":"\(profile.needs.count+profile.offers.count) alan seçildi. Sonra değiştirebilirsin.";case 5:return "En az bir gün ve geçerli bir saat aralığı seç.";case 6:return "Profilini daha sonra da düzenleyebilirsin.";default:return "Her zaman kendi hızında."}
    }
    private var footer:some View {
        BottomActionBar{
            VStack(spacing:8){
                PrimaryButton(title:checkingUsername ? "Kullanıcı adı kontrol ediliyor…":store.isBusy ? "Profilin kaydediliyor…":returnToReview ? "Değişiklikleri kaydet":step==0 ? "Birlikte başlayalım":step==6 ? "Öğrenmeye başla":"Devam et",icon:step==6 ? "checkmark":"arrow.right",isLoading:busy){Task{await next()}}.disabled(!canContinue || busy).accessibilityIdentifier("onboarding.continue").layoutAuditID("action.onboarding")
                Text(footerHint).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
            }.frame(maxWidth:520).frame(maxWidth:.infinity)
        }
    }
    private var welcome:some View {
        VStack(spacing:24){
            Text("PeerUp").font(.title3.weight(.semibold)).padding(.top,12)
            PipImage(size:typeSize.isAccessibilitySize ? 140:192,pose:.hello).padding(.vertical,16)
            PipSpeech(text:"Ben Pip. Sana uygun bir öğrenme yolu bulalım.",tailTop:true).frame(maxWidth:340)
            Text("Her büyük yol,\nbir küçük adımla başlar").font(.largeTitle.weight(.bold)).tracking(-0.6).multilineTextAlignment(.center)
            Text("Birkaç kısa soru. Sana göre bir başlangıç.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.frame(maxWidth:.infinity).padding(.bottom,12)
    }
    private var publicIdentity:some View {
        VStack(alignment:.leading,spacing:18){
            field("Kullanıcı adın"){
                HStack(spacing:8){Text("@").foregroundStyle(.secondary);TextField("ornek_ogrenci",text:$profile.username).textInputAutocapitalization(.never).autocorrectionDisabled().textContentType(.nickname).focused($focus,equals:.username).submitLabel(.continue).onSubmit{Task{await next()}}.accessibilityIdentifier("onboarding.username")}
            }
            Text("3–24 karakter. Harfle başla; a–z, rakam ve alt çizgi kullan.").font(.caption).foregroundStyle(.secondary)
            if !profile.username.isEmpty && !OnboardingProfilePolicy.validUsername(profile.username){Label("Boşluk ve Türkçe karakter kullanmadan bir ad seç.",systemImage:"info.circle").font(.caption).foregroundStyle(.secondary)}
            HStack(spacing:14){Image(systemName:"person.crop.circle.fill").font(.system(size:38)).foregroundStyle(Theme.blue.opacity(0.7));VStack(alignment:.leading,spacing:4){Text("Profilinde böyle görünecek").font(.caption).foregroundStyle(.secondary);Text("@"+OnboardingProfilePolicy.username(profile.username)).font(.headline).lineLimit(2).truncationMode(.middle)}}.padding(18).frame(maxWidth:.infinity,alignment:.leading).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:20))
            Label("Kullanıcı adın herkese açık olur. E-posta adresin paylaşılmaz.",systemImage:"eye").font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }
    private var privateIdentity:some View {
        VStack(alignment:.leading,spacing:18){
            field("Resmî tam adın"){
                TextField("Kimliğindeki adın ve soyadın",text:$profile.realName).textContentType(.name).textInputAutocapitalization(.words).autocorrectionDisabled().focused($focus,equals:.fullName).submitLabel(.next).onSubmit{focus = .age}.accessibilityIdentifier("onboarding.legal-name")
            }
            Text("Varsa diğer adlarını da yaz. Tam adın herkese açık profilinde görünmez.").font(.caption).foregroundStyle(.secondary)
            field("Yaşın"){
                TextField("Örn. 16",text:$ageText).keyboardType(.numberPad).focused($focus,equals:.age).onChange(of:ageText){_,value in ageText=String(value.filter{("0"..."9").contains(String($0))}.prefix(3))}.accessibilityIdentifier("onboarding.age")
            }
            if !ageText.isEmpty && !OnboardingProfilePolicy.validAge(Int(ageText)){Text("PeerUp’a katılmak için yaşın 13–99 arasında olmalı.").font(.caption).foregroundStyle(.red)}
            Label("Adının ilk kısmıyla sana hitap edeceğiz. Resmî tam adın ve yaşın diğer kullanıcılara gösterilmez.",systemImage:"lock.shield").font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true).padding(18).background(Theme.canvas,in:RoundedRectangle(cornerRadius:20))
        }
    }
    private var interests:some View {
        VStack(alignment:.leading,spacing:20){
            HStack(spacing:4){intentButton("Öğrenmek",icon:"book.closed",value:"Destek al");intentButton("Paylaşmak",icon:"person.2",value:"Destek ver")}.padding(4).background(Theme.canvas,in:RoundedRectangle(cornerRadius:14))
            VStack(spacing:12){ForEach(showAllSubjects ? allSubjects:Array(allSubjects.prefix(4))+["İngilizce","Bilgisayar"],id:\.self){subject in
                let chosen=(intent=="Destek al" ? profile.needs:profile.offers).contains(subject)
                choiceRow(subject,icon:subjectIcon(subject),selected:chosen){toggleSubject(subject)}
            }}
            Button{withAnimation(reduceMotion ? nil:PeerMotion.transition){showAllSubjects.toggle()}}label:{HStack{Text(showAllSubjects ? "Daha az göster":"Diğer dersleri göster");Image(systemName:showAllSubjects ? "chevron.up":"chevron.down").font(.caption.weight(.semibold))}.font(.subheadline.weight(.medium)).frame(maxWidth:.infinity,minHeight:44)}.buttonStyle(PressButtonStyle())
        }
    }
    private func intentButton(_ title:String,icon:String,value:String)->some View{
        let selected=intent==value
        return Button{withAnimation(reduceMotion ? nil:PeerMotion.feedback){intent=value;selectionCount+=1}}label:{Label(title,systemImage:icon).font(.subheadline.weight(.semibold)).padding(.vertical,12).frame(maxWidth:.infinity).foregroundStyle(selected ? Color.primary:Color.secondary).background(selected ? Color.white:Color.clear,in:RoundedRectangle(cornerRadius:10)).shadow(color:.black.opacity(selected ? 0.04:0),radius:2,y:1)}.buttonStyle(PressButtonStyle()).accessibilityAddTraits(selected ? .isSelected:[])
    }
    private func choiceRow(_ title:String,detail:String?=nil,icon:String,selected:Bool,action:@escaping()->Void)->some View{
        Button(action:action){
            Group{if typeSize.isAccessibilitySize{
                VStack(alignment:.leading,spacing:14){HStack{choiceIcon(icon,selected:selected);Spacer();choiceMark(selected)};choiceLabel(title,detail:detail)}
            }else{HStack(spacing:16){choiceIcon(icon,selected:selected);choiceLabel(title,detail:detail);Spacer(minLength:4);choiceMark(selected)}}}
                .padding(18).frame(maxWidth:.infinity,minHeight:64,alignment:.leading).foregroundStyle(.primary)
                .background(selected ? Theme.accentSurface:Color.white,in:RoundedRectangle(cornerRadius:16))
                .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(selected ? Theme.blue:Color.primary.opacity(0.12),lineWidth:selected ? 1.5:1))
        }.buttonStyle(PressButtonStyle()).accessibilityLabel(title).accessibilityHint(detail ?? "").accessibilityAddTraits(selected ? .isSelected:[])
    }
    private func choiceLabel(_ title:String,detail:String?)->some View{
        VStack(alignment:.leading,spacing:5){Text(title).font(.body.weight(.semibold)).fixedSize(horizontal:false,vertical:true);if let detail{Text(detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}}.frame(maxWidth:.infinity,alignment:.leading)
    }
    private func choiceIcon(_ icon:String,selected:Bool)->some View{Image(systemName:icon).font(.system(size:22,weight:.medium)).frame(width:30).foregroundStyle(selected ? Theme.blue:Color.secondary).accessibilityHidden(true)}
    private func choiceMark(_ selected:Bool)->some View{Image(systemName:selected ? "checkmark.circle.fill":"circle").font(.title3).foregroundStyle(selected ? Theme.blue:Color(uiColor:.tertiaryLabel)).accessibilityHidden(true)}

    private var goalFields:some View {
        VStack(alignment:.leading,spacing:20){
            Text("Haftada kaç oturumla başlayalım?").font(.subheadline).foregroundStyle(.secondary)
            VStack(spacing:12){
                choiceRow("Haftada 1 oturum",detail:"Sakin bir başlangıç",icon:"leaf",selected:profile.preferredGoal==1){profile.preferredGoal=1;selectionCount+=1}
                choiceRow("Haftada 2 oturum",detail:"Düzenli, küçük adımlar",icon:"calendar",selected:profile.preferredGoal==2){profile.preferredGoal=2;selectionCount+=1}
                choiceRow("Haftada 4 oturum",detail:"Biraz daha yoğun",icon:"bolt",selected:profile.preferredGoal==4){profile.preferredGoal=4;selectionCount+=1}
            }
            AppDisclosure("Öğrenme tercihlerini ayarla"){
                VStack(alignment:.leading,spacing:18){
                    field("Sınıf düzeyin"){AppChoiceField("Sınıf",selection:$profile.grade,options:Array(9...12),segments:true,label:{"\($0). sınıf"})}
                    field("İlk konun · isteğe bağlı"){TextField("Örn. Fonksiyonlar",text:$profile.topic).focused($focus,equals:.topic)}
                    AppChoiceField("Nasıl daha iyi öğreniyorsun?",selection:$profile.learningStyle,options:["Görerek","Dinleyerek","Birlikte çözerek","Anlatarak"])
                    AppChoiceField("Oturum süresi",selection:$profile.preferredMinutes,options:[30,45,60],label:{"\($0) dakika"})
                    AppStepper("Haftada \(profile.preferredGoal) oturum",value:$profile.preferredGoal,in:1...10)
                }
            }
            Text("İstediğin zaman değiştirebilirsin. Kaçırdığın bir gün ilerlemeni silmez.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private var availability:some View {
        VStack(alignment:.leading,spacing:20){Text("Uygun günlerin").font(.headline);LazyVGrid(columns:[GridItem(.adaptive(minimum:typeSize.isAccessibilitySize ? 90:60))],spacing:10){ForEach(weekDays,id:\.self){day in Button{withAnimation(reduceMotion ? nil:.snappy(duration:0.2)){if profile.days.contains(day){profile.days.removeAll{$0==day}}else{profile.days.append(day)}};selectionCount+=1}label:{Text(day).font(.subheadline.weight(.medium)).frame(maxWidth:.infinity,minHeight:50).foregroundStyle(profile.days.contains(day) ? Color.white:Color.primary).background(profile.days.contains(day) ? Theme.blue:Theme.canvas,in:RoundedRectangle(cornerRadius:16))}.buttonStyle(PressButtonStyle()).accessibilityAddTraits(profile.days.contains(day) ? .isSelected:[])}}
            VStack(spacing:14){AppDateField("Başlangıç",selection:$startTime,displayedComponents:.hourAndMinute);Divider();AppDateField("Bitiş",selection:$endTime,displayedComponents:.hourAndMinute)}.environment(\.timeZone,TimeZone(identifier:"Europe/Istanbul")!).padding(18).background(Theme.canvas,in:RoundedRectangle(cornerRadius:22))
            if endTime<=startTime{Label("Bitiş saati başlangıçtan sonra olmalı.",systemImage:"clock.badge.exclamationmark").font(.caption).foregroundStyle(.red)}
            AppDisclosure("Çalışma biçimini değiştir"){AppChoiceField("Biçim",selection:$profile.format,options:["Çevrim içi","Okulda","Her ikisi de"])}
            Label("Saatler İstanbul saatine göredir. Bunlar müsaitlik tercihlerin; henüz bir oturum ayırtmıyorsun.",systemImage:"clock").font(.caption).foregroundStyle(.secondary)
        }
    }
    private var review:some View {
        VStack(alignment:.leading,spacing:18){
            reviewRow("Profilin",detail:"\(profile.name) · @\(profile.username)",icon:"person.crop.circle",step:1)
            reviewRow("Özel bilgilerin",detail:"Resmî adın ve yaşın eklendi · yalnızca sana görünür",icon:"lock.shield",step:2)
            reviewRow("İlgi alanların",detail:([profile.needs.isEmpty ? nil:"Öğren: "+profile.needs.joined(separator:", "),profile.offers.isEmpty ? nil:"Paylaş: "+profile.offers.joined(separator:", ")].compactMap{$0}).joined(separator:"\n"),icon:"book.closed",step:3)
            reviewRow("Hedefin",detail:"\(profile.grade). sınıf · haftada \(profile.preferredGoal) oturum\n\(profile.learningStyle) · \(profile.preferredMinutes) dakika",icon:"scope",step:4)
            reviewRow("Zamanın",detail:"\(profile.days.joined(separator:" · "))\n\(profile.start)–\(profile.end) · \(profile.format)",icon:"calendar",step:5)
            AppToggle("Koşulları ve gizlilik açıklamasını kabul ediyorum.",isOn:$accepted).font(.subheadline).accessibilityIdentifier("onboarding.terms")
            Button("Koşulları ve gizliliği oku"){showPrivacy=true}.font(.subheadline.weight(.semibold)).frame(minHeight:44)
            Text("AI özellikleri isteğe bağlıdır. İçeriğinin OpenRouter ve model sağlayıcısıyla paylaşılması ilk kullanımda ayrıca sorulur.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }
    private func reviewRow(_ title:String,detail:String,icon:String,step:Int)->some View {
        Button{returnToReview=true;move(to:step)}label:{HStack(alignment:.top,spacing:12){Image(systemName:icon).font(.title3).foregroundStyle(Theme.blue).frame(width:26);VStack(alignment:.leading,spacing:6){Text(title).font(.subheadline.weight(.semibold));Text(detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)};Spacer(minLength:0);Image(systemName:"pencil").font(.caption).foregroundStyle(.secondary)}.padding(18).frame(maxWidth:.infinity,alignment:.leading).background(Theme.canvas,in:RoundedRectangle(cornerRadius:20))}.buttonStyle(PressButtonStyle()).foregroundStyle(.primary).accessibilityHint("Düzenlemek için çift dokun")
    }
    private func field<C:View>(_ title:String,@ViewBuilder content:()->C)->some View{VStack(alignment:.leading,spacing:9){Text(title).font(.subheadline.weight(.semibold));content().font(.body).padding(16).frame(maxWidth:.infinity,minHeight:54,alignment:.leading).background(Theme.canvas,in:RoundedRectangle(cornerRadius:16))}}
    private func move(to value:Int){focus=nil;error="";withAnimation(reduceMotion ? nil:PeerMotion.transition){step=value}}
    private func toggleSubject(_ subject:String){withAnimation(reduceMotion ? nil:.snappy(duration:0.18)){if intent=="Destek al"{if profile.needs.contains(subject){profile.needs.removeAll{$0==subject}}else{profile.needs.append(subject)}}else{if profile.offers.contains(subject){profile.offers.removeAll{$0==subject}}else{profile.offers.append(subject)}}};selectionCount+=1}
    private func subjectIcon(_ s:String)->String{switch s{case "Matematik":return "function";case "Fizik":return "atom";case "Kimya":return "flask";case "Biyoloji":return "leaf";case "Tarih":return "building.columns";case "Coğrafya":return "globe.europe.africa";case "Bilgisayar":return "desktopcomputer";case "İngilizce","Fransızca":return "bubble.left.and.bubble.right";default:return "book.closed"}}
    private static func defaultTime(hour:Int)->Date{var cal=Calendar.current;cal.timeZone=TimeZone(identifier:"Europe/Istanbul")!;return cal.date(bySettingHour:hour,minute:0,second:0,of:Date()) ?? Date()}
    @MainActor private func next() async {
        guard !busy,canContinue else{return};focus=nil;error=""
        if step==1 {
            profile.username=OnboardingProfilePolicy.username(profile.username)
            if verifiedUsername != profile.username {
                let checkedName=profile.username
                checkingUsername=true;defer{checkingUsername=false}
                do{let available=try await store.usernameAvailable(checkedName);guard profile.username==checkedName else{return};guard available else{error="Bu kullanıcı adı alınmış. Başka bir tane deneyelim.";return};verifiedUsername=checkedName}
                catch is CancellationError{return}catch{self.error=error.localizedDescription;return}
            }
        }
        if step==2{profile.realName=OnboardingProfilePolicy.fullName(profile.realName);profile.name=String(profile.realName.split(separator:" ").first.map(String.init)?.prefix(30) ?? "");profile.age=Int(ageText)}
        if step==5{let f=DateFormatter();f.dateFormat="HH:mm";f.timeZone=TimeZone(identifier:"Europe/Istanbul");profile.start=f.string(from:startTime);profile.end=f.string(from:endTime)}
        if step==6 {
            if store.isScreenshotPreview{return}
            let success=await store.register(email:"",password:"",profile:profile)
            if !success {
                let message=store.actionError ?? "Profilin kaydedilemedi. Bağlantını kontrol edip yeniden dene.";store.actionError=nil
                if store.enrollmentErrorCode==409{verifiedUsername=nil;returnToReview=true;move(to:1)}
                error=message
            }
        }else if returnToReview{returnToReview=false;move(to:6)}else{move(to:stepOrder[min(stepOrder.count-1,position+1)])}
    }
}
struct PressButtonStyle:ButtonStyle {
    @Environment(\.peerReduceMotion) private var reduceMotion
    func makeBody(configuration:Configuration)->some View{configuration.label.scaleEffect(configuration.isPressed && !reduceMotion ? 0.98:1).brightness(configuration.isPressed ? -0.025:0).animation(reduceMotion ? nil:PeerMotion.feedback,value:configuration.isPressed)}
}
struct LearningIllustration:View {
    var compact=false
    var body:some View {HStack(spacing:18){PipIllustration(size:compact ? 100:165);if !compact{VStack(alignment:.leading,spacing:10){Text("Pip ile\nbir merak daha.").font(.title2.weight(.bold));Text("Küçük adımlar.\nBirlikte yüksel.").font(.caption).foregroundStyle(.secondary)}}}.frame(maxWidth:.infinity,maxHeight:.infinity).padding(18).background(Theme.blue.opacity(0.25),in:RoundedRectangle(cornerRadius:34)).accessibilityElement(children:.combine)}
}

struct LoginView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var password = ""
    @State private var loginError:String?
    init(initialError:String?=nil){_loginError=State(initialValue:initialError)}
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 23) {
                Text("Tekrar hoş geldin.").font(.largeTitle.weight(.semibold))
                Text("Öğrenme yolculuğuna kaldığın yerden devam et.").foregroundStyle(.secondary)
                TextField("E-posta adresin", text: $email).textContentType(.emailAddress).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled().padding(16).background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
                SecureField("Parolan", text: $password).textContentType(.password).padding(16).background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
                if let loginError{Label(loginError,systemImage:"exclamationmark.circle").font(.subheadline).foregroundStyle(.red)}
                PrimaryButton(title: store.isBusy ? "Giriş yapılıyor…" : "Giriş yap") { Task { loginError=nil;if await store.login(email:email,password:password) { dismiss() }else{loginError=store.actionError;store.actionError=nil} } }.disabled(store.isBusy || email.isEmpty || password.isEmpty)
                Spacer()
            }.padding(24).navigationTitle("Giriş yap").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } } }
        }
    }
}
