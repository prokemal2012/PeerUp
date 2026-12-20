import SwiftUI
import UIKit

struct LearningContent:Codable {
    var title:String
    var steps:[StudyStep]?
    var questions:[AIQuestion]?
    var summary:String?
    var points:[String]?
    var checkQuestions:[String]?
    var sections:[LessonSection]?
}
struct LessonSection:Codable {var title:String;var body:String;var check:String}
struct PracticeDay:Codable {var day:String;var count:Int}
struct SubjectProgress:Codable {var subject:String;var attempts:Int;var passed:Int}
struct LearningStats:Codable {var attempts:Int;var accuracy:Int;var weekly:[PracticeDay];var subjects:[SubjectProgress]}
struct AIQuestion:Codable {var prompt:String;var options:[String]=[];var correct:Int?;var explanation:String?}
struct LearningItem:Codable,Identifiable,Hashable {
    static func ==(lhs:Self,rhs:Self)->Bool{lhs.id==rhs.id}
    func hash(into hasher:inout Hasher){hasher.combine(id)}
var id:String;var kind:String;var subject:String;var topic:String;var content:LearningContent;var created:String}
struct LearningCertificate:Codable,Identifiable {var id:String;var name:String;var lessons:Int;var issued:String;var token:String;var title:String}
struct LearningSummary:Codable {var completedLessons=0;var certificateTarget=20;var items:[LearningItem]=[];var certificates:[LearningCertificate]=[];var aiAvailable=false;var stats:LearningStats?}
struct AIStudyRequest:Encodable {var subject:String;var topic:String;var duration:Int;var source:String;var aiConsent:Bool}
struct QuizSubmission:Encodable {var answers:[Int]}
struct QuizResult:Decodable {var score:Int;var total:Int;var passed:Bool;var answers:[Int];var questions:[AIQuestion];var completedLessons:Int}
struct TutorReview:Decodable {var stars:Int;var review:String;var name:String;var created:String;var isMine:Bool?=nil}
struct TutorReviewSummary:Decodable {var average:Double?;var count:Int;var reviews:[TutorReview];var distribution:[String:Int]?=nil}
struct RatingBody:Encodable {var stars:Int;var review:String}

