import SwiftUI

struct EducatorAssessment:Codable,Sendable {
    var id:String;var subjects:[String];var expiresAt:String;var questions:[EducatorQuestion];var demoPrompt:String;var criteria:[String]
}
struct EducatorQuestion:Codable,Identifiable,Sendable {var id:String;var subject:String;var prompt:String;var options:[String]}
struct EducatorCriterion:Codable,Identifiable,Sendable {var id:String;var title:String;var score:Int;var outOf:Int;var feedback:String}
struct EducatorKnowledge:Codable,Sendable {var subject:String;var score:Int;var total:Int}
struct EducatorAIReview:Codable,Sendable {
    var status:String;var summary:String;var decision:String?;var criteria:[EducatorCriterion]?;var knowledge:[EducatorKnowledge]?;var strengths:[String]?;var improvements:[String]?;var reviewedAt:String?;var source:String?;var credential:Bool?
}
private struct AssessmentRequest:Encodable {var subjects:[String];var aiConsent:Bool}
private struct EducatorReviewRequest:Encodable {var applicationID:String;var aiConsent:Bool=true}

struct TutorApplyView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.dynamicTypeSize)private var typeSize
    @State private var step=1
    @State private var subjects:[String]=[]
    @State private var headline=""
    @State private var bio=""
    @State private var experience=""
    @State private var days:[String]=[]
    @State private var start="16:00"
    @State private var end="18:00"
    @State private var format="Çevrim içi"
    @State private var confirmed=false
    @State private var submitted=false
    @State private var aiPermission=AIPermissionGate()
    @State private var assessment:EducatorAssessment?
    @State private var answers:[Int]=[]
    @State private var demo=""
    @State private var busy=false
    @State private var phase="Konu kontrolün hazırlanıyor…"
    @State private var validation=""
    @State private var prefilled=false
    init(initialStep:Int=1,initialSubmitted:Bool=false){
        var previewStep=initialStep
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--layout-audit"),["educator-assessment","educator-demo"].contains(GalleryFixture.page ?? ""){previewStep=4}
        #endif
        _step=State(initialValue:previewStep);_submitted=State(initialValue:initialSubmitted)
        #if DEBUG
        if previewStep==4{_assessment=State(initialValue:EducatorFixtures.assessment);_answers=State(initialValue:Array(repeating:0,count:5));_demo=State(initialValue:EducatorFixtures.demo);_confirmed=State(initialValue:true)}
        if ["educator-assessment-error","educator-assessment-loading"].contains(GalleryFixture.page ?? ""){_assessment=State(initialValue:nil);_busy=State(initialValue:GalleryFixture.page=="educator-assessment-loading");_validation=State(initialValue:GalleryFixture.page=="educator-assessment-error" ? "Konu kontrolü oluşturulamadı. Tanıtımın ve öğretim örneğin duruyor; yeniden dene.":"")}
        if GalleryFixture.page=="educator-reviewing"{_busy=State(initialValue:true);_phase=State(initialValue:"Öğretim örneğini ikinci kez kontrol ediyorum…")}
        #endif
    }
    var body:some View {
        ScrollViewReader{proxy in AppForm {
            if let a=store.data.tutorApplication,a.status != "rejected"{statusSections(a)}
            else{
                introduction.id("application-top")
                switch step{case 1:subjectSection;case 2:profileSection;case 3:availabilitySection;default:assessmentSections}
                if !validation.isEmpty{AppSection{Label(validation,systemImage:"exclamationmark.circle").font(.subheadline).foregroundStyle(.red)}.id("application-error")}
                if busy{AppSection{HStack(spacing:14){AppProgress();VStack(alignment:.leading,spacing:6){Text(phase).font(.subheadline.weight(.semibold));Text("Biraz sürebilir. Yazdıkların bu ekranda korunur.").font(.caption).foregroundStyle(.secondary)}}}}
            }
        }
        .aiPermissionPrompt(aiPermission)
        .safeAreaInset(edge:.bottom,spacing:0){if store.data.tutorApplication==nil || store.data.tutorApplication?.status=="rejected"{footer}}
        .onChange(of:step){_,_ in withAnimation{proxy.scrollTo("application-top",anchor:.top)}}
        .onChange(of:validation){_,message in if !message.isEmpty{withAnimation{proxy.scrollTo("application-error",anchor:.bottom)}}}
        .scrollDismissesKeyboard(.interactively)
        .task{
            #if DEBUG
            if GalleryFixture.page=="educator-demo"{proxy.scrollTo("teaching-demo",anchor:.top)}
            #endif
        }}
        .navigationTitle("Eğitmen başvurusu").navigationBarTitleDisplayMode(.inline)
        .peerRefreshable{await store.refresh()}.onAppear{prefill()}
        .sensoryFeedback(.success,trigger:submitted)
    }
    private var introduction:some View {AppSection {
        HStack(spacing:16){PipIllustration(size:64,pose:.graduate);VStack(alignment:.leading,spacing:6){Text("Bildiğini kanada dönüştür.").font(.title2.bold());Text("\(step) / 4 · "+["Derslerin","Tanıtımın","Uygun zamanların","Öğretim kontrolün"][min(3,max(0,step-1))]).font(.caption).foregroundStyle(.secondary)}}
        AppProgress(value:Double(step),total:4).tint(Theme.blue)
        if let old=store.data.tutorApplication,old.status=="rejected"{Text(old.reviewNote).font(.subheadline).foregroundStyle(.secondary);if let report=old.aiReview{EducatorReviewCard(review:report)}}
    }}
    private var subjectSection:some View {AppSection{ForEach(allSubjects,id:\.self){s in
        AppToggle(s,isOn:Binding(get:{subjects.contains(s)},set:{on in if on{if subjects.count<3{subjects.append(s)}}else{subjects.removeAll{$0==s}};assessment=nil;answers=[]})).disabled(subjects.count>=3 && !subjects.contains(s))
    }}header:{Text("Hangi dersleri öğretebilirsin?")}footer:{Text("En fazla üç ders. Her biri için dört veya beş uygulama sorusu hazırlayacağız.")}}
    private var profileSection:some View {AppSection("Eğitmen profilin"){
        TextField("Kısa başlık",text:$headline).onChange(of:headline){_,v in if v.count>80{headline=String(v.prefix(80))}}
        TextField("Nasıl birlikte çalışırsın?",text:$bio,axis:.vertical).lineLimit(4...8).onChange(of:bio){_,v in if v.count>1500{bio=String(v.prefix(1500))}}
        TextField("Deneyimin ve paylaşabileceğin bilgiler",text:$experience,axis:.vertical).lineLimit(3...6).onChange(of:experience){_,v in if v.count>500{experience=String(v.prefix(500))}}
        NavigationLink("Profil fotoğrafını ve tanıtımını ekle",value:Route.profileStudio)
    }}
    private var availabilitySection:some View {Group{
        AppSection("Uygun zamanlar · İstanbul"){ForEach(weekDays,id:\.self){d in AppToggle(d,isOn:Binding(get:{days.contains(d)},set:{on in if on{days.append(d)}else{days.removeAll{$0==d}}}))};TextField("Başlangıç · HH:mm",text:$start);TextField("Bitiş · HH:mm",text:$end);AppChoiceField("Biçim",selection:$format,options:["Çevrim içi","Okulda","Her ikisi de"])}
        AppSection{AppToggle("Bilgilerim doğru. Saygılı ve güvenli bir öğrenme ortamı sunacağım.",isOn:$confirmed)}
    }}
    @ViewBuilder private var assessmentSections:some View {
        AppSection{Text("Bilmek. Açıklamak. Desteklemek.").font(.title2.bold());Text("AI önerisi için her derste en az %80 doğru ve dört öğretim ölçütünün her birinde en az 3/4 gerekir. Eğitmen erişimini koordinatör onaylar.").font(.subheadline).foregroundStyle(.secondary);AIDisclosureNote();Text("Profildeki adın, yaşın, fotoğrafın ve e-postan değerlendirmeye gönderilmez.").font(.caption).foregroundStyle(.secondary)}
        if let assessment {
            ForEach(Array(assessment.questions.enumerated()),id:\.element.id){i,q in AppSection{question(q,index:i)}header:{Text("\(i+1) / \(assessment.questions.count) · \(q.subject)")}}
            AppSection{Text(assessment.demoPrompt).font(.headline);TextField("Bir öğrenciye anlatır gibi yaz…",text:$demo,axis:.vertical).lineLimit(10...18).accessibilityIdentifier("application.demo").onChange(of:demo){_,v in if v.count>3000{demo=String(v.prefix(3000))}};Text("\(demo.count) / 3000 · En az 180 karakter").font(.caption).foregroundStyle(.secondary);ForEach(assessment.criteria,id:\.self){Label($0,systemImage:"checkmark.circle").font(.caption).foregroundStyle(.secondary)}}header:{Text("Küçük bir öğretim örneği")}footer:{Text("Bir örneği gerekçeleriyle çöz. Yaygın bir hatayı düzelt ve öğrenciye deneyeceği bir soru bırak.").layoutAuditID("last.application")}.id("teaching-demo")
        }else{AppSection{Label("Konu soruların sana özel hazırlanır.",systemImage:"doc.text.magnifyingglass");Text("Sorular ve cevapları bağımsız olarak kontrol edilir. Oluşturulan değerlendirme 24 saat geçerlidir.").font(.subheadline).foregroundStyle(.secondary)}}
    }
    private func question(_ q:EducatorQuestion,index:Int)->some View {VStack(alignment:.leading,spacing:12){Text(q.prompt).font(.headline);ForEach(q.options.indices,id:\.self){i in Button{answers[index]=i}label:{HStack(spacing:12){Text(["A","B","C","D"][i]).font(.caption.bold()).frame(width:27,height:27).background(answers[index]==i ? Theme.blue.opacity(0.12):Theme.canvas,in:Circle());Text(q.options[i]).frame(maxWidth:.infinity,alignment:.leading);Image(systemName:answers[index]==i ? "checkmark.circle.fill":"circle").foregroundStyle(answers[index]==i ? Theme.blue:.secondary)}.font(.subheadline).padding(13).foregroundStyle(.primary).background(answers[index]==i ? Theme.accentSurface:Color(uiColor:.systemBackground),in:RoundedRectangle(cornerRadius:15)).overlay(RoundedRectangle(cornerRadius:15).stroke(answers[index]==i ? Theme.blue:Color.black.opacity(0.07),lineWidth:answers[index]==i ? 1.5:1))}.buttonStyle(.plain).disabled(busy).accessibilityAddTraits(answers[index]==i ? .isSelected:[])}}}
    private var footer:some View {BottomActionBar{
        if !validation.isEmpty && !typeSize.isAccessibilitySize{Label(validation,systemImage:"exclamationmark.circle").font(.caption).foregroundStyle(.red).accessibilityIdentifier("application.validation")}
        if step==4 && !typeSize.isAccessibilitySize{Text(assessment==nil ? "Önce konu sorularını hazırlayacağız.":"\(answers.filter{$0>=0}.count)/\(answers.count) yanıt · Öğretim örneği: \(demo.trimmingCharacters(in:.whitespacesAndNewlines).count) karakter").font(.caption).foregroundStyle(.secondary)}
        PrimaryButton(title:busy ? "Hazırlanıyor…":step<4 ? "Devam et":assessment==nil ? "Konu kontrolünü oluştur":"Başvuruyu gönder",icon:"arrow.right",isLoading:busy){advance()}.disabled(store.isBusy || busy).accessibilityIdentifier("application.continue").layoutAuditID("action.application")
        if step>1{Button("Önceki adım"){step-=1;validation=""}.font(.subheadline).frame(minHeight:36).disabled(busy).accessibilityIdentifier("application.back")}
    }}
    @ViewBuilder private func statusSections(_ a:TutorApplication)->some View {
        AppSection{StatePanel(kind:a.status=="approved" ? .success:.pending,title:a.status=="approved" ? "Birine kanat olmaya hazırsın.":"Başvurun kaydedildi.",message:a.status=="approved" ? "Öğrenciler uygun zamanların için rezervasyon gönderebilir.":"AI ön kontrolün ve öğretim örneğin koordinatöre sunulur. Son karar ve gelişim adımların burada görünür.")}
        if busy{AppSection{AppProgress();Text(phase).font(.headline)}}
        if let report=a.aiReview{AppSection("Öğretim değerlendirmen"){EducatorReviewCard(review:report)}}
        if !validation.isEmpty{AppSection{Text(validation).font(.subheadline).foregroundStyle(.red)}}
        if a.status=="pending",a.assessmentID != nil, !busy, a.aiReview?.status != "completed"{AppSection{Button(a.aiReview?.status=="reviewing" ? "Durumu yenile":"AI incelemesini başlat"){Task{if a.aiReview?.status=="reviewing"{await store.refresh()}else{await runReview(a.id)}}}.disabled(store.isBusy)}}
        AppSection("Başvurun"){Text(a.headline).font(.headline);Text(a.subjects.joined(separator:" · "));Text(a.bio);Text(a.days.joined(separator:", ")+" · "+a.start+"–"+a.end);if a.aiReview==nil{Text(a.reviewNote.isEmpty ? "Koordinatör incelemesi bekleniyor.":a.reviewNote).foregroundStyle(.secondary)}}
        if a.status=="approved"{AppSection{NavigationLink("Eğitmen alanını aç",value:Route.tutorWorkspace)}}
    }
    private func prefill(){guard !prefilled else{return};prefilled=true;subjects=Array(store.data.profile.offers.prefix(3));days=store.data.profile.days;start=store.data.profile.start;end=store.data.profile.end;format=store.data.profile.format;if let a=store.data.tutorApplication,a.status=="rejected"{subjects=a.subjects;headline=a.headline;bio=a.bio;experience=a.experience;days=a.days;start=a.start;end=a.end;format=a.format;demo=a.teachingDemo ?? ""}}
    private func advance(){validation="";if step==1 && subjects.isEmpty{validation="En az bir ders seç.";return};if step==2 && [headline,bio,experience].contains(where:{$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}){validation="Başlık, çalışma yöntemi ve deneyimini tamamla.";return};if step==3 && (!confirmed || days.isEmpty || start>=end){validation="Uygun günlerini ve saatlerini seç; bilgilerini onayla.";return};if step<4{step+=1;return};if assessment==nil{Task{await generateAssessment()};return};guard answers.allSatisfy({$0>=0}),demo.trimmingCharacters(in:.whitespacesAndNewlines).count>=180 else{validation="Bütün soruları yanıtla ve en az 180 karakterlik öğretim örneğini tamamla.";return};Task{await submit()}}
    private func generateAssessment() async{busy=true;defer{busy=false};do{
        #if DEBUG
        if store.isScreenshotPreview{assessment=EducatorFixtures.assessment;answers=Array(repeating:-1,count:5);return}
        #endif
        assessment=try await AIJobs.perform(store,permission:aiPermission,path:"/ai/educator/assessment",body:APIClient.encoder.encode(AssessmentRequest(subjects:subjects,aiConsent:true)),onPhase:{phase=$0});answers=Array(repeating:-1,count:assessment?.questions.count ?? 0)}catch is CancellationError{}catch{validation=error.localizedDescription}}
    private func submit() async {guard let assessment else{return};
        #if DEBUG
        if store.isScreenshotPreview{var a=GalleryFixture.application;a.status="pending";a.aiReview=EducatorFixtures.qualified;store.data.tutorApplication=a;submitted=true;return}
        #endif
        guard await aiPermission.request(for:store) else{return}
        var a=TutorApplication(subjects:subjects,headline:headline,bio:bio,experience:experience,days:days,start:start,end:end,format:format);a.assessmentID=assessment.id;a.assessmentAnswers=answers;a.teachingDemo=demo;a.aiConsent=true;guard await store.apply(a),let id=store.data.tutorApplication?.id else{return};submitted=true;await runReview(id)}
    private func runReview(_ id:String) async {busy=true;validation="";phase="Öğretim örneğin değerlendiriliyor…";defer{busy=false};do{let updated:AppData=try await AIJobs.perform(store,permission:aiPermission,path:"/ai/educator/review",body:APIClient.encoder.encode(EducatorReviewRequest(applicationID:id)),onPhase:{phase=$0});store.data=updated}catch is CancellationError{}catch{validation=error.localizedDescription;await store.refresh()}}
}