struct LearnHomeView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.dynamicTypeSize)private var typeSize
    @Binding var path:[Route]
    @State private var summary=LearningSummary()
    @State private var error:String?
    @State private var loading=true
    private var previewTools:Bool{
        #if DEBUG
        return ["home-tools","home-campaigns"].contains(GalleryFixture.page ?? "")
        #else
        return false
        #endif
    }
    var body:some View {
        ScrollViewReader{proxy in
            ScrollView{LazyVStack(alignment:.leading,spacing:28){
                header
                CourseDashboard()
                Button{path.append(.pip)}label:{
                    HStack(spacing:16){
                        PipImage(size:64,pose:.thinking)
                        VStack(alignment:.leading,spacing:4){Text("Pip’e sor").font(.headline);Text("Bir soruyla başla. Birlikte çözelim.").font(.subheadline).foregroundStyle(.secondary)}
                        Spacer(minLength:4);Image(systemName:"chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                    }.padding(16).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:20))
                }.buttonStyle(PressButtonStyle()).foregroundStyle(.primary).accessibilityIdentifier("home.pip-chat")
                VStack(alignment:.leading,spacing:12){
                    Text("Birlikte öğren").font(.title3.weight(.semibold))
                    navigationRow("Eğitmen bul",detail:"Konuna ve zamanına uygun biriyle çalış",icon:"person.2",route:.finder)
                    if let next=store.nextSession{
                        navigationRow(next.topic,detail:next.peerName+" · "+next.date.formatted(date:.abbreviated,time:.shortened),icon:"calendar",route:.session(next.id))
                    }
                }
                notebook
                VStack(alignment:.leading,spacing:12){
                    Text("Bu hafta").font(.title3.weight(.semibold))
                    if typeSize.isAccessibilitySize{VStack(alignment:.leading,spacing:16){weeklyCount;historyLink}}else{HStack(spacing:20){weeklyCount;Spacer();historyLink}}
                    AppProgress(value:Double(store.weeklyCompleted),total:Double(max(1,store.data.weeklyGoal))).tint(Theme.blue)
                }.padding(20).background(.white,in:RoundedRectangle(cornerRadius:20))
                AppDisclosure("Diğer öğrenme araçları",initiallyExpanded:previewTools){
                    VStack(spacing:8){
                        navigationRow("Pratik ve notlar",detail:"Bir ders, quiz veya özet hazırla",icon:"pencil.line",route:.workshop)
                        navigationRow("Odak zamanı",detail:"Dikkatin için küçük bir mola",icon:"timer",route:.focus)
                        navigationRow("Topluluk",detail:"Öğrenme arkadaşlarınla tanış",icon:"person.3",route:.community)
                        navigationRow("Katılım belgelerim",detail:"\(summary.completedLessons) / \(summary.certificateTarget) pratik tamamlandı",icon:"doc.text",route:.certificates)
                        navigationRow("Eğitmen ol",detail:"Bildiğin bir konuyu paylaş",icon:"graduationcap",route:.tutorProgram)
                    }
                    LearningCampaignStrip().id("campaigns")
                }
                Text("Learn together, Rise together").font(.caption).foregroundStyle(.secondary).frame(maxWidth:.infinity).padding(.vertical,8).layoutAuditID("last.home")
            }.padding(20).padding(.bottom,12)}
            .background(Theme.canvas).toolbar(.hidden,for:.navigationBar)
            .task{await load()
                #if DEBUG
                if previewTools{try? await Task.sleep(for:.milliseconds(200));proxy.scrollTo("campaigns",anchor:.bottom)}
                #endif
            }.peerRefreshable{await load()}
        }
    }
    private var weeklyCount:some View{VStack(alignment:.leading,spacing:6){Text("\(store.weeklyCompleted) / \(store.data.weeklyGoal)").font(.title2.weight(.semibold)).monospacedDigit();Text("Tamamlanan oturum").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}}
    private var historyLink:some View{NavigationLink{SessionsView(initialSegment:"Geçmiş")}label:{HStack{Text("Oturum geçmişi");Image(systemName:"chevron.right").font(.caption.weight(.semibold))}.font(.subheadline.weight(.medium)).frame(minHeight:44)}}
    private var header:some View{
        HStack(alignment:.center,spacing:16){
            VStack(alignment:.leading,spacing:4){
                Text(store.data.profile.name.isEmpty ? "Senin öğrenme alanın":store.data.profile.name+" için").font(.subheadline).foregroundStyle(.secondary)
                Text("Bugünkü adımın").font(.largeTitle.weight(.bold)).tracking(-0.6)
            }
            Spacer(minLength:4)
            NavigationLink(value:Route.inbox){Image(systemName:"bubble.left.and.bubble.right").font(.system(size:20,weight:.medium)).foregroundStyle(.primary).frame(width:48,height:48).background(.white,in:Circle())}.accessibilityLabel("Mesajlar")
        }.padding(.vertical,4)
    }
    private var notebook:some View{
        VStack(alignment:.leading,spacing:12){
            HStack{Text("Son çalışmaların").font(.title3.weight(.semibold));Spacer();NavigationLink("Tümü",value:Route.library).font(.subheadline.weight(.medium))}
            if loading && summary.items.isEmpty{CardListSkeleton()}
            if let error{VStack(alignment:.leading,spacing:8){Label(error,systemImage:"wifi.exclamationmark").font(.caption).foregroundStyle(.secondary);Button("Yeniden dene"){Task{await load()}}.font(.subheadline.weight(.medium)).frame(minHeight:44)}}
            if !loading && summary.items.isEmpty{
                navigationRow("İlk çalışmanı başlat",detail:"Derslerin ve notların burada birikecek",icon:"book.closed",route:.workshop)
            }
            VStack(spacing:0){ForEach(Array(summary.items.prefix(3).enumerated()),id:\.element.id){index,item in
                NavigationLink(value:Route.learningItem(item.id)){
                    HStack(spacing:14){
                        Image(systemName:icon(item.kind)).font(.system(size:20,weight:.regular)).foregroundStyle(.secondary).frame(width:28)
                        VStack(alignment:.leading,spacing:5){Text(item.content.title).font(.subheadline.weight(.medium)).foregroundStyle(.primary).lineLimit(2);Text(item.subject+" · "+label(item.kind)).font(.caption).foregroundStyle(.secondary)}
                        Spacer(minLength:4);Image(systemName:"chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                    }.padding(16).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                }.buttonStyle(PressButtonStyle())
                if index<min(2,summary.items.count-1){Divider().padding(.leading,58)}
            }}.background(.white,in:RoundedRectangle(cornerRadius:20))
        }
    }
    private func navigationRow(_ title:String,detail:String,icon:String,route:Route)->some View{
        Button{path.append(route)}label:{
            HStack(spacing:14){Image(systemName:icon).font(.system(size:20,weight:.regular)).frame(width:28).foregroundStyle(.secondary);VStack(alignment:.leading,spacing:5){Text(title).font(.subheadline.weight(.semibold));Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)};Spacer(minLength:4);Image(systemName:"chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)}.padding(18).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:20))
        }.buttonStyle(PressButtonStyle()).foregroundStyle(.primary)
    }
    private func load() async{
        loading=summary.stats==nil;defer{loading=false}
        if store.isScreenshotPreview{summary=LearningFixtures.summary
            #if DEBUG
            if GalleryFixture.page=="home-first"{summary=LearningSummary()}
            #endif
            return}
        if let cached:LearningSummary=await store.cachedRead("/learning"){summary=cached;loading=false}
        do{summary=try await store.socialRequest("GET","/learning");error=nil;await store.rememberHomeSummary(summary)}catch{if !(error is CancellationError){self.error=error.localizedDescription}}
    }
    private func icon(_ k:String)->String{k=="lesson" ? "book.closed":k=="written" ? "pencil.line":k=="quiz" ? "questionmark.bubble":k=="notes" ? "note.text":"list.bullet.rectangle"}
    private func label(_ k:String)->String{k=="lesson" ? "Ders":k=="written" ? "Yazılı pratik":k=="quiz" ? "Quiz":k=="notes" ? "Notlar":"Plan"}
}

struct AIWorkshopView:View {
    @Environment(AppStore.self)private var store
    @State private var kind="lesson"
    @State private var quizMode="written"
    @State private var subject="Matematik"
    @State private var topic=""
    @State private var duration=15
    @State private var source=""
    @State private var aiPermission=AIPermissionGate()
    @State private var busy=false
    @State private var busyPhase="Pip hazırlanıyor…"
    @State private var savedNote=false
    @State private var item:LearningItem?
    @State private var error:String?
    private let presetSubject:String?
    init(initialKind:String="lesson",presetSubject:String?=nil,presetTopic:String=""){
        self.presetSubject=presetSubject;_kind=State(initialValue:initialKind);_subject=State(initialValue:presetSubject ?? "Matematik");_topic=State(initialValue:presetTopic)
    }
    var body:some View {AppForm{
        AppSection{HStack(spacing:16){PipIllustration(size:72,pose:.reading);VStack(alignment:.leading,spacing:6){Text("Bir konu seç.\nBirlikte keşfedelim.").font(.title3.bold());Text("Önce anla. Sonra kendi kelimelerinle anlat.").font(.caption).foregroundStyle(.secondary)}}}
        AppSection{AppChoiceField("Öğrenme biçimi",selection:$kind,choices:[AppChoice(value:"lesson",title:"Ders"),AppChoice(value:"quiz",title:"Pratik"),AppChoice(value:"plan",title:"Plan"),AppChoice(value:"notes",title:"Notlar")],segments:true);if kind=="quiz"{AppChoiceField("Quiz türü",selection:$quizMode,choices:[AppChoice(value:"written",title:"Yazılı cevap"),AppChoice(value:"quiz",title:"Çoktan seçmeli")],segments:true);Text("Yazılı cevaplarında çözüm yolunu anlat. Pip nedenlerini de değerlendirir.").font(.caption).foregroundStyle(.secondary)};AppChoiceField("Ders",selection:$subject,options:allSubjects);TextField("Konu · örn. Bileşke fonksiyonlar",text:$topic);if kind=="plan"{AppChoiceField("Süre",selection:$duration,options:[10,15,20,30],label:{"\($0) dakika"})}}
        if kind=="notes"{AppSection("Notlarını yapıştır veya yaz"){AppTextEditor(text:$source).frame(minHeight:150);Text("Özel kimlik bilgisi ekleme. En fazla 6.000 karakter.").font(.caption).foregroundStyle(.secondary);Button("Kendi notumu kaydet"){Task{await saveNote()}}.disabled(busy || source.count<20 || topic.isEmpty)}}
        AppSection{AIDisclosureNote()}
        if savedNote{AppSection{Label("Notun öğrenme defterine kaydedildi.",systemImage:"checkmark.circle.fill").foregroundStyle(Theme.lime)}}
        if let error{AppSection{Label(error,systemImage:"exclamationmark.circle").foregroundStyle(.red)}}
        AppSection{Button{Task{await generate()}}label:{HStack{if busy{AppProgress()};Text(busy ? busyPhase:kind=="lesson" ? "Dersimi başlat":kind=="quiz" ? (quizMode=="written" ? "Yazılı pratiği oluştur":"5 soruluk quiz oluştur"):kind=="plan" ? "Planımı oluştur":"Notlarımı özetle").font(.headline)}}.disabled(busy || topic.trimmingCharacters(in:.whitespaces).isEmpty || (kind=="notes" && source.count<20));if busy{Text("Konuyu küçük, anlaşılır parçalara ayırıyoruz.").font(.caption).foregroundStyle(.secondary)}}
        AppSection{Text("Her hesap için günde en fazla 20 AI üretimi. Kaydedilen içerikleri yeniden açmak üretim hakkı kullanmaz.").font(.caption).foregroundStyle(.secondary)}
    }.aiPermissionPrompt(aiPermission).navigationTitle("Bugünkü adım").navigationBarTitleDisplayMode(.inline).navigationDestination(item:$item){item in AIItemView(item:item)}.onAppear{if presetSubject==nil{subject=store.data.profile.needs.first ?? "Matematik"};if topic.isEmpty{topic=store.data.profile.topic}}}
    private func generate() async{busy=true;error=nil;defer{busy=false};if store.isScreenshotPreview{item=LearningFixtures.item(kind=="quiz" ? quizMode:kind);return};do{let result:LearningItem=try await AIJobs.perform(store,permission:aiPermission,path:"/ai/"+(kind=="quiz" ? quizMode:kind),body:APIClient.encoder.encode(AIStudyRequest(subject:subject,topic:topic,duration:duration,source:kind=="notes" ? source:"",aiConsent:true)),onPhase:{busyPhase=$0});item=result}catch is CancellationError{}catch{self.error=error.localizedDescription}}
    private func saveNote() async{busy=true;error=nil;defer{busy=false};if store.isScreenshotPreview{savedNote=true;source="";return};do{let _:LearningSummary=try await store.socialRequest("POST","/learning/notes",body:APIClient.encoder.encode(["title":topic,"text":source,"subject":subject,"topic":topic]));source="";savedNote=true}catch is CancellationError{}catch{self.error=error.localizedDescription}}
}

struct AIItemView:View {
    @Environment(AppStore.self)private var store
    var id:String
    @State private var item:LearningItem?
    @State private var error:String?
    init(id:String){self.id=id}
    init(item:LearningItem){self.id=item.id;_item=State(initialValue:item)}
    var body:some View{Group{if let item{if item.kind=="quiz"{QuizPlayerView(item:item)}else if item.kind=="written"{WrittenQuizView(item:item)}else if item.kind=="lesson"{LessonPlayerView(item:item)}else{ScrollView{LazyVStack(alignment:.leading,spacing:20){Label(item.kind=="plan" ? "AI çalışma planı":"Öğrenme notları",systemImage:item.kind=="plan" ? "list.bullet":"note.text").font(.caption).foregroundStyle(Theme.blue);Text(item.content.title).font(.largeTitle.bold());Text(item.subject+" · "+item.topic).foregroundStyle(.secondary);if let steps=item.content.steps{ForEach(Array(steps.enumerated()),id:\.element.id){index,step in HStack(alignment:.top,spacing:14){Text("\(index+1)").font(.headline).frame(width:36,height:36).foregroundStyle(.white).background(Theme.blue,in:Circle());VStack(alignment:.leading,spacing:8){Text(step.title).font(.headline);Text(step.detail);Label("\(step.minutes) dakika",systemImage:"clock").font(.caption).foregroundStyle(.secondary)}}.padding(18).background(Theme.soft,in:RoundedRectangle(cornerRadius:22))};NavigationLink("Çalışma adımlarımı işaretle",value:Route.plan)};if let summary=item.content.summary{Text(summary).textSelection(.enabled)};ForEach(item.content.points ?? [],id:\.self){Text("• "+$0)};if let qs=item.content.checkQuestions,!qs.isEmpty{Text("Kendine sor").font(.title3.bold());ForEach(qs,id:\.self){Label($0,systemImage:"questionmark.circle")}};Text("AI tarafından hazırlanmıştır; kaynaklarınla karşılaştır.").font(.caption).foregroundStyle(.secondary)}.padding(24)}.background(Theme.canvas)}}else if let error{StatePanel(kind:.error,title:"İçerik açılamadı",message:error,actionTitle:"Yeniden dene"){Task{await load()}}}else{AppProgress("İçerik yükleniyor…")}}.navigationBarTitleDisplayMode(.inline).task{if item==nil{await load()}}}
    private func load() async{if store.isScreenshotPreview{item=LearningFixtures.item(id.replacingOccurrences(of:"sample-",with:""));return};do{item=try await store.socialRequest("GET","/learning/items/"+id);error=nil}catch is CancellationError{}catch{self.error=error.localizedDescription}}
}

struct QuizPlayerView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.peerReduceMotion)private var reduceMotion
    let item:LearningItem
    @State private var index=0
    @State private var answers=[Int](repeating:-1,count:5)
    @State private var result:QuizResult?
    @State private var busy=false
    @State private var busyPhase="Pip hazırlanıyor…"
    @State private var error:String?
    init(item:LearningItem,previewResult:QuizResult?=nil){self.item=item;_result=State(initialValue:previewResult)}
    private var questions:[AIQuestion]{item.content.questions ?? []}
    var body:some View {ScrollView{LazyVStack(alignment:.leading,spacing:22){
        if let result{resultBody(result)}else if questions.count==5{
            HStack{Text("\(index+1) / 5").font(.headline).monospacedDigit();Spacer();Text(item.subject).font(.caption).foregroundStyle(.secondary)}
            AppProgress(value:Double(index),total:5).tint(Theme.lime)
            LessonRichText(questions[index].prompt).font(.title2.bold()).fixedSize(horizontal:false,vertical:true)
            LessonToolsEntry(subject:item.subject,topic:item.topic,content:questions[index].prompt)
            ForEach(0..<4,id:\.self){choice in Button{answers[index]=choice}label:{HStack(spacing:14){Text(String(UnicodeScalar(65+choice)!)).font(.headline).frame(width:34,height:34).background(answers[index]==choice ? Theme.blue.opacity(0.14):Theme.canvas,in:Circle());LessonRichText(questions[index].options[choice]).frame(maxWidth:.infinity,alignment:.leading);Image(systemName:answers[index]==choice ? "checkmark.circle.fill":"circle").foregroundStyle(answers[index]==choice ? Theme.blue:.secondary)}.padding(18).background(Theme.soft,in:RoundedRectangle(cornerRadius:20)).overlay(RoundedRectangle(cornerRadius:20).stroke(answers[index]==choice ? Theme.blue:Color.clear,lineWidth:2))}.buttonStyle(.plain)}
            if let error{Text(error).foregroundStyle(.red)}
            Button{if index<4{withAnimation(reduceMotion ? nil:.snappy){index+=1}}else{Task{await submit()}}}label:{HStack{if busy{AppProgress().tint(.white)};Text(index<4 ? "Devam et":"Sonucumu gör").font(.headline)}.frame(maxWidth:.infinity).padding(20).foregroundStyle(.white).background(Theme.blue,in:RoundedRectangle(cornerRadius:20))}.disabled(answers[index]<0 || busy).opacity(answers[index]<0 || busy ? 0.45:1)
            if index>0{Button("Önceki soru"){index-=1}.frame(minHeight:44)}
        }else{StatePanel(kind:.error,title:"Quiz tamamlanamadı",message:"İçeriğini kitaplığından yeniden açabilirsin.")}
    }.padding(24)}.background(Theme.canvas).navigationTitle("Kısa bir pratik").navigationBarTitleDisplayMode(.inline).sensoryFeedback(.selection,trigger:answers).sensoryFeedback(.success,trigger:result?.passed == true)}
    private func resultBody(_ result:QuizResult)->some View{VStack(alignment:.leading,spacing:20){HStack(spacing:16){PipIllustration(size:88,pose:result.passed ? .celebrate:.thinking);VStack(alignment:.leading){Text(result.passed ? "Bir adım daha!":"Bir kez daha keşfet.").font(.title2.bold());Text("\(result.score)/\(result.total) doğru · \(result.score*100/result.total)%").font(.headline).foregroundStyle(result.passed ? Theme.lime:Theme.amber)}};Text(result.passed ? "Bu quiz öğrenme geçmişine işlendi.":"%80 başarıya ulaşınca bu ders tamamlanmış sayılır. Yeni bir pratik oluşturabilirsin.").foregroundStyle(.secondary);ForEach(Array(result.questions.enumerated()),id:\.offset){i,q in VStack(alignment:.leading,spacing:8){LessonRichLabel(q.prompt,systemImage:result.answers[i]==q.correct ? "checkmark.circle.fill":"arrow.clockwise").font(.headline);LessonRichText("Doğru cevap: "+q.options[q.correct ?? 0]);LessonRichText(q.explanation ?? "").font(.subheadline).foregroundStyle(.secondary)}.padding(18).background(Theme.soft,in:RoundedRectangle(cornerRadius:20))};NavigationLink("Belgelerime bak",value:Route.certificates);NavigationLink("Yeni bir pratik",value:Route.workshop)}}
    private func submit() async{busy=true;defer{busy=false};if store.isScreenshotPreview{result=LearningFixtures.result;return};do{result=try await store.socialRequest("POST","/quizzes/"+item.id+"/submit",body:APIClient.encoder.encode(QuizSubmission(answers:answers)));error=nil}catch is CancellationError{}catch{self.error=error.localizedDescription}}
}

struct CertificatesView:View {
    @Environment(AppStore.self)private var store
    @State private var summary=LearningSummary()
    @State private var error:String?
    @State private var busy=false
    @State private var busyPhase="Pip hazırlanıyor…"
    @State private var pdf:URL?
    var body:some View{ScrollView{LazyVStack(alignment:.leading,spacing:22){HStack{PipIllustration(size:90,pose:.graduate);Text("Emeğin bir\niz bıraksın.").font(.largeTitle.bold())};Text("20 farklı çoktan seçmeli veya yazılı pratiği en az %80 başarıyla tamamla. Katılım belgeni PDF olarak paylaş ve CV’ne ekle.").foregroundStyle(.secondary);AppProgress(value:Double(min(20,summary.completedLessons)),total:20).tint(Theme.lime);Text("\(summary.completedLessons) / 20 ders").font(.headline);Text("Bu belge PeerUp’taki pratik katılımını gösterir. Akademik diploma, akredite yeterlilik veya bağımsız sınav sonucu değildir. Belge adını içerir; doğrulama bağlantısını paylaştığın kişiler adını görebilir.").font(.caption).foregroundStyle(.secondary);ForEach(summary.certificates){certificate in VStack(alignment:.leading,spacing:16){Label("PeerUp",systemImage:"graduationcap.fill").font(.headline).foregroundStyle(Theme.blue);Text(certificate.title).font(.title2.bold());Text(certificate.name).font(.title3);Text("\(certificate.lessons) pratik · "+String(certificate.issued.prefix(10))).font(.subheadline).foregroundStyle(.secondary);Button("PDF oluştur ve paylaş"){do{pdf=try CertificatePDF.make(certificate,api:store.serverURL)}catch is CancellationError{}catch{self.error=error.localizedDescription}};if let pdf{ShareLink(item:pdf){Label("Belgeyi paylaş",systemImage:"square.and.arrow.up")}}}.padding(24).background(Theme.soft,in:RoundedRectangle(cornerRadius:28))};if summary.certificates.isEmpty{Button(busy ? "Hazırlanıyor…":"Katılım belgemi oluştur"){Task{await issue()}}.font(.headline).disabled(busy || summary.completedLessons<20)};if let error{Text(error).foregroundStyle(.red)}}.padding(24)}.background(Theme.canvas).navigationTitle("Belgelerim").task{await load()}}
    private func load() async{if store.isScreenshotPreview{summary=LearningFixtures.summary;
            #if DEBUG
            if GalleryFixture.page=="certificate-ready"{summary.completedLessons=20;summary.certificates=[LearningFixtures.certificate]}
            #endif
            return};do{summary=try await store.socialRequest("GET","/learning")}catch is CancellationError{}catch{self.error=error.localizedDescription}}
    private func issue() async{busy=true;defer{busy=false};do{summary=try await store.socialRequest("POST","/certificates",body:Data("{}".utf8))}catch is CancellationError{}catch{self.error=error.localizedDescription}}
}
enum CertificatePDF {
    static func make(_ c:LearningCertificate,api:String)throws->URL {
        let page=CGRect(x:0,y:0,width:842,height:595)
        let renderer=UIGraphicsPDFRenderer(bounds:page)
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("PeerUp-\(c.id).pdf")
        try renderer.writePDF(to:url){context in context.beginPage();UIColor.white.setFill();context.cgContext.fill(page);UIColor.systemBlue.setStroke();context.cgContext.setLineWidth(3);context.cgContext.stroke(page.insetBy(dx:28,dy:28))
            func text(_ s:String,_ y:CGFloat,_ size:CGFloat,_ bold:Bool=false){(s as NSString).draw(in:CGRect(x:62,y:y,width:718,height:75),withAttributes:[.font:bold ? UIFont.boldSystemFont(ofSize:size):UIFont.systemFont(ofSize:size),.foregroundColor:UIColor.label])}
            text("PeerUp",62,26,true);if c.id.hasPrefix("sample"){text("ÖRNEK / SAMPLE — gerçek kullanıcıya düzenlenmemiştir",98,10)};text("ÖĞRENME KATILIM BELGESİ",124,32,true);text(c.name,207,c.name.count>40 ? 17:28,true);text("\(c.lessons) farklı öğrenme pratiğini en az %80 başarıyla tamamladı.",268,18);text("Düzenlenme: "+String(c.issued.prefix(10)),326,14);text("Belge no: "+c.id,355,12);text("Doğrulama: "+api+"/certificates/verify/"+c.token,386,10);text("Bu belge katılım kaydıdır; akademik diploma veya akredite yeterlilik değildir.",465,12)
        };return url
    }
}

private struct ReviewStars:View {
    var value:Int
    var size:CGFloat=13
    var body:some View{HStack(spacing:3){ForEach(1...5,id:\.self){star in Image(systemName:star<=value ? "star.fill":"star").font(.system(size:size,weight:.semibold)).foregroundStyle(star<=value ? Theme.amber:Color(uiColor:.systemGray4))}}.accessibilityElement(children:.ignore).accessibilityLabel("5 üzerinden \(value) yıldız")}
}
struct TutorRatingsView:View {
    @Environment(AppStore.self)private var store
    let tutorID:String
    @State private var data:TutorReviewSummary?
    @State private var error:String?
    @State private var loading=true
    @State private var filter="Tümü"
    @State private var sort="En yeni"
    @State private var ratingSession:StudySession?
    @State private var chooseSession=false
    private var eligible:[StudySession]{store.data.sessions.filter{$0.peerID==tutorID && !$0.isTutor && $0.status == .completed}.sorted{$0.date>$1.date}}
    private var reviews:[TutorReview]{
        let rows=(data?.reviews ?? []).filter{filter=="Tümü" || $0.stars==Int(filter.prefix(1))}
        return rows.sorted{if sort=="En yüksek",$0.stars != $1.stars{return $0.stars>$1.stars};if sort=="En düşük",$0.stars != $1.stars{return $0.stars<$1.stars};return $0.created>$1.created}
    }
    var body:some View {
        ScrollView{LazyVStack(alignment:.leading,spacing:20){
            if let data{
                overview(data)
                HStack{Text("Deneyimler").font(.title2.bold());Spacer();AppChoiceField("Sıralama",selection:$sort,options:["En yeni","En yüksek","En düşük"]).accessibilityIdentifier("ratings.sort")}
                if data.count>data.reviews.count{Text("Son \(data.reviews.count) yorum gösteriliyor. Filtreler bu yorumlara uygulanır; puan özeti tüm değerlendirmeleri kapsar.").font(.caption).foregroundStyle(.secondary)}
                SubjectChips(values:["Tümü","5 yıldız","4 yıldız","3 yıldız","2 yıldız","1 yıldız"],selection:$filter)
                if data.count==0{StatePanel(kind:.empty,title:"İlk deneyime yer var.",message:"Tamamlanan bir öğrenme oturumundan sonra puan verebilir, deneyimini paylaşabilirsin.")}
                else if reviews.isEmpty{StatePanel(kind:.empty,title:"Gösterilen yorumlarda bu puan yok.",message:"Diğer deneyimleri görmek için filtreyi değiştir.");Button("Tüm yorumları göster"){filter="Tümü"}.frame(minHeight:44)}
                ForEach(Array(reviews.enumerated()),id:\.offset){_,review in reviewCard(review)}
                Text("Puanlar yalnızca tamamlanan oturumlardan gelir. Aynı oturum için puanını tekrar göndererek güncelleyebilirsin.").font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("ratings.end")
            }else if loading{StatePanel(kind:.loading,title:"Deneyimler yükleniyor",message:"Tamamlanan oturumlardan gelen yorumlar hazırlanıyor.")}
            if let error{StatePanel(kind:.error,title:"Yorumlar yüklenemedi",message:error,actionTitle:"Yeniden dene"){Task{await load()}}}
        }.padding(20)}.background(Theme.canvas)
        .navigationTitle("Puanlar ve yorumlar").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge:.bottom,spacing:0){BottomActionBar{
            if !eligible.isEmpty{PrimaryButton(title:"Puan ver ve yorum yaz",icon:"square.and.pencil"){if eligible.count==1{ratingSession=eligible[0]}else{chooseSession=true}}.accessibilityIdentifier("ratings.write")}
            else{Text("Puan vermek için bu eğitmenle bir oturumu tamamlamalısın.").font(.caption).foregroundStyle(.secondary);NavigationLink(value:Route.sessions){Label("Oturumlarını gör",systemImage:"calendar").font(.headline).frame(maxWidth:.infinity).padding(15).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:18))}}
        }}
        .sheet(item:$ratingSession,onDismiss:{Task{await load()}}){session in NavigationStack{RateSessionView(session:session)}}
        .confirmationDialog("Hangi oturumu değerlendireceksin?",isPresented:$chooseSession,titleVisibility:.visible){ForEach(eligible){session in Button(session.subject+" · "+session.date.formatted(date:.abbreviated,time:.shortened)){ratingSession=session}};Button("Vazgeç",role:.cancel){}}
        .task{await load()}.peerRefreshable{await load()}
    }
    private func overview(_ data:TutorReviewSummary)->some View {
        VStack(alignment:.leading,spacing:20){
            Label("TAMAMLANAN OTURUMLAR",systemImage:"checkmark.shield").font(.caption2.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
            HStack(alignment:.center,spacing:24){VStack(alignment:.leading,spacing:8){Text(data.average.map{String(format:"%.1f",$0)} ?? "—").font(.system(size:52,weight:.bold,design:.rounded)).monospacedDigit();ReviewStars(value:Int((data.average ?? 0).rounded()));Text("\(data.count) değerlendirme").font(.caption).foregroundStyle(.secondary)}
                VStack(spacing:8){ForEach((1...5).reversed(),id:\.self){stars in let count=data.distribution?[String(stars)] ?? data.reviews.filter{$0.stars==stars}.count;HStack(spacing:7){Text("\(stars)").font(.caption2.weight(.medium)).frame(width:9);Image(systemName:"star.fill").font(.system(size:8)).foregroundStyle(.secondary);GeometryReader{g in ZStack(alignment:.leading){Capsule().fill(Theme.canvas);Capsule().fill(Theme.blue).frame(width:g.size.width*CGFloat(count)/CGFloat(max(1,data.count)))}}.frame(height:5);Text("\(count)").font(.caption2).foregroundStyle(.secondary).frame(minWidth:18,alignment:.trailing)}.accessibilityElement(children:.ignore).accessibilityLabel("\(stars) yıldız: \(count) değerlendirme")}}
            }
        }.padding(22).background(.white,in:RoundedRectangle(cornerRadius:25))
    }
    private func reviewCard(_ review:TutorReview)->some View {
        VStack(alignment:.leading,spacing:14){HStack(spacing:11){Avatar(emoji:String(review.name.prefix(1)),size:40);VStack(alignment:.leading,spacing:4){Text(review.isMine==true ? review.name+" · Sen":review.name).font(.subheadline.weight(.semibold));Text(dateLabel(review.created)).font(.caption).foregroundStyle(.secondary)};Spacer();ReviewStars(value:review.stars)};if !review.review.isEmpty{Text(review.review).font(.body).fixedSize(horizontal:false,vertical:true)}else{Text("Yalnızca puan paylaşıldı.").font(.subheadline).foregroundStyle(.secondary)};Label("Tamamlanan oturum",systemImage:"checkmark.seal").font(.caption2).foregroundStyle(.secondary)}.padding(18).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:22))
    }
    private func dateLabel(_ value:String)->String{let formatter=ISO8601DateFormatter();let date=formatter.date(from:value) ?? formatter.date(from:String(value.prefix(10))+"T00:00:00Z");return date?.formatted(date:.abbreviated,time:.omitted) ?? String(value.prefix(10))}
    private func load() async {
        loading=true;error=nil;defer{loading=false}
        if store.isScreenshotPreview{
            #if DEBUG
            if GalleryFixture.page=="ratings-error"{error="Bağlantı kurulamadı. Kaydedilmiş puanların değişmedi.";return}
            if GalleryFixture.page=="ratings-empty"{data=TutorReviewSummary(average:nil,count:0,reviews:[],distribution:[:]);return}
            #endif
            data=TutorReviewSummary(average:4.4,count:5,reviews:[TutorReview(stars:5,review:"Soruyu hemen çözmek yerine nerede takıldığımı sordu. Son örneği kendi başıma yapabildim.",name:"Zeynep",created:"2026-10-15",isMine:true),TutorReview(stars:5,review:"Anlatımı sakin ve anlaşılır. Bir sonraki oturumda devam edeceğiz.",name:"Deniz",created:"2026-10-14"),TutorReview(stars:4,review:"Çözümlü örnekler çok yardımcı oldu.",name:"Ece",created:"2026-10-13"),TutorReview(stars:3,review:"Biraz daha fazla pratik yapmak isterdim.",name:"Can",created:"2026-10-12"),TutorReview(stars:5,review:"Güzel bir çalışma oturumuydu.",name:"Ada",created:"2026-10-11")],distribution:["5":3,"4":1,"3":1]);return
        }
        await store.refresh()
        do{data=try await store.socialRequest("GET","/tutors/"+tutorID+"/ratings")}catch{if !Task.isCancelled{self.error=error.localizedDescription}}
    }
}
struct RateSessionView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    let session:StudySession
    @State private var stars=0
    @State private var review=""
    @State private var sent=false
    @State private var busy=false
    @State private var error:String?
    private var experience:String{["Deneyimin nasıldı?","Çok zorlandım","Beklentimin altında","İyiydi","Çok iyiydi","Harikaydı"][min(5,max(0,stars))]}
    var body:some View {
        ScrollView{VStack(alignment:.leading,spacing:24){
            if sent{StatePanel(kind:.success,title:"Deneyimin kaydedildi.",message:"Paylaştığın puan ve yorum diğer öğrencilerin kararına yardımcı olacak.").accessibilityIdentifier("rating.success")}
            else{
                VStack(alignment:.leading,spacing:8){Text(session.peerName).font(.title2.bold());Text(session.subject+" · "+session.date.formatted(date:.abbreviated,time:.omitted)).font(.subheadline).foregroundStyle(.secondary)}
                VStack(spacing:18){Text(experience).font(.headline);HStack(spacing:8){ForEach(1...5,id:\.self){n in Button{stars=n}label:{Image(systemName:n<=stars ? "star.fill":"star").font(.system(size:28,weight:.medium)).foregroundStyle(n<=stars ? Theme.amber:Color(uiColor:.systemGray3)).frame(minWidth:44,minHeight:48)}.buttonStyle(.plain).accessibilityLabel("\(n) yıldız").accessibilityIdentifier("rating.star.\(n)").accessibilityAddTraits(n==stars ? .isSelected:[])}}}.frame(maxWidth:.infinity).padding(.vertical,24).background(.white,in:RoundedRectangle(cornerRadius:24))
                VStack(alignment:.leading,spacing:12){Text("Aklında ne kaldı?").font(.headline);Text("Ne yardımcı oldu? Bir sonraki oturumda ne farklı olabilir?").font(.subheadline).foregroundStyle(.secondary);TextField("Deneyimini paylaş (isteğe bağlı)",text:$review,axis:.vertical).lineLimit(5...10).padding(16).background(.white,in:RoundedRectangle(cornerRadius:18)).accessibilityIdentifier("rating.comment").onChange(of:review){_,text in if text.count>700{review=String(text.prefix(700))}};Text("\(review.count) / 700").font(.caption).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.trailing)}
                Label("Görünen adın, puanın ve yorumun eğitmenin profilinde paylaşılır.",systemImage:"person.crop.circle.badge.checkmark").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(22)}.background(Theme.canvas).scrollDismissesKeyboard(.interactively)
        .navigationTitle("Oturumu değerlendir").navigationBarTitleDisplayMode(.inline)
        .toolbar{ToolbarItem(placement:.cancellationAction){Button(sent ? "Bitti":"Vazgeç"){dismiss()}.disabled(busy)}}
        .safeAreaInset(edge:.bottom,spacing:0){BottomActionBar{if let error{Label(error,systemImage:"exclamationmark.circle").font(.caption).foregroundStyle(.red)};if !sent && stars==0{Text("Göndermek için 1–5 yıldız seç.").font(.caption).foregroundStyle(.secondary)};PrimaryButton(title:sent ? "Bitti":busy ? "Gönderiliyor…":"Değerlendirmeyi gönder",icon:sent ? "checkmark":"arrow.up",isLoading:busy){if sent{dismiss()}else{Task{await submit()}}}.disabled(!sent && stars==0).accessibilityIdentifier("rating.submit")}}
        .sensoryFeedback(.selection,trigger:stars).sensoryFeedback(.success,trigger:sent)
    }
    private func submit() async{guard !busy,stars>0 else{return};busy=true;error=nil;defer{busy=false};if store.isScreenshotPreview{sent=true;return};do{struct Reply:Decodable{var average:Double?;var count:Int};let _:Reply=try await store.socialRequest("POST","/bookings/"+session.id.uuidString+"/rating",body:APIClient.encoder.encode(RatingBody(stars:stars,review:review)));sent=true}catch is CancellationError{}catch{self.error=error.localizedDescription}}
}

// Clearly marked sample content for visual review only; never used to award real progress.
enum LearningFixtures {
    static func item(_ kind:String)->LearningItem{if kind=="written"{return writtenItem};if kind=="lesson"{return lessonItem};return LearningItem(id:"sample-"+kind,kind:kind,subject:"Matematik",topic:"Bileşke fonksiyonlar",content:LearningContent(title:kind=="quiz" ? "Fonksiyonlara küçük bir adım":"Bugünkü keşfin",steps:kind=="plan" ? [StudyStep(id:UUID(),title:"Hatırla",detail:"İçteki fonksiyondan başlayalım.",minutes:5,done:false),StudyStep(id:UUID(),title:"Bir örnek dene",detail:"f(g(x)) ifadesini adım adım çöz.",minutes:5,done:false),StudyStep(id:UUID(),title:"Kendine anlat",detail:"Her adımın nedenini bir cümleyle yaz.",minutes:5,done:false)]:nil,questions:kind=="quiz" ? (0..<5).map{_ in AIQuestion(prompt:"f(x)=2x+1 ve g(x)=x+3 ise f(g(x)) nedir?",options:["2x+7","2x+4","x+7","2x+3"],correct:nil,explanation:nil)}:nil,summary:kind=="notes" ? "Bileşke fonksiyonlarda önce içteki, sonra dıştaki fonksiyon uygulanır.":nil,points:kind=="notes" ? ["Önce g(x)","Sonra f(g(x))","İşlem sırası önemli"]:nil,checkQuestions:kind=="notes" ? ["İşlem sırası sonucu nasıl değiştirir?"]:nil),created:"2026-10-11")}
    static var summary:LearningSummary{LearningSummary(completedLessons:7,certificateTarget:20,items:[item("quiz"),item("notes"),item("plan")],certificates:[],aiAvailable:true)}
    static var certificate:LearningCertificate{LearningCertificate(id:"sample-certificate",name:"Zeynep Yılmaz · Örnek",lessons:20,issued:"2026-10-11",token:"sample-not-issued",title:"Örnek Öğrenme Katılım Belgesi")}
    static var result:QuizResult{QuizResult(score:4,total:5,passed:true,answers:[0,0,0,0,1],questions:(0..<5).map{_ in AIQuestion(prompt:"f(g(x)) nedir?",options:["2x+7","2x+4","x+7","2x+3"],correct:0,explanation:"2(x+3)+1 = 2x+7")},completedLessons:8)}
}