struct EducatorReviewCard:View {
    let review:EducatorAIReview
    var body:some View {VStack(alignment:.leading,spacing:18){
        Label(review.status=="superseded" ? "Koordinatör kararı":review.decision=="qualified" ? "Öğretim kontrolünü geçtin":review.decision=="improve" ? "Biraz daha güçlendirelim":review.decision=="manual" ? "Koordinatörün incelemesi gerekiyor":review.status=="unavailable" ? "Başvurun güvende":"AI incelemesi",systemImage:review.decision=="qualified" ? "checkmark.seal":"doc.text.magnifyingglass").font(.headline).foregroundStyle(Theme.blue)
        Text(review.summary).font(.subheadline)
        if let knowledge=review.knowledge{ForEach(knowledge,id:\.subject){k in HStack{Text(k.subject);Spacer();Text("\(k.score) / \(k.total)").font(.subheadline.bold()).monospacedDigit()}.font(.subheadline)}}
        if let criteria=review.criteria{ForEach(criteria){c in VStack(alignment:.leading,spacing:6){HStack{Text(c.title).font(.subheadline.weight(.semibold));Spacer();Text("\(c.score)/\(c.outOf)").font(.caption.bold()).foregroundStyle(Theme.blue)};AppProgress(value:Double(c.score),total:Double(c.outOf));Text(c.feedback).font(.caption).foregroundStyle(.secondary)}}}
        if let improvements=review.improvements,!improvements.isEmpty{Text("Bir sonraki denemende").font(.subheadline.bold());ForEach(improvements,id:\.self){Text("• "+$0).font(.subheadline)}}
        Text("Konu kontrolü + iki bağımsız AI incelemesi. Eğitmen erişimi için koordinatör onayı gerekir.").font(.caption).foregroundStyle(.secondary)
    }}
}
#if DEBUG
struct EducatorFixtures {
    static let demo="Önce birlikte bir girdi düşünelim: 3. f(x)=2x+1 kuralında x yerine 3 yazarsak önce 2 ile çarpar, sonra 1 ekleriz; sonuç 7 olur. f harfi çarpma işareti değildir, kuralın adıdır. Şimdi 5 girdisini sen dene: hangi adımı önce yaparsın? Takılırsan önce çarpma adımını birlikte bulabiliriz."
    static let assessment=EducatorAssessment(id:"sample-assessment",subjects:["Matematik"],expiresAt:"2026-10-15T19:00:00Z",questions:[EducatorQuestion(id:"q1",subject:"Matematik",prompt:"f(x)=2x+1 ve g(x)=x² ise f(g(3)) kaçtır?",options:["19","49","13","10"]),EducatorQuestion(id:"q2",subject:"Matematik",prompt:"Bir öğrenci f(g(x)) ile g(f(x)) eşittir diyor. Bu iddiayı nasıl kontrol edersin?",options:["İki ifadeyi aynı girdide ayrı hesaplarım","Fonksiyon adlarını silerim","Yalnızca katsayıları toplarım","Her zaman doğru kabul ederim"]),EducatorQuestion(id:"q3",subject:"Matematik",prompt:"f(x)=3x-4 için f(x)=8 olduğunda girdi nedir?",options:["4","8","12","2"]),EducatorQuestion(id:"q4",subject:"Matematik",prompt:"f(x)=1/x kuralında hangi girdi tanımsızdır?",options:["0","1","-1","2"]),EducatorQuestion(id:"q5",subject:"Matematik",prompt:"f(x)=x+2 ve g(x)=3x için g(f(2)) kaçtır?",options:["12","8","6","10"])],demoPrompt:"Fonksiyon gösterimini zorlanan bir öğrenciye anlat. Bir örneği adım adım çöz, yaygın bir hatayı düzelt ve öğrencinin deneyeceği bir soru bırak.",criteria:["Konu doğruluğu","Açıklığın","Adım adım öğretim","Öğrenciye yaklaşım"])
    static var qualified:EducatorAIReview{EducatorAIReview(status:"completed",summary:"Örneği doğru adımlarla açıklıyor ve öğrenciye bağımsız bir deneme bırakıyorsun.",decision:"qualified",criteria:[EducatorCriterion(id:"accuracy",title:"Konu doğruluğu",score:4,outOf:4,feedback:"f(3)=7 çözümü ve işlem sırası doğru."),EducatorCriterion(id:"clarity",title:"Açıklığın",score:4,outOf:4,feedback:"Girdi ve çıktı kavramlarını somutlaştırıyorsun."),EducatorCriterion(id:"scaffolding",title:"Adım adım öğretim",score:3,outOf:4,feedback:"Çözülmüş örnekten öğrencinin denemesine geçiyorsun."),EducatorCriterion(id:"support",title:"Öğrenciye yaklaşım",score:4,outOf:4,feedback:"Takılan öğrenci için yargılamayan bir ipucu sunuyorsun.")],knowledge:[EducatorKnowledge(subject:"Matematik",score:4,total:5)],strengths:["Somut örnek"],improvements:["Bir sonraki örnekte girdiyi öğrencinin seçmesini iste."],reviewedAt:"2026-10-14",source:"ai",credential:false)}
}
#endif