struct WrittenGrade:Codable {var score:Int;var feedback:String;var expected:String;var prompt:String;var answer:String}
struct WrittenResult:Codable {var score:Int;var total:Int;var passed:Bool;var grades:[WrittenGrade];var completedLessons:Int}
struct WrittenSubmission:Encodable {var answers:[String];var aiConsent:Bool}
struct WrittenQuizView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.peerReduceMotion)private var reduceMotion
    let item:LearningItem
    @State private var index=0
    @State private var answers=Array(repeating:"",count:5)
    @State private var aiPermission=AIPermissionGate()
    @State private var busy=false
    @State private var busyPhase="Pip hazırlanıyor…"
    @State private var loaded=false
    @State private var result:WrittenResult?
    @State private var error:String?
    @FocusState private var writing:Bool
    private var questions:[AIQuestion]{item.content.questions ?? []}
    init(item:LearningItem,previewResult:WrittenResult?=nil){self.item=item;_result=State(initialValue:previewResult)}
    var body:some View {
        ScrollViewReader{proxy in ScrollView{LazyVStack(alignment:.leading,spacing:22){
            Color.clear.frame(height:1).id("top")
            if let result{review(result)}else if !loaded{AppProgress("Pratiğin açılıyor…")}else if questions.count==5{
                HStack{Label("Yazılı pratik",systemImage:"pencil.line").font(.subheadline.bold());Spacer();Text("\(index+1) / 5").monospacedDigit()}
                AppProgress(value:Double(index+1),total:5).tint(Theme.blue).accessibilityLabel("Soru \(index+1), toplam 5")
                LessonRichText(questions[index].prompt).font(.title2.bold()).fixedSize(horizontal:false,vertical:true)
            LessonToolsEntry(subject:item.subject,topic:item.topic,content:questions[index].prompt)
                Text("Cevabını ve nasıl düşündüğünü anlat. Farklı doğru çözüm yolları da değerlendirilir.").font(.subheadline).foregroundStyle(.secondary)
                AppTextEditor(text:$answers[index]).focused($writing).frame(minHeight:190).padding(14).scrollContentBackground(.hidden).background(Theme.soft,in:RoundedRectangle(cornerRadius:22)).overlay(RoundedRectangle(cornerRadius:22).stroke(writing ? Theme.blue:Color.primary.opacity(0.1))).accessibilityLabel("\(index+1). sorunun yazılı cevabı").onChange(of:answers[index]){_,value in if value.count>1200{answers[index]=String(value.prefix(1200))}}
                Text("\(answers[index].count) / 1.200 karakter").font(.caption).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.trailing)
                if index==4{Text("AI puanı yaklaşık bir öğrenme geri bildirimidir. Resmî sınav sonucu değildir.").font(.caption).foregroundStyle(.secondary)}
                if let error{Label(error,systemImage:"exclamationmark.circle").foregroundStyle(.red)}
                Button{writing=false;if index<4{withAnimation(reduceMotion ? nil:.snappy){index+=1;proxy.scrollTo("top",anchor:.top)}}else{Task{await submit()}}}label:{HStack{if busy{AppProgress().tint(.white)};Text(busy ? busyPhase:index<4 ? "Sonraki soru":"Cevaplarımı değerlendir").font(.headline)}.frame(maxWidth:.infinity).padding(20).background(Theme.blue,in:RoundedRectangle(cornerRadius:20)).foregroundStyle(.white)}.buttonStyle(.plain).disabled(busy || answers[index].trimmingCharacters(in:.whitespacesAndNewlines).isEmpty).opacity(busy || answers[index].trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? 0.45:1)
                if index>0{Button("Önceki soru"){writing=false;index-=1;proxy.scrollTo("top",anchor:.top)}.frame(minHeight:44)}
            }else{StatePanel(kind:.error,title:"Pratik açılamadı",message:"İçeriğini kitaplığından yeniden açabilirsin.")}
        }.padding(24).padding(.bottom,20)}.scrollDismissesKeyboard(.interactively)}
        .aiPermissionPrompt(aiPermission).background(Theme.canvas).navigationTitle("Düşün. Yaz. Öğren.").navigationBarTitleDisplayMode(.inline)
        .toolbar{ToolbarItemGroup(placement:.keyboard){Spacer();Button("Bitti"){writing=false}}}
        .task{guard !loaded else{return};defer{loaded=true};if store.isScreenshotPreview{return};do{struct Reply:Decodable{var result:WrittenResult?};let reply:Reply=try await store.socialRequest("GET","/written-quizzes/"+item.id+"/result");result=reply.result}catch is CancellationError{}catch{self.error=error.localizedDescription}}
        .sensoryFeedback(.success,trigger:result?.passed==true)
    }
    private func review(_ r:WrittenResult)->some View{VStack(alignment:.leading,spacing:20){
        HStack{PipIllustration(size:82,pose:r.passed ? .cheer:.thinking);VStack(alignment:.leading,spacing:6){Text(r.passed ? "Kendi kelimelerinle başardın.":"Düşünceni bir adım geliştirelim.").font(.title2.bold());Text("\(r.score) / \(r.total) puan").font(.headline).foregroundStyle(Theme.blue)}}
        Text("AI değerlendirmesi · 0: tekrar keşfet · 1: kısmen doğru · 2: doğru ve açıklanmış").font(.caption).foregroundStyle(.secondary)
        ForEach(Array(r.grades.enumerated()),id:\.offset){i,g in VStack(alignment:.leading,spacing:12){HStack{Text("Soru \(i+1)").font(.caption.bold());Spacer();Text("\(g.score)/2").font(.headline).foregroundStyle(g.score==2 ? Theme.lime:Theme.amber)};LessonRichText(g.prompt).font(.headline);Text("Senin cevabın").font(.caption.bold()).foregroundStyle(.secondary);Text(g.answer).textSelection(.enabled);LessonRichLabel(g.feedback,systemImage:"lightbulb").font(.subheadline);AppDisclosure("Örnek çözümü gör"){LessonRichText(g.expected).padding(.top,8).textSelection(.enabled)}}.padding(20).background(Theme.soft,in:RoundedRectangle(cornerRadius:24))}
        NavigationLink{AIWorkshopView(initialKind:"quiz",presetSubject:item.subject,presetTopic:item.topic)}label:{Label("Yeni bir pratik dene",systemImage:"arrow.clockwise").font(.headline)}
        NavigationLink("Öğrenme belgelerim",value:Route.certificates)
    }}
    private func submit() async{busy=true;error=nil;defer{busy=false};if store.isScreenshotPreview{result=LearningFixtures.writtenResult;return};do{result=try await AIJobs.perform(store,permission:aiPermission,path:"/written-quizzes/"+item.id+"/submit",body:APIClient.encoder.encode(WrittenSubmission(answers:answers,aiConsent:true)),onPhase:{busyPhase=$0})}catch is CancellationError{}catch{self.error=error.localizedDescription}}
}

struct LessonMessage:Codable {var turn:Int;var question:String;var answer:String;var created:String}
struct LessonConversation:Codable {var messages:[LessonMessage]}
struct LessonQuestion:Encodable {var question:String;var turn:Int;var aiConsent:Bool}
struct LessonPlayerView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.peerReduceMotion)private var reduceMotion
    let item:LearningItem
    @State private var index=0
    @State private var showTeacher=false
    private var sections:[LessonSection]{item.content.sections ?? []}
    var body:some View{ScrollViewReader{proxy in ScrollView{LazyVStack(alignment:.leading,spacing:24){
        Color.clear.frame(height:1).id("lesson-top")
        if !sections.isEmpty{
            HStack{Label(item.subject,systemImage:"graduationcap").font(.subheadline);Spacer();Text("\(index+1) / \(sections.count)").font(.subheadline.bold()).monospacedDigit()}
            AppProgress(value:Double(index+1),total:Double(sections.count)).tint(Theme.blue)
            if index==0{Text(item.content.title).font(.largeTitle.bold());Text(item.content.summary ?? "").foregroundStyle(.secondary)}
            LessonToolsEntry(subject:item.subject,topic:sections[index].title,content:sections[index].body)
            Text(sections[index].title).font(.title2.bold())
            LessonRichText(sections[index].body).font(.body).lineSpacing(5).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
            VStack(alignment:.leading,spacing:12){Label("Şimdi sen düşün",systemImage:"lightbulb.fill").font(.headline);LessonRichText(sections[index].check);Button("Cevabımı Pip ile konuş"){showTeacher=true}.frame(minHeight:44)}.padding(20).background(Theme.blue.opacity(0.08),in:RoundedRectangle(cornerRadius:24))
            Button{showTeacher=true}label:{Label("Takıldığın yeri sor",systemImage:"bubble.left.and.text.bubble.right").font(.headline).frame(maxWidth:.infinity).padding(18).background(Theme.soft,in:RoundedRectangle(cornerRadius:20))}.buttonStyle(.plain)
            if index<sections.count-1{PrimaryButton(title:"Bir sonraki adım"){withAnimation(reduceMotion ? nil:.snappy){index+=1;proxy.scrollTo("lesson-top",anchor:.top)}}}else{
                Label("Konuyu keşfettin. Şimdi bildiklerini dene.",systemImage:"checkmark.circle.fill").foregroundStyle(Theme.lime)
                NavigationLink{AIWorkshopView(initialKind:"quiz",presetSubject:item.subject,presetTopic:item.topic)}label:{Label("Yazılı pratikle pekiştir",systemImage:"pencil.line").font(.headline).frame(maxWidth:.infinity).padding(20).foregroundStyle(.white).background(Theme.blue,in:RoundedRectangle(cornerRadius:20))}
            }
            if index>0{Button("Önceki bölüm"){index-=1;proxy.scrollTo("lesson-top",anchor:.top)}.frame(minHeight:44)}
            Text("AI öğretmen · Anlatımı ders kitabın ve öğretmeninle karşılaştır. Bölümleri okumak tek başına belge ilerlemesi kazandırmaz.").font(.caption).foregroundStyle(.secondary)
        }else{StatePanel(kind:.error,title:"Ders hazırlanamadı",message:"İçeriğini kitaplığından yeniden açabilirsin.")}
    }.padding(24).padding(.bottom,20)}.background(Theme.canvas)}.navigationTitle("Pip ile ders").navigationBarTitleDisplayMode(.inline).sheet(isPresented:$showTeacher){NavigationStack{LessonChatView(item:item)}}.sensoryFeedback(.selection,trigger:index)
        .task{
            #if DEBUG
            if GalleryFixture.page=="lesson-chat"{showTeacher=true}
            #endif
        }}
}
struct LessonChatView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    var item:LearningItem?=nil
    private var endpoint:String{item.map{"/lessons/"+$0.id+"/messages"} ?? "/pip/messages"}
    private var questionLimit:Int{item==nil ? 100:12}
    private var emptyPreview:Bool{
        #if DEBUG
        return GalleryFixture.page=="pip-empty"
        #else
        return false
        #endif
    }
    @State private var messages:[LessonMessage]=[]
    @State private var question=""
    @State private var aiPermission=AIPermissionGate()
    @State private var busy=false
    @State private var busyPhase="Pip hazırlanıyor…"
    @State private var loading=true
    @State private var error:String?
    @FocusState private var typing:Bool
    @Environment(\.peerReduceMotion)private var reduced
    private var canSend:Bool {!busy && !loading && messages.count<questionLimit && !question.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}
    var body:some View {
        ScrollViewReader{proxy in
            ScrollView{LazyVStack(alignment:.leading,spacing:22){
                HStack(spacing:14){PipImage(size:64,pose:.thinking);VStack(alignment:.leading,spacing:5){Text("Birlikte bir adım daha.").font(.headline);Text(item?.topic ?? "Sorunu sor, birlikte anlayalım.").font(.subheadline).foregroundStyle(.secondary)}}.frame(maxWidth:.infinity,alignment:.leading).padding(.bottom,4)
                if loading{CardListSkeleton()}
                if messages.isEmpty && !loading{
                    VStack(alignment:.leading,spacing:14){Text("Hangi adımda takıldın?").font(.title2.bold());Text("Sorunu yaz veya çözümünü anlat. Önce bir ipucu, sonra birlikte bir örnek.").font(.subheadline).foregroundStyle(.secondary);ForEach(["Bir örnek daha anlat","En sık yapılan hatayı açıkla"],id:\.self){prompt in Button{question=prompt;typing=true}label:{HStack{Text(prompt).font(.subheadline.weight(.medium));Spacer();Image(systemName:"arrow.up.left").font(.caption)}.padding(15).background(.white,in:RoundedRectangle(cornerRadius:16))}.buttonStyle(PressButtonStyle())}}
                }
                ForEach(messages,id:\.turn){m in
                    VStack(alignment:.leading,spacing:16){
                        HStack{Spacer(minLength:24);Text(m.question).font(.body).padding(16).foregroundStyle(.white).background(Theme.blue,in:RoundedRectangle(cornerRadius:22)).textSelection(.enabled)}
                        HStack(alignment:.top,spacing:10){Image(systemName:"graduationcap.fill").font(.system(size:14)).foregroundStyle(Theme.blue).frame(width:30,height:30).background(Theme.accentSurface,in:Circle()).accessibilityHidden(true);VStack(alignment:.leading,spacing:9){Text("Pip · AI öğretmen").font(.caption.weight(.semibold)).foregroundStyle(.secondary);LessonRichText(m.answer).lineSpacing(5).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)}.padding(18).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:22))}
                    }.id(m.turn).transition(.opacity.combined(with:.move(edge:.bottom)))
                }
                if let error{VStack(alignment:.leading,spacing:10){Label(error,systemImage:"wifi.exclamationmark").font(.subheadline).foregroundStyle(.secondary);Button(question.isEmpty ? "Sohbeti yenile":"Tekrar gönder"){Task{if question.isEmpty{await load()}else{await send()}}}.font(.subheadline.weight(.semibold)).frame(minHeight:44).disabled(busy || loading)}.padding(17).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:19))}
                if busy{HStack(spacing:12){AppProgress();Text(busyPhase).font(.subheadline).foregroundStyle(.secondary)}.padding(16).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:20))}
                if messages.count>=questionLimit{Text("Bu sohbeti tamamladın. Dersi tekrar açabilir veya yeni bir pratikle devam edebilirsin.").font(.subheadline).foregroundStyle(.secondary)}
                Text("AI yanıtlarını kaynaklarınla karşılaştır. Kişisel bilgi paylaşma.").font(.caption).foregroundStyle(.secondary).frame(maxWidth:.infinity).layoutAuditID("last.lesson-chat").id("end")
            }.padding(20)}.scrollDismissesKeyboard(.interactively)
            .onChange(of:messages.count){_,_ in withAnimation(reduced ? nil:.easeOut(duration:0.22)){proxy.scrollTo("end",anchor:.bottom)}}
            .onChange(of:busy){_,value in if value{withAnimation(reduced ? nil:.easeOut(duration:0.18)){proxy.scrollTo("end",anchor:.bottom)}}}
        }
        .safeAreaInset(edge:.bottom,spacing:0){BottomActionBar{
            HStack(alignment:.bottom,spacing:10){TextField("Pip’e bir soru sor…",text:$question,axis:.vertical).lineLimit(1...4).focused($typing).padding(14).background(Theme.canvas,in:RoundedRectangle(cornerRadius:20)).accessibilityIdentifier("lesson-chat.input").onChange(of:question){_,value in if value.count>1600{question=String(value.prefix(1600))}};Button{Task{await send()}}label:{Image(systemName:"arrow.up").font(.system(size:19,weight:.semibold)).foregroundStyle(canSend ? Color.white:Color.secondary).frame(width:46,height:46).background(canSend ? Theme.blue:Color(uiColor:.systemGray5),in:Circle())}.buttonStyle(PressButtonStyle()).disabled(!canSend).accessibilityLabel("Pip’e gönder")}
            Text("\(messages.count)/\(questionLimit) soru · \(question.count)/1600 karakter").font(.caption2).foregroundStyle(.secondary).monospacedDigit().frame(maxWidth:.infinity,alignment:.trailing)
        }.layoutAuditID("action.lesson-chat")}
        .aiPermissionPrompt(aiPermission).background(Theme.canvas).navigationTitle("Pip ile konuş").navigationBarTitleDisplayMode(.inline)
        .peerRefreshable{await load()}.toolbar{ToolbarItemGroup(placement:.topBarTrailing){if item==nil{NavigationLink{PipIntroductionView()}label:{Image(systemName:"info.circle")}.accessibilityLabel("Pip hakkında")}else{Button("Bitti"){dismiss()}}}}.task{await load()}
        .sensoryFeedback(.success,trigger:messages.count)
        #if DEBUG
        .modifier(LayoutAuditProbe())
        #endif
    }
    private func load() async{loading=true;error=nil;defer{loading=false};if store.isScreenshotPreview{messages=emptyPreview ? []:LearningFixtures.lessonMessages;return};do{let reply:LessonConversation=try await store.socialRequest("GET",endpoint);messages=reply.messages}catch is CancellationError{}catch{self.error=error.localizedDescription}}
    private func send() async{busy=true;error=nil;typing=false;defer{busy=false};if store.isScreenshotPreview{messages.append(LessonMessage(turn:messages.count,question:question,answer:"Örnek modundasın. Gerçek bir ders için hesabınla giriş yap.",created:"2026-10-11"));question="";return};do{let reply:LessonConversation=try await AIJobs.perform(store,permission:aiPermission,path:endpoint,body:APIClient.encoder.encode(LessonQuestion(question:question,turn:messages.count,aiConsent:true)),onPhase:{busyPhase=$0});messages=reply.messages;question=""}catch is CancellationError{}catch{
        let failure=error.localizedDescription,draft=question,oldCount=messages.count
        if let latest:LessonConversation=try? await store.socialRequest("GET",endpoint,fresh:true){messages=latest.messages;if messages.count>oldCount && messages.last?.question==draft{question="";self.error=nil;return}}
        self.error=failure
    }}
}