struct CoordinatorView:View{
    @Environment(AppStore.self)private var store
    @State private var segment="Başvurular"
    init(initialSegment:String="Başvurular"){_segment=State(initialValue:initialSegment)}
    var body:some View{AppList{
        AppChoiceField("Yönetim",selection:$segment,choices:[AppChoice(value:"Başvurular",title:"Başvurular"),AppChoice(value:"Bildirimler",title:"Bildirimler")],segments:true)
        if segment=="Başvurular"{
            ForEach(store.applications){a in NavigationLink{ApplicationReviewView(application:a)}label:{VStack(alignment:.leading,spacing:7){Text(a.name ?? "Başvuru").font(.headline);Text(a.headline);Text(a.status=="pending" ? "İnceleme bekliyor":a.status=="approved" ? "Onaylı":"Reddedildi").font(.caption).foregroundStyle(.secondary)}}}
            if store.applications.isEmpty{Text("Henüz eğitmen başvurusu yok.").foregroundStyle(.secondary)}
        }else{
            ForEach(store.adminReports){r in VStack(alignment:.leading,spacing:10){Text(r.reason).font(.headline);Text(r.detail);Text(r.status=="resolved" ? "Çözüldü":"İnceleme bekliyor").font(.caption).foregroundStyle(.secondary);if r.status != "resolved"{Button("Çözüldü olarak işaretle"){Task{await store.resolveReport(r.id)}}}}}
            if store.adminReports.isEmpty{Text("Henüz güvenlik bildirimi yok.").foregroundStyle(.secondary)}
        }
    }.navigationTitle("Koordinatör paneli").navigationBarTitleDisplayMode(.inline).task{await store.loadAdmin()}.peerRefreshable{await store.loadAdmin()}}
}
struct ApplicationReviewView:View{
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    let application:TutorApplication
    @State private var note=""
    var body:some View{AppForm{
        AppSection("Başvuru sahibi"){Text(application.name ?? "").font(.headline);Text(application.email ?? "").font(.caption).foregroundStyle(.secondary)}
        AppSection("Eğitmen profili"){Text(application.headline).font(.headline);Text(application.subjects.joined(separator:" · "));Text(application.bio);Text(application.experience)}
        AppSection("Uygunluk"){Text(application.days.joined(separator:", ")+" · "+application.start+"–"+application.end);Text(application.format)}
        if let review=application.aiReview{AppSection("AI öğretim kontrolü"){EducatorReviewCard(review:review)}}
        if let demo=application.teachingDemo{AppSection("Öğretim örneği"){Text(demo).font(.body).textSelection(.enabled)}}
        AppSection("İnceleme notu"){TextField("Başvuru sahibine geri bildirim",text:$note,axis:.vertical).lineLimit(3...6)}
        AppSection{Button("Başvuruyu onayla"){Task{if await store.review(application.id,approved:true,note:note){dismiss()}}}.disabled(store.isBusy);Button("Başvuruyu reddet",role:.destructive){Task{if await store.review(application.id,approved:false,note:note){dismiss()}}}.disabled(store.isBusy)}
    }.navigationTitle("Başvuru incelemesi").navigationBarTitleDisplayMode(.inline).onAppear{note=application.reviewNote}}
}