#if DEBUG
// Fixed examples for screenshots and explicit test mode; no real credits are awarded.
#endif
extension LearningFixtures {
    static var writtenItem:LearningItem{LearningItem(id:"sample-written",kind:"written",subject:"Matematik",topic:"Bileşke fonksiyonlar",content:LearningContent(title:"Çözüm yolunu anlat",questions:(0..<5).map{_ in AIQuestion(prompt:"f(x)=2x+1 ve g(x)=x+3 için f(g(x)) ifadesini bul. İşlem sırasını neden böyle seçtiğini açıkla.",options:[])}),created:"2026-10-11")}
    static var writtenResult:WrittenResult{WrittenResult(score:8,total:10,passed:true,grades:(0..<5).map{i in WrittenGrade(score:i==4 ? 0:2,feedback:i==4 ? "Önce içteki fonksiyonu uygulamayı yeniden deneyelim.":"İşlem sırasını doğru seçtin ve yerine koyma adımını açıkladın.",expected:"Önce g(x)=x+3. Sonra f(g(x))=2(x+3)+1=2x+7. İçteki fonksiyon dıştakine girdi olur.",prompt:"f(g(x)) nasıl bulunur?",answer:"Önce g(x) değerini bulurum. f içindeki x yerine x+3 yazarım: 2(x+3)+1 = 2x+7.")},completedLessons:8)}
    static var lessonItem:LearningItem{LearningItem(id:"sample-lesson",kind:"lesson",subject:"Matematik",topic:"Bileşke fonksiyonlar",content:LearningContent(title:"İki fonksiyon, bir yolculuk.",summary:"Bu derste iki işlemin birbirine nasıl girdi olduğunu keşfedeceksin.",points:["İçteki fonksiyon önce uygulanır","Çıktı bir sonraki işlemin girdisi olur","Sıra değişirse sonuç değişebilir"],checkQuestions:["g(f(x)) aynı sonucu verir mi?"],sections:[LessonSection(title:"Önce içteki adım",body:"Bir fonksiyonu küçük bir makine gibi düşün: bir sayı girer, bir sayı çıkar. Bileşke fonksiyonda ilk makinenin çıktısı ikinciye girer.\n\n**Örnek:** f(x)=2x+1, g(x)=x+3. f(g(2)) için önce g(2)=5 buluruz. Sonra f(5)=11.\n\nYaygın hata: f ile başlamak. Parantezin en içinden ilerle.",check:"Aynı fonksiyonlarla f(g(4)) kaç olur? Çözüm yolunu anlat."),LessonSection(title:"Bir sayının yerine ifade koy",body:"f(g(x)) için f içindeki her x yerine g(x) yaz.\n\nf(g(x)) = 2(x+3)+1 = 2x+7. Parantezi dağıtırken 3 de 2 ile çarpılır.",check:"g(f(x)) ifadesini bul. Neden sonuç farklı?"),LessonSection(title:"Kendi örneğini çöz",body:"h(x)=x², k(x)=x+1 olsun. h(k(x))=(x+1)² olur.\n\n(x+1)² = x²+2x+1. Kareyi yalnızca x'e uygulamak aradaki terimi kaybettirir.",check:"h(k(3)) ve k(h(3)) değerlerini karşılaştır.")]),created:"2026-10-11")}
    static var lessonMessages:[LessonMessage]{[LessonMessage(turn:0,question:"Neden önce g(x) ile başlıyoruz?",answer:"Çünkü f(g(x)) ifadesinde g(x), f'nin girdisidir. Bir tost yaparken önce ekmeği hazırlayıp sonra makineye koymak gibi.\n\nx=2 için önce g(2)=5, sonra f(5)=11. Şimdi sen dene: x=4 için hangi iki adımı izlersin?",created:"2026-10-11")]}
    static var stats:LearningStats{LearningStats(attempts:10,accuracy:84,weekly:[0,1,2,0,1,2,1].enumerated().map{i,n in PracticeDay(day:"2026-10-\(String(format:"%02d",5+i))",count:n)},subjects:[SubjectProgress(subject:"Matematik",attempts:7,passed:5),SubjectProgress(subject:"İngilizce",attempts:3,passed:2)])}
}

struct AIJob<Result:Decodable & Sendable>:Decodable,Sendable {var id:String;var status:String;var phase:String;var result:Result?;var error:String?}
@MainActor enum AIJobs {
    private static func transient(_ error:Error)->Bool{guard let error=error as? APIError else{return false};return error.statusCode==nil || [408,502,503,504].contains(error.statusCode ?? 0)}
    static func perform<Result:Decodable & Sendable>(_ store:AppStore,permission:AIPermissionGate,path:String,body:Data,onPhase:(String)->Void = {_ in}) async throws ->Result {
        guard await permission.request(for:store) else{throw CancellationError()}
        try Task.checkCancellation()
        let payload=try JSONSerialization.jsonObject(with:body)
        let data=try JSONSerialization.data(withJSONObject:["path":path,"payload":payload,"requestID":UUID().uuidString])
        let initial:AIJob<Result>
        do{initial=try await store.socialRequest("POST","/ai/jobs",body:data)}
        catch{guard transient(error) else{throw error};onPhase("Bağlantıyı yeniliyorum. İsteğin güvende…");try await Task.sleep(for:.seconds(1));initial=try await store.socialRequest("POST","/ai/jobs",body:data)}
        var job=initial,failures=0
        for _ in 0..<210 {
            try Task.checkCancellation();onPhase(job.phase)
            if job.status=="succeeded",let result=job.result{return result}
            if job.status=="failed"{throw APIError(message:job.error ?? "AI işlemi tamamlanamadı.")}
            try await Task.sleep(for:.seconds(failures>0 ? min(6,2+failures):2))
            do{job=try await store.socialRequest("GET","/ai/jobs/"+job.id,fresh:true);failures=0}
            catch{guard transient(error),failures<5 else{throw error};failures+=1;onPhase("Bağlantı yenileniyor. Pip isteğin üzerinde çalışmaya devam ediyor…")}
        }
        throw APIError(message:"Pip hâlâ çalışıyor. Öğrenme defterini kontrol et; aynı isteği tekrar gönderirsen devam eden işleme bağlanırsın.")
    }
}

struct BackendHealth:Decodable {var status:String;var service:String;var auth:String?;var apiVersion:String?;var aiModel:String?;var aiConfigured:Bool?;var clerkIssuer:String?}
// Account-scoped study tools. The server owns elapsed time and bookmark persistence.
struct LearningLibrary:Codable {var items:[LearningItem]=[];var bookmarkedIDs:[String]=[]}
struct FocusRecord:Codable,Identifiable {var id:String;var subject:String;var topic:String;var duration:Int;var status:String;var elapsedSeconds:Int;var remainingSeconds:Int;var note:String;var created:String}
struct FocusSummary:Codable {var sessions:[FocusRecord]=[]}
struct FocusStart:Encodable {var subject:String;var topic:String;var duration:Int}
struct FocusReflection:Encodable {var note:String}

struct LearningLibraryView:View {
    @Environment(AppStore.self)private var store
    @State private var library=LearningLibrary()
    @State private var search=""
    @State private var savedOnly=false
    @State private var kind="all"
    @State private var loading=true
    @State private var changing:Set<String>=[]
    @State private var error:String?
    @State private var newNote=false
    private var filtered:[LearningItem]{library.items.filter{(!savedOnly || library.bookmarkedIDs.contains($0.id)) && (kind=="all" || $0.kind==kind) && (search.isEmpty || ($0.content.title+" "+$0.subject+" "+$0.topic).localizedCaseInsensitiveContains(search))}}
    var body:some View {
        AppList {
            AppSection {AppSearchField(placeholder:"Konu, ders veya başlık ara",text:$search);AppChoiceField("İçerik türü",selection:$kind,choices:[AppChoice(value:"all",title:"Tüm içerikler"),AppChoice(value:"lesson",title:"Dersler"),AppChoice(value:"quiz",title:"Quizler"),AppChoice(value:"written",title:"Yazılı pratikler"),AppChoice(value:"notes",title:"Notlar"),AppChoice(value:"plan",title:"Planlar")]);AppChoiceField("Kitaplık",selection:$savedOnly,choices:[AppChoice(value:false,title:"Tümü"),AppChoice(value:true,title:"Kaydedilenler")],segments:true)}.listRowBackground(Color.clear).listRowInsets(EdgeInsets(top:4,leading:0,bottom:4,trailing:0))
            if store.isScreenshotPreview{Label("Örnek kitaplık",systemImage:"info.circle").font(.caption).foregroundStyle(.secondary)}
            if let error {AppSection{Label(error,systemImage:"exclamationmark.circle").font(.subheadline).foregroundStyle(.red);Button("Yeniden dene"){Task{await load()}}}}
            if loading{AppProgress("Kitaplığın yükleniyor…")}
            else if filtered.isEmpty {StatePanel(kind:.empty,title:savedOnly ? "Bir favoriyle başla":"Henüz bir sayfa yok",message:search.isEmpty ? "Derslerini kaydet veya kendi çalışma notunu ekle.":"Aramanı ya da içerik filtresini genişlet.")}
            ForEach(filtered){item in
                HStack(spacing:12){NavigationLink(value:Route.learningItem(item.id)){HStack(spacing:13){Image(systemName:item.kind=="notes" ? "note.text":"book.closed").font(.title3).foregroundStyle(Theme.accent).frame(width:40,height:44);VStack(alignment:.leading,spacing:5){Text(item.content.title).font(.headline);Text(item.subject+" · "+item.topic).font(.caption).foregroundStyle(.secondary)}}};Button{Task{await bookmark(item)}}label:{Image(systemName:library.bookmarkedIDs.contains(item.id) ? "bookmark.fill":"bookmark").frame(width:44,height:44)}.buttonStyle(.borderless).disabled(changing.contains(item.id)).accessibilityLabel(library.bookmarkedIDs.contains(item.id) ? "Kaydedilenlerden kaldır":"Kaydet")}
                .swipeActions(edge:.trailing){Button{Task{await bookmark(item)}}label:{Label("Kaydet",systemImage:"bookmark")}.tint(Theme.accent)}
            }
            AppSection{Text("Son 500 içeriğin gösterilir. Kaydedilenler hesabınla eşitlenir.").font(.caption).foregroundStyle(.secondary)}
        }.listStyle(.insetGrouped).navigationTitle("Kitaplığım").navigationBarTitleDisplayMode(.large).scrollDismissesKeyboard(.interactively)
            .toolbar{ToolbarItemGroup(placement:.topBarTrailing){Button{newNote=true}label:{Image(systemName:"square.and.pencil")}.accessibilityLabel("Yeni not")}}
            .sheet(isPresented:$newNote){PersonalNoteEditor{await load()}}
            .task{await load()}.peerRefreshable{await load()}
    }
    private func load() async{loading=true;defer{loading=false};if store.isScreenshotPreview{library.items=LearningFixtures.summary.items;library.bookmarkedIDs=library.items.first.map{[$0.id]} ?? [];return};do{library=try await store.socialRequest("GET","/learning/library");error=nil}catch is CancellationError{}catch{self.error=error.localizedDescription}}
    private func bookmark(_ item:LearningItem) async {guard !changing.contains(item.id) else{return};changing.insert(item.id);defer{changing.remove(item.id)};let saved=library.bookmarkedIDs.contains(item.id);if store.isScreenshotPreview{if saved{library.bookmarkedIDs.removeAll{$0==item.id}}else{library.bookmarkedIDs.append(item.id)};return};do{let _:LearningLibrary=try await store.socialRequest(saved ? "DELETE":"PUT","/learning/bookmarks/"+item.id,body:saved ? nil:APIClient.encoder.encode([String:String]()));if saved{library.bookmarkedIDs.removeAll{$0==item.id}}else{library.bookmarkedIDs.append(item.id)};error=nil}catch is CancellationError{}catch{self.error=error.localizedDescription}}
}
struct PersonalNoteEditor:View {
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    var didSave:() async ->Void
    @State private var title=""
    @State private var topic=""
    @State private var subject="Matematik"
    @State private var text=""
    @State private var busy=false
    @State private var error:String?
    private struct Note:Encodable{var title:String;var text:String;var subject:String;var topic:String}
    var body:some View{NavigationStack{AppForm{AppSection("Çalışma notun"){TextField("Başlık",text:$title);AppChoiceField("Ders",selection:$subject,options:allSubjects);TextField("Konu",text:$topic)};AppSection{AppTextEditor(text:$text).frame(minHeight:180).accessibilityLabel("Not metni").onChange(of:text){_,s in if s.count>6000{text=String(s.prefix(6000))}}}header:{Text("Notların")}footer:{Text("Kendi sözlerinle yaz. Bu not AI hizmetine gönderilmez.")};if let error{Text(error).foregroundStyle(.red)}}.navigationTitle("Yeni not").navigationBarTitleDisplayMode(.inline).toolbar{ToolbarItem(placement:.cancellationAction){Button("Vazgeç"){dismiss()}.disabled(busy)};ToolbarItem(placement:.confirmationAction){Button(busy ? "Kaydediliyor…":"Kaydet"){Task{await save()}}.disabled(busy || title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || topic.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || text.trimmingCharacters(in:.whitespacesAndNewlines).count<10)}}}}
    private func save() async{busy=true;defer{busy=false};if store.isScreenshotPreview{error="Bu ekran bir önizleme. Not kaydetmek için gerçek hesabınla giriş yap.";return};do{let _:LearningSummary=try await store.socialRequest("POST","/learning/notes",body:APIClient.encoder.encode(Note(title:title,text:text,subject:subject,topic:topic)));await didSave();dismiss()}catch is CancellationError{}catch{self.error=error.localizedDescription}}
}

struct FocusSessionView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.scenePhase)private var scenePhase
    @State private var summary=FocusSummary()
    @State private var snapshot=Date()
    @State private var subject="Matematik"
    @State private var topic=""
    @State private var duration=25
    @State private var busy=false
    @State private var error:String?
    @State private var finishSheet=false
    @State private var reflection=""
    @State private var cancelConfirm=false
    @State private var completed=false
    private let previewActive:Bool
    init(previewActive:Bool=false){self.previewActive=previewActive}
    private var active:FocusRecord?{summary.sessions.first{["running","paused"].contains($0.status)}}
    private var history:[FocusRecord]{summary.sessions.filter{$0.status=="completed"}}
    var body:some View {
        AppList {
            if store.isScreenshotPreview{Label("Örnek odak alanı",systemImage:"info.circle").font(.caption).foregroundStyle(.secondary)}
            if let error{AppSection{Label(error,systemImage:"exclamationmark.circle").font(.subheadline).foregroundStyle(.red);Button("Yeniden dene"){Task{await load()}}}}
            if completed{AppSection{Label("Bir odak oturumu daha tamamlandı.",systemImage:"checkmark.circle.fill").foregroundStyle(Theme.accent).font(.headline)}}
            if let session=active {
                AppSection {
                    VStack(spacing:20){Text(session.topic).font(.title2.weight(.semibold)).multilineTextAlignment(.center);Text(session.subject).font(.subheadline).foregroundStyle(.secondary)
                        TimelineView(.periodic(from:.now,by:1)){context in let elapsed=elapsed(session,at:context.date);let remaining=max(0,session.duration*60-elapsed);ZStack{Circle().stroke(Theme.accent.opacity(0.08),lineWidth:10);Circle().trim(from:0,to:Double(elapsed)/Double(session.duration*60)).stroke(Theme.accent,style:StrokeStyle(lineWidth:10,lineCap:.round)).rotationEffect(.degrees(-90));VStack(spacing:8){Text(clock(remaining)).font(.system(size:42,weight:.medium,design:.default)).monospacedDigit();Text(session.status=="paused" ? "Duraklatıldı":remaining==0 ? "Süren tamamlandı":"Odak zamanı").font(.caption).foregroundStyle(.secondary)}}.frame(width:210,height:210).accessibilityElement(children:.ignore).accessibilityLabel("Kalan süre "+clock(remaining))}
                        HStack{Button{Task{await action(session.status=="paused" ? "resume":"pause")}}label:{Label(session.status=="paused" ? "Devam et":"Duraklat",systemImage:session.status=="paused" ? "play.fill":"pause.fill")}.buttonStyle(AppActionStyle()).controlSize(.large);Button("Tamamla"){reflection="";error=nil;finishSheet=true}.buttonStyle(AppActionStyle(prominent:true)).controlSize(.large)}.disabled(busy)
                        Button("Oturumu iptal et",role:.destructive){cancelConfirm=true}.font(.subheadline).frame(minHeight:44).disabled(busy)
                    }.frame(maxWidth:.infinity).padding(.vertical,20)
                }
            } else {
                AppSection{HStack(spacing:18){Image(systemName:"timer").font(.system(size:36,weight:.light)).foregroundStyle(Theme.accent);VStack(alignment:.leading,spacing:7){Text("Bir konuya yer aç.").font(.title2.weight(.semibold));Text("Kısa bir süre seç. Dikkatini tek bir konuya ver.").font(.subheadline).foregroundStyle(.secondary)}}.padding(.vertical,8)}
                AppSection("Bugünkü odağın"){AppChoiceField("Ders",selection:$subject,options:allSubjects);TextField("Çalışmak istediğin konu",text:$topic);AppChoiceField("Süre",selection:$duration,options:[5,10,15,25,45,60],label:{"\($0) dakika"})}
                AppSection{PrimaryButton(title:busy ? "Hazırlanıyor…":"Odak oturumunu başlat"){Task{await start()}}.disabled(busy || topic.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty).padding(.vertical,5)}footer:{Text("Odak süren hesabında saklanır. Quiz başarısı veya katılım belgesi için ders sayısına eklenmez.")}
            }
            AppSection("Odak geçmişin") {
                if history.isEmpty{Text("İlk tamamladığın oturum burada görünür.").font(.subheadline).foregroundStyle(.secondary)}
                ForEach(history){record in FocusHistoryRow(record:record)}
            }
        }.listStyle(.insetGrouped).navigationTitle("Odak").navigationBarTitleDisplayMode(.large)
            .task{topic=store.data.profile.topic;subject=store.data.profile.needs.first ?? "Matematik";await load()}
            .onChange(of:scenePhase){_,value in if value == .active{Task{await load()}}}
            .peerRefreshable{await load()}
            .confirmationDialog("Bu odak oturumu iptal edilsin mi?",isPresented:$cancelConfirm,titleVisibility:.visible){Button("Oturumu iptal et",role:.destructive){Task{await action("cancel")}}}
            .sheet(isPresented:$finishSheet){NavigationStack{AppForm{AppSection{AppTextEditor(text:$reflection).frame(minHeight:150).accessibilityLabel("Odak yansıman").onChange(of:reflection){_,text in if text.count>1000{reflection=String(text.prefix(1000))}}}header:{Text("Ne öğrendin?")}footer:{Text("İsteğe bağlı. Bir sonraki oturum için kendine küçük bir not bırak.")};if let error{Text(error).foregroundStyle(.red)}}.navigationTitle("Küçük bir değerlendirme").navigationBarTitleDisplayMode(.inline).toolbar{ToolbarItem(placement:.cancellationAction){Button("Vazgeç"){finishSheet=false}.disabled(busy)};ToolbarItem(placement:.confirmationAction){Button("Kaydet"){Task{await action("complete")}}.disabled(busy)}}}.presentationDetents([.medium,.large])}
    }
    private func elapsed(_ record:FocusRecord,at date:Date)->Int{min(record.duration*60,record.elapsedSeconds+(record.status=="running" ? max(0,Int(date.timeIntervalSince(snapshot))):0))}
    private func clock(_ seconds:Int)->String{String(format:"%02d:%02d",seconds/60,seconds%60)}
    private func fixture(active:Bool)->FocusSummary{var records=[FocusRecord(id:"focus-preview-done",subject:"Matematik",topic:"Fonksiyonlar",duration:25,status:"completed",elapsedSeconds:1500,remainingSeconds:0,note:"Bileşke fonksiyonlarda önce içteki işlemi yapıyorum.",created:"2026-10-11T12:00:00Z")];if active{records.insert(FocusRecord(id:"focus-preview-active",subject:"Fizik",topic:"Hareket ve kuvvet",duration:25,status:"running",elapsedSeconds:287,remainingSeconds:1213,note:"",created:"2026-10-11T12:00:00Z"),at:0)};return FocusSummary(sessions:records)}
    private func load() async{guard !busy else{return};if store.isScreenshotPreview{if summary.sessions.isEmpty{summary=fixture(active:previewActive);snapshot=Date()};return};do{summary=try await store.socialRequest("GET","/focus-sessions");snapshot=Date();error=nil}catch is CancellationError{}catch{self.error=error.localizedDescription}}
    private func start() async{guard !busy else{return};busy=true;defer{busy=false};if store.isScreenshotPreview{summary=fixture(active:true);snapshot=Date();return};do{summary=try await store.socialRequest("POST","/focus-sessions",body:APIClient.encoder.encode(FocusStart(subject:subject,topic:topic,duration:duration)));snapshot=Date();completed=false;error=nil}catch is CancellationError{}catch{self.error=error.localizedDescription}}
    private func action(_ action:String) async{guard let session=active,!busy else{return};busy=true;defer{busy=false};if store.isScreenshotPreview{if let i=summary.sessions.firstIndex(where:{$0.id==session.id}){summary.sessions[i].elapsedSeconds=elapsed(session,at:Date());summary.sessions[i].status=action=="pause" ? "paused":action=="resume" ? "running":action=="complete" ? "completed":"cancelled";summary.sessions[i].note=reflection;snapshot=Date();if action=="complete"{finishSheet=false;completed=true}};return};do{summary=try await store.socialRequest("POST","/focus-sessions/"+session.id+"/"+action,body:APIClient.encoder.encode(FocusReflection(note:reflection)));snapshot=Date();error=nil;if action=="complete"{completed=true;finishSheet=false}}catch is CancellationError{}catch{self.error=error.localizedDescription}}
}

struct FocusHistoryRow:View {
    let record:FocusRecord
    private var duration:String{String(format:"%02d:%02d",record.elapsedSeconds/60,record.elapsedSeconds%60)}
    var body:some View{VStack(alignment:.leading,spacing:7){HStack{Text(record.topic).font(.headline);Spacer();Text(duration).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.accent)};Text(record.subject+" · "+String(record.created.prefix(10))).font(.caption).foregroundStyle(.secondary);if !record.note.isEmpty{Text(record.note).font(.subheadline).foregroundStyle(.secondary)}}.padding(.vertical,5)}
}
