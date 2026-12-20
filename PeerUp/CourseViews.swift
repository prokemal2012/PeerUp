import SwiftUI
import WebKit

// Legacy course character indices all resolve to a still pose of Pip.
struct CompanionArt:View {
    var index:Int=0;var size:CGFloat=96
    var body:some View {PipImage(size:size,pose:[PipPose.reading,.laptop,.graduate,.thinking][abs(index % 4)])}
}
struct PipStoryView:View {var body:some View{LessonChatView()}}
struct PipIntroductionView:View {
    var body:some View {
        ScrollView{VStack(alignment:.leading,spacing:24){
            PipImage(size:205,pose:.hello).frame(maxWidth:.infinity).padding(.top,10)
            VStack(alignment:.leading,spacing:10){Text("Bir merak daha.").font(.largeTitle.bold());Text("Ben Pip. Okurken, düşünürken ve yeni bir şey başarırken yanındayım.").font(.body).foregroundStyle(.secondary)}
            PipSpeech(text:"Bilmediğin bir şeyi sormak, ilk uçuşun olabilir.",tailTop:true)
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:14){
                scene(.reading,title:"Birlikte öğren",detail:"Konuyu küçük adımlarla keşfet.")
                scene(.writing,title:"Kendini dene",detail:"Çözümünü kendi kelimelerinle anlat.")
                scene(.thinking,title:"Sormaktan çekinme",detail:"Takıldığında birlikte tekrar bakalım.")
                scene(.celebrate,title:"İlerlemeni kutla",detail:"Her küçük adımın bir karşılığı var.")
            }
            Text("Learn together, Rise together").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.blue).frame(maxWidth:.infinity).padding(.vertical,10).layoutAuditID("last.pip")
        }.padding(24)}.background(Theme.canvas).navigationTitle("Pip ile tanış").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge:.bottom){BottomActionBar{NavigationLink(value:Route.courseBuilder){Label("Birlikte başlayalım",systemImage:"arrow.right").font(.headline).padding(17).frame(maxWidth:.infinity).foregroundStyle(.white).background(Theme.blue,in:RoundedRectangle(cornerRadius:17))}.buttonStyle(PressButtonStyle()).layoutAuditID("action.pip")}}
    }
    private func scene(_ pose:PipPose,title:String,detail:String)->some View{VStack(alignment:.leading,spacing:10){PipImage(size:104,pose:pose).frame(maxWidth:.infinity);Text(title).font(.subheadline.weight(.semibold));Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}.padding(16).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).background(.white,in:RoundedRectangle(cornerRadius:22))}
}
struct CourseNode:Codable,Identifiable,Hashable {var id:String;var title:String;var goal:String;var minutes:Int;var index:Int;var completed:Bool;var locked:Bool;var mascot:Int}
struct LearningCourse:Codable,Identifiable,Hashable {
    var id:String;var subject:String;var description:String;var level:String;var dailyMinutes:Int;var title:String;var summary:String;var lessons:[CourseNode];var completedLessons:Int;var created:String;var units:[CourseUnit]?;var difficulty:String?;var checkpoints:[RoadCheckpoint]?=nil
}
struct CourseCollection:Decodable {var courses:[LearningCourse]}
struct CourseRequest:Encodable {var subject:String;var description:String;var level:String;var dailyMinutes:Int;var aiConsent:Bool;var difficulty:String="Dengeli"}
struct TeachingVideo:Codable,Identifiable {var id:String;var title:String;var publisher:String;var language:String;var url:String}
struct CourseLesson:Codable {var id:String;var title:String;var goal:String;var minutes:Int;var index:Int;var completed:Bool;var locked:Bool;var mascot:Int;var body:String;var questions:[AIQuestion];var videos:[TeachingVideo];var teaching:CourseTeaching?;var ready:Bool?;var subject:String?=nil
    var toolsText:String{[body,teaching?.concept,teaching?.example.prompt,teaching?.practice.prompt].compactMap{$0}.joined(separator:"\n")}
    var recallCards:[LessonRecallCard]{teaching?.sections?.map{LessonRecallCard(question:$0.check,answer:$0.answer)} ?? []}
}
struct CourseResult:Decodable {var score:Int;var total:Int;var passed:Bool;var answers:[Int];var questions:[AIQuestion];var course:LearningCourse}

struct CoursesView:View {
    @Environment(AppStore.self)private var store
    @State private var courses:[LearningCourse]=[]
    @State private var loading=true
    @State private var error:String?
    var body:some View {ScrollView{LazyVStack(alignment:.leading,spacing:22){HStack{VStack(alignment:.leading,spacing:8){Text("Bir merak.\nYepyeni bir yol.").font(.largeTitle.bold());Text("Anlat, derslerini birlikte oluşturalım.").font(.subheadline).foregroundStyle(.secondary)};Spacer();CompanionArt(index:0,size:105).background{DecorativeArt(kind:.clouds).frame(width:120,height:70).offset(y:25)}};NavigationLink(value:Route.courseBuilder){Label("Yeni öğrenme yolu",systemImage:"plus").font(.headline).frame(maxWidth:.infinity).padding(18).foregroundStyle(.white).background(Theme.blue,in:RoundedRectangle(cornerRadius:18))}.buttonStyle(PressButtonStyle());NavigationLink(value:Route.pip){HStack{Text("Pip ile konuş");Spacer();Image(systemName:"arrow.right")}.font(.subheadline).padding(16).background(.white,in:RoundedRectangle(cornerRadius:18))};if loading && courses.isEmpty{CardListSkeleton()};if let error{StatePanel(kind:.error,title:"Yollarını açamadık",message:error,actionTitle:"Yeniden dene",action:{Task{await load()}})};if !loading && courses.isEmpty && error==nil{StatePanel(kind:.empty,title:"İlk yolun seni bekliyor",message:"Öğrenmek istediğin konuyu anlat. Derslerin, kısa pratiklerin ve bir sonraki adımın hazır olsun.",mascot:.backpack)};ForEach(courses){course in NavigationLink(value:Route.course(course.id)){VStack(alignment:.leading,spacing:15){HStack{Text(course.subject.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(Theme.blue);Spacer();Text("\(course.completedLessons)/\(course.lessons.count)").font(.caption.bold())};Text(course.title).font(.title2.bold()).foregroundStyle(.primary);Text(course.summary).font(.subheadline).foregroundStyle(.secondary).lineLimit(3);AppProgress(value:Double(course.completedLessons),total:Double(course.lessons.count)).tint(Theme.blue);Label("Yoluna devam et",systemImage:"arrow.right").font(.subheadline.bold())}.padding(22).background(.white,in:RoundedRectangle(cornerRadius:24)).overlay(RoundedRectangle(cornerRadius:24).stroke(Color.black.opacity(0.07)))}.buttonStyle(PressButtonStyle())}}.padding(20)}.background(Theme.canvas).navigationTitle("Öğrenme yollarım").navigationBarTitleDisplayMode(.inline).task{await load()}.peerRefreshable{await load()}}
    private func load() async{loading=true;defer{loading=false};if store.isScreenshotPreview{courses=CourseFixtures.isEmpty ? []:[CourseFixtures.course];error=CourseFixtures.error;return};do{let r:CourseCollection=try await store.socialRequest("GET","/courses");courses=r.courses;error=nil}catch is CancellationError{}catch{self.error=error.localizedDescription}}
}
struct CourseBuilderView:View {
    @Environment(AppStore.self)private var store
    @State private var description=""
    @State private var subject="Matematik"
    @State private var level="Başlangıç"
    @State private var difficulty="Dengeli"
    @State private var minutes=10
    @State private var aiPermission=AIPermissionGate()
    @State private var busy=false
    @State private var phase="Yolun hazırlanıyor…"
    @State private var error:String?
    @State private var course:LearningCourse?
    init(){
        #if DEBUG
        if GalleryFixture.page=="course-builder" || GalleryFixture.page=="ai-permission"{_description=State(initialValue:"Bileşke fonksiyonları sıfırdan anlayıp kendi başıma soru çözmek istiyorum.")}
        if GalleryFixture.page=="course-generating"{_busy=State(initialValue:true)}
        if GalleryFixture.page=="course-error"{_error=State(initialValue:"AI hizmeti şu an yanıt veremiyor. Yazdığın hedef duruyor; biraz sonra tekrar dene.")}
        #endif
    }
    private var ready:Bool {description.trimmingCharacters(in:.whitespacesAndNewlines).count>=12}
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:24) {
                HStack(spacing:18){PipImage(size:88,pose:.backpack);VStack(alignment:.leading,spacing:8){Text("Neyi öğrenmek istiyorsun?").font(.title.bold()).tracking(-0.5);Text("Hedefini anlat. İlk adımı birlikte bulalım.").font(.subheadline).foregroundStyle(.secondary)}}
                VStack(alignment:.leading,spacing:14){
                    HStack{Text("Neyi başarmak istiyorsun?").font(.headline);Spacer();Image(systemName:"pencil.line").foregroundStyle(.tertiary)}
                    AppTextEditor(text:$description).frame(minHeight:145).scrollContentBackground(.hidden).accessibilityLabel("Öğrenmek istediğin konu ve hedef").accessibilityIdentifier("course.description").onChange(of:description){_,value in if value.count>1000{description=String(value.prefix(1000))}}
                    HStack{Text(ready ? "Başlamak için hazırsın":"Ne bildiğini ve ulaşmak istediğin hedefi yaz.").font(.caption).foregroundStyle(.secondary);Spacer();Text("\(description.count)/1000").font(.caption2).monospacedDigit().foregroundStyle(.tertiary)}
                }.padding(20).background(.white,in:RoundedRectangle(cornerRadius:24)).overlay(RoundedRectangle(cornerRadius:24).strokeBorder(Color.primary.opacity(0.07)))
                if description.isEmpty {
                    VStack(alignment:.leading,spacing:10){Text("Bir fikirle başla").font(.caption.weight(.semibold)).foregroundStyle(.secondary);ForEach(["Python ile ilk uygulamamı yapmak istiyorum.","Bileşke fonksiyonları örneklerle öğrenmek istiyorum."],id:\.self){example in Button{description=example}label:{HStack(spacing:12){Image(systemName:"arrow.up.left").font(.caption);Text(example).font(.subheadline).multilineTextAlignment(.leading);Spacer(minLength:0)}.padding(15).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:17))}.buttonStyle(PressButtonStyle())}}
                }
                VStack(spacing:16){AppChoiceField("Alan",selection:$subject,options:allSubjects);AppChoiceField("Seviyen",selection:$level,options:["Başlangıç","Biraz biliyorum","İleri"])}.padding(16).background(.white,in:RoundedRectangle(cornerRadius:20))
                AppDisclosure("Süre ve zorluğu ayarla"){VStack(spacing:16){AppChoiceField("Pratik zorluğu",selection:$difficulty,options:["Dengeli","Zorlayıcı","İleri"]);AppChoiceField("Günlük hedef",selection:$minutes,options:[5,10,15,20,30],label:{"\($0) dakika"})}}
                HStack(alignment:.top,spacing:12){Image(systemName:"point.topleft.down.curvedto.point.bottomright.up").foregroundStyle(Theme.blue);VStack(alignment:.leading,spacing:5){Text("Anla. Uygula. Pekiştir.").font(.subheadline.weight(.semibold));Text("Adım adım dersler, öğretici videolar ve bilgini ölçen pratikler. İhtiyacın olduğunda bir eğitmen de yanında.").font(.caption).foregroundStyle(.secondary)}}.padding(.horizontal,4)
                if let error{Label(error,systemImage:"exclamationmark.circle").font(.subheadline).foregroundStyle(.red).padding(17).frame(maxWidth:.infinity,alignment:.leading).background(Color.red.opacity(0.04),in:RoundedRectangle(cornerRadius:18)).accessibilityIdentifier("course.error")}
                if busy{HStack(spacing:15){AppProgress();VStack(alignment:.leading,spacing:7){Text(phase).font(.subheadline.weight(.semibold));Text("Hedefin duruyor. Derslerini hazırlıyoruz.").font(.caption).foregroundStyle(.secondary)}}.padding(20).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:22))}
                AIDisclosureNote().layoutAuditID("last.course")
            }.padding(22).frame(maxWidth:700).frame(maxWidth:.infinity)
        }.scrollDismissesKeyboard(.interactively).aiPermissionPrompt(aiPermission).background(Theme.canvas)
        .navigationTitle("Yolunu oluştur").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge:.bottom,spacing:0){BottomActionBar{
            PrimaryButton(title:busy ? "Yolun hazırlanıyor…":"Öğrenme yolumu oluştur",icon:"arrow.right",isLoading:busy){UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil);Task{await generate()}}.disabled(!ready || busy).accessibilityIdentifier("course.create").layoutAuditID("action.course")
        }}
        .navigationDestination(item:$course){c in CoursePathView(id:c.id,initial:c)}
        .sensoryFeedback(.success,trigger:course != nil)
        .task{
            #if DEBUG
            if GalleryFixture.page=="ai-permission"{aiPermission.preview()}
            #endif
        }
    }
    private func generate() async{busy=true;error=nil;defer{busy=false};if store.isScreenshotPreview{course=CourseFixtures.course;return};do{course=try await AIJobs.perform(store,permission:aiPermission,path:"/ai/course",body:APIClient.encoder.encode(CourseRequest(subject:subject,description:description,level:level,dailyMinutes:minutes,aiConsent:true,difficulty:difficulty)),onPhase:{phase=$0})}catch is CancellationError{}catch{self.error=error.localizedDescription}}
}

enum RoadTheme:String,CaseIterable,Identifiable {
    case explorer,halloween,christmas,summer,spring,winter,math,science,english,space
    case mountains,river,forest,beach,night,clouds,autumn,city
    static var displayOrder:[Self]{[.spring,.summer,.mountains,.river,.forest,.beach,.night,.clouds,.autumn,.winter,.explorer,.halloween,.christmas,.math,.science,.english,.space,.city]}
    var id:String{rawValue}
    var title:String{switch self{case .explorer:return "Mavi keşif";case .halloween:return "Cadılar Bayramı";case .christmas:return "Noel";case .summer:return "Yaz";case .spring:return "İlkbahar";case .winter:return "Kış";case .math:return "Matematik";case .science:return "Bilim";case .english:return "İngilizce";case .space:return "Uzay";case .mountains:return "Dağlar";case .river:return "Nehir köprüsü";case .forest:return "Orman";case .beach:return "Sahil";case .night:return "Gece gökyüzü";case .clouds:return "Bulutlar";case .autumn:return "Sonbahar";case .city:return "Şehir parkı"}}
    var artwork:String?{switch self{case .explorer:return "road-clouds";case .summer,.spring,.winter,.space,.mountains,.river,.forest,.beach,.night,.clouds,.autumn,.city:return "road-"+rawValue;default:return nil}}
    var index:Int?{switch self{case .halloween:return 0;case .christmas:return 1;case .summer:return 2;case .spring:return 3;case .winter:return 4;case .explorer:return 5;default:return nil}}
    var bannerIndex:Int{switch self{case .math:return 5;case .science:return 6;case .english:return 7;case .space:return 9;default:return 5}}
    var roadColor:Color{switch self{case .winter,.christmas,.clouds:return Color(red:0.95,green:0.97,blue:1);case .space,.night:return Color(red:0.77,green:0.83,blue:1);case .autumn:return Color(red:1,green:0.89,blue:0.66);default:return Color(red:1,green:0.94,blue:0.77)}}
}
// Both the trail and its nodes share this equation, so artwork cannot push buttons off the road.
enum TrailGeometry {
    static func x(_ progress:CGFloat,width:CGFloat,theme:RoadTheme?=nil)->CGFloat{
        if let artwork=theme?.artwork,let points=VisualAssetCache.frames[artwork]?.path,points.count>1{
            let t=Double(progress)
            if t<=points[0][0]{return width*CGFloat(points[0][1])}
            for i in 1..<points.count where t<=points[i][0]{
                let a=points[i-1],b=points[i],fraction=(t-a[0])/(b[0]-a[0])
                return width*CGFloat(a[1]+fraction*(b[1]-a[1]))
            }
            return width*CGFloat(points[points.count-1][1])
        }
        return width*(0.5+0.14*sin(progress*2*CGFloat.pi))
    }
}
private struct TrailShape:Shape {
    func path(in rect:CGRect)->Path {var path=Path();for i in 0...120{let t=CGFloat(i)/120;let point=CGPoint(x:TrailGeometry.x(t,width:rect.width),y:t*rect.height);if i==0{path.move(to:point)}else{path.addLine(to:point)}};return path}
}
struct RoadBackdrop:View {
    var theme:RoadTheme
    var body:some View {
        GeometryReader {g in
            ZStack {
                if let artwork=theme.artwork,let image=VisualAssetCache.image(artwork){Image(uiImage:image).resizable().interpolation(.high).frame(width:g.size.width,height:g.size.height)}else if let index=theme.index,LearningArtCache.roads.indices.contains(index){Image(uiImage:LearningArtCache.roads[index]).resizable().frame(width:g.size.width,height:g.size.height)}else if LearningArtCache.banners.indices.contains(theme.bannerIndex){VStack(spacing:0){ForEach(0..<4,id:\.self){_ in Image(uiImage:LearningArtCache.banners[theme.bannerIndex]).resizable().scaledToFill().frame(width:g.size.width,height:g.size.height/4).clipped()}}}else{Color(uiColor:.systemGray6)}
                if theme.artwork.flatMap({VisualAssetCache.frames[$0]?.path}) == nil {
                    TrailShape().stroke(Color.black.opacity(0.08),style:StrokeStyle(lineWidth:g.size.width*0.57,lineCap:.butt))
                    TrailShape().stroke(theme.roadColor,style:StrokeStyle(lineWidth:g.size.width*0.54,lineCap:.butt))
                    TrailShape().stroke(.white.opacity(0.18),style:StrokeStyle(lineWidth:g.size.width*0.46,lineCap:.butt))
                }
                if g.size.height>300 && theme.artwork != nil && theme.artwork.flatMap({VisualAssetCache.frames[$0]?.path}) == nil {
                    DecorativeArt(kind:theme == .river ? .bridge:.flowers).frame(width:g.size.width*0.20,height:42).position(x:g.size.width*0.10,y:g.size.height*0.73)
                }
            }.frame(width:g.size.width,height:g.size.height).clipped()
        }.accessibilityHidden(true)
    }
}
struct RoadThemePicker:View {
    @AppStorage("peerup.roadTheme")private var selection=RoadTheme.explorer.rawValue
    @Environment(\.peerReduceMotion)private var reduced
    var body:some View{ScrollView{VStack(alignment:.leading,spacing:22){Text("Aynı hedef.\nYeni bir dünya.").font(.largeTitle.bold());Text("Yolunun görünümünü değiştir. İlerlemen aynı kalır.").font(.subheadline).foregroundStyle(.secondary);LazyVGrid(columns:[GridItem(.adaptive(minimum:150))],spacing:16){ForEach(RoadTheme.displayOrder){theme in Button{withAnimation(reduced ? nil:.snappy(duration:0.2)){selection=theme.rawValue}}label:{VStack(alignment:.leading,spacing:10){RoadBackdrop(theme:theme).frame(height:210).clipShape(RoundedRectangle(cornerRadius:17));HStack{Text(theme.title).font(.subheadline.bold());Spacer();Image(systemName:selection==theme.rawValue ? "checkmark.circle.fill":"circle").foregroundStyle(selection==theme.rawValue ? Theme.blue:Color.secondary)}}.padding(10).foregroundStyle(.primary).background(.white,in:RoundedRectangle(cornerRadius:21)).overlay(RoundedRectangle(cornerRadius:21).stroke(selection==theme.rawValue ? Theme.blue:Color.black.opacity(0.07),lineWidth:selection==theme.rawValue ? 2:1))}.buttonStyle(PressButtonStyle()).accessibilityAddTraits(selection==theme.rawValue ? .isSelected:[])}};Text("Teman değişse de derslerin ve ilerlemen aynı kalır.").font(.caption).foregroundStyle(.secondary).layoutAuditID("last.road-worlds")}.padding(20)}.background(Theme.canvas).navigationTitle("Yolun dünyası").navigationBarTitleDisplayMode(.inline).sensoryFeedback(.selection,trigger:selection)}
}
struct CourseUnit:Codable,Identifiable,Hashable {var id:String;var title:String;var startIndex:Int;var lessonCount:Int;var completed:Bool}
struct CourseExtendRequest:Encodable {var expectedLessons:Int;var aiConsent:Bool}
struct CoursePathView:View {
    @Environment(AppStore.self)private var store
    @AppStorage("peerup.roadTheme")private var savedTheme=RoadTheme.explorer.rawValue
    @Environment(\.peerReduceMotion)private var reduced
    let id:String
    var previewTheme:RoadTheme?
    @State private var course:LearningCourse?
    @State private var error:String?
    @State private var extending=false
    @State private var phase="Yeni bölüm hazırlanıyor…"
    @State private var confirmExtension=false
    @State private var aiPermission=AIPermissionGate()
    @State private var lessonTarget:String?
    @State private var checkpointTarget:RoadCheckpoint?
    @State private var showTutors=false
    @State private var showThemes=false
    @State private var focusedProgress:Int?
    init(id:String,initial:LearningCourse?=nil,previewTheme:RoadTheme?=nil){self.id=id;self.previewTheme=previewTheme;_course=State(initialValue:initial)}
    private var theme:RoadTheme{
        #if DEBUG
        if store.isScreenshotPreview,let page=GalleryFixture.page,page.hasPrefix("road-"),let theme=RoadTheme(rawValue:String(page.dropFirst(5))){return theme}
        #endif
        return previewTheme ?? RoadTheme(rawValue:savedTheme) ?? .explorer
    }
    var body:some View {
        Group{if let course {
            ScrollViewReader{proxy in ScrollView {
                VStack(spacing:0) {
                    header(course)
                    ForEach(units(course)){unit in
                        RoadUnitView(course:course,unit:unit,theme:theme,onStart:{lessonTarget=$0},onTutor:{showTutors=true},onCheckpoint:{checkpointTarget=$0}).frame(maxWidth:520).frame(maxWidth:.infinity).id(unit.id)
                    }
                    continuation(course)
                    Button{showTutors=true}label:{Label("Bir eğitmenle birlikte çalış",systemImage:"person.2.fill").font(.headline).padding(18).frame(maxWidth:.infinity).foregroundStyle(Theme.blue).background(.white,in:RoundedRectangle(cornerRadius:18))}.buttonStyle(PressButtonStyle()).padding(20)
                    Color.clear.frame(height:1).layoutAuditID("last.road")
                }
            }.background(Theme.canvas).peerRefreshable{await load()}.task(id:course.completedLessons){
                let settle=focusedProgress == nil ? 100:450
                focusedProgress=course.completedLessons
                #if DEBUG
                if ["course-path-lower","course-complete","course-special-node"].contains(GalleryFixture.page ?? ""),let last=units(course).last{proxy.scrollTo(last.id,anchor:.bottom)}
                if GalleryFixture.page=="course-seam",let last=units(course).last{proxy.scrollTo(last.id,anchor:.top)}
                #endif
                var focusNext = !store.isScreenshotPreview
                #if DEBUG
                focusNext = focusNext || ProcessInfo.processInfo.arguments.contains("--road-focus") || (GalleryFixture.page?.hasPrefix("road-")==true && GalleryFixture.page != "road-worlds") || ["course-path","course-start","course-after","course-final"].contains(GalleryFixture.page ?? "")
                #endif
                if focusNext{try? await Task.sleep(for:.milliseconds(settle));if let next=course.lessons.first(where:{!$0.completed && !$0.locked}),let unit=units(course).first(where:{next.index >= $0.startIndex && next.index < $0.startIndex+$0.lessonCount}){proxy.scrollTo("road.front."+unit.id,anchor:.bottom)}}
            }}
        }else if let error{StatePanel(kind:.error,title:"Yolun açılamadı",message:error,actionTitle:"Yeniden dene"){Task{await load()}}}else{AppProgress("Öğrenme yolu yükleniyor…")}}
        .aiPermissionPrompt(aiPermission)
        .navigationTitle("Öğrenme yolun").navigationBarTitleDisplayMode(.inline).task{await load()
            #if DEBUG
            if GalleryFixture.page=="road-worlds"{showThemes=true}
            if let page=GalleryFixture.page,page.hasPrefix("checkpoint-"),let c=course,let unit=units(c).first{let kind=page=="checkpoint-success" || page=="checkpoint-error" ? "mastery":String(page.dropFirst(11));var state=CheckpointFixtures.state(c,unit,kind);state.locked=false;checkpointTarget=state}
            if ProcessInfo.processInfo.arguments.contains("--road-reflow-probe"),store.isScreenshotPreview,let current=course,let index=current.lessons.firstIndex(where:{!$0.completed}),index+1<current.lessons.count {
                try? await Task.sleep(for:.seconds(1))
                let before=LayoutInspector.frames
                var updated=current;updated.lessons[index].completed=true;updated.lessons[index+1].locked=false;updated.completedLessons+=1
                withAnimation(reduced ? nil:.spring(duration:0.4,bounce:0.08)){course=updated}
                try? await Task.sleep(for:.seconds(1))
                RoadJourneyInspector.recordReflow(before:before,after:LayoutInspector.frames,removed:current.lessons[index].id,next:current.lessons[index+1].id,historyPreserved:updated.lessons.count==current.lessons.count && updated.lessons[index].completed)
            }
            #endif
        }
        .navigationDestination(item:$lessonTarget){CourseLessonView(courseID:id,lessonID:$0)}
        .navigationDestination(item:$checkpointTarget){RoadCheckpointView(courseID:id,checkpoint:$0)}
        .onChange(of:checkpointTarget){old,new in if old != nil && new == nil{Task{await load(fresh:true)}}}
        .onChange(of:lessonTarget){old,new in if old != nil && new == nil{Task{await load(fresh:true)}}}
        .navigationDestination(isPresented:$showTutors){MatchesView(preferences:DiscoveryPreferences(subject:course?.subject ?? "Matematik"))}
        .sheet(isPresented:$showThemes){NavigationStack{RoadThemePicker().toolbar{ToolbarItem(placement:.confirmationAction){Button("Bitti"){showThemes=false}}}}}
        .toolbar{ToolbarItem(placement:.topBarTrailing){Button{showThemes=true}label:{Image(systemName:"paintpalette")}.accessibilityLabel("Yolun dünyasını değiştir")}}
        .confirmationDialog("Bir sonraki bölümü oluşturalım mı?",isPresented:$confirmExtension,titleVisibility:.visible){Button("Yeni bölümü oluştur"){Task{await extend()}};Button("Vazgeç",role:.cancel){}}message:{Text("Öğrenme hedefin ve son ders başlıkların, yeni dersler hazırlamak için OpenRouter ile paylaşılır.")}
    }
    private func units(_ c:LearningCourse)->[CourseUnit]{c.units ?? [CourseUnit(id:c.id+"-first",title:c.title,startIndex:0,lessonCount:c.lessons.count,completed:c.completedLessons==c.lessons.count)]}
    private func header(_ c:LearningCourse)->some View{VStack(alignment:.leading,spacing:12){HStack{Label(c.subject,systemImage:"book.closed").font(.subheadline.bold());Spacer();Text(theme.title).font(.caption).foregroundStyle(.secondary)};Text(c.title).font(.title2.bold());HStack{AppProgress(value:Double(c.completedLessons),total:Double(max(1,c.lessons.count))).tint(Theme.blue);Text("\(c.completedLessons)/\(c.lessons.count)").font(.caption.bold()).monospacedDigit()}}.padding(22).background(.white)}
    private func continuation(_ c:LearningCourse)->some View {
        VStack(spacing:14){Image(systemName:"point.topleft.down.curvedto.point.bottomright.up").font(.largeTitle).foregroundStyle(Theme.blue);Text("Yolun burada bitmiyor.").font(.title3.bold());Text(c.completedLessons==c.lessons.count ? "Bu bölümü tamamladın. Bir sonraki seviyeye geçebilirsin.":"Bu bölümün pratiklerini tamamla; ardından yeni derslerle devam et.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if extending{AppProgress(phase).font(.subheadline)}
            if let error{Text(error).font(.caption).foregroundStyle(.red)}
            Button{confirmExtension=true}label:{Label(extending ? "Hazırlanıyor…":"Sonraki bölümü oluştur",systemImage:"plus").font(.headline).frame(maxWidth:.infinity).padding(17).foregroundStyle(.white).background(Theme.blue,in:RoundedRectangle(cornerRadius:18))}.disabled(extending || c.completedLessons != c.lessons.count).opacity(extending || c.completedLessons != c.lessons.count ? 0.45:1).buttonStyle(PressButtonStyle())
        }.padding(22).frame(maxWidth:.infinity).background(.white,in:RoundedRectangle(cornerRadius:24)).padding(20)
    }
    private func load(fresh:Bool=false) async {
        if store.isScreenshotPreview {
            var c=CourseFixtures.course
            #if DEBUG
            if ["course-extended","course-seam"].contains(GalleryFixture.page ?? "") {
                let base=c.lessons;var added=base
                for i in added.indices{added[i].id="sample-next-\(i)";added[i].index=i+base.count;added[i].completed=false;added[i].locked=i>0}
                for i in c.lessons.indices{c.lessons[i].completed=true;c.lessons[i].locked=false}
                c.completedLessons=base.count;c.lessons+=added;c.units=[CourseUnit(id:"first",title:c.title,startIndex:0,lessonCount:base.count,completed:true),CourseUnit(id:"next",title:"Bir adım daha ileri",startIndex:base.count,lessonCount:added.count,completed:false)]
            }
            #endif
            course=c;return
        }
        do{let updated:LearningCourse=try await store.socialRequest("GET","/courses/"+id,fresh:fresh);withAnimation(reduced ? nil:.spring(duration:0.4,bounce:0.08)){course=updated};error=nil}catch is CancellationError{}catch{self.error=error.localizedDescription}
    }
    private func extend() async {
        guard let c=course else{return};extending=true;error=nil;defer{extending=false}
        if store.isScreenshotPreview{return}
        do{course=try await AIJobs.perform(store,permission:aiPermission,path:"/ai/course/"+id+"/extend",body:APIClient.encoder.encode(CourseExtendRequest(expectedLessons:c.lessons.count,aiConsent:true)),onPhase:{phase=$0})}catch is CancellationError{}catch{self.error=error.localizedDescription}
    }
}
/// Presentation derives from saved progress. Removing a passed node never removes
/// its lesson, result or review link. Distance is recomputed after every completion.
enum RoadJourney {
    struct Stop:Identifiable {let node:CourseNode;let distance:Int;let final:Bool;var id:String{node.id};var size:CGFloat{RoadJourney.size(distance:distance)};var artwork:String{final ? "finish":distance==0 && !node.locked ? "active-book":"book"}}
    static func stops(course:LearningCourse,unit:CourseUnit)->[Stop]{
        let nodes=Array(course.lessons.dropFirst(unit.startIndex).prefix(unit.lessonCount))
        let remaining=course.lessons.filter{!$0.completed}
        return nodes.filter{!$0.completed}.map{node in Stop(node:node,distance:remaining.firstIndex(where:{$0.id==node.id}) ?? 0,final:node.id==nodes.last?.id)}
    }
    static func size(distance:Int)->CGFloat{max(48,90*pow(0.84,CGFloat(max(0,distance))))}
    // The closest remaining lesson always returns to the foreground; future
    // lessons recede up the authored centerline. A stable five-slot scene avoids
    // stretching the supplied landscape or leaving holes after completion.
    static func progress(slot:Int,start:CGFloat)->CGFloat{0.88-(0.88-start)*CGFloat(slot)/4}
}

private struct RoadUnitView:View {
    @Environment(\.peerReduceMotion)private var reduced
    let course:LearningCourse;let unit:CourseUnit;let theme:RoadTheme
    var onStart:(String)->Void;var onTutor:()->Void;var onCheckpoint:(RoadCheckpoint)->Void
    @State private var showHistory=false
    @State private var showExtras=false
    private var nodes:[CourseNode]{Array(course.lessons.dropFirst(unit.startIndex).prefix(unit.lessonCount))}
    private var stops:[RoadJourney.Stop]{RoadJourney.stops(course:course,unit:unit)}
    private var scenes:[[RoadJourney.Stop]]{Array(stride(from:0,to:stops.count,by:5).map{Array(stops.dropFirst($0).prefix(5))}.reversed())}
    private func checkpoint(_ kind:String)->RoadCheckpoint{course.checkpoints?.first{$0.unitID==unit.id && $0.kind==kind} ?? CheckpointFixtures.state(course,unit,kind)}
    var body:some View {
        VStack(spacing:0){
            if stops.isEmpty{completedUnit}
            else{ForEach(Array(scenes.enumerated()),id:\.offset){scene,items in
                GeometryReader{g in ZStack(alignment:.top){
                    RoadBackdrop(theme:theme)
                    VStack(alignment:.leading,spacing:4){Text("BÖLÜM \((course.units?.firstIndex(where:{$0.id==unit.id}) ?? 0)+1)"+(scene>0 ? " · DEVAM":"")).font(.caption.weight(.semibold)).opacity(0.8);Text(unit.title).font(.headline).lineLimit(2)}.foregroundStyle(.white).padding(16).frame(width:g.size.width-40,alignment:.leading).background(Theme.blue,in:RoundedRectangle(cornerRadius:18)).offset(y:18)
                    ForEach(Array(items.enumerated()),id:\.element.id){index,stop in
                        let start=max(0.28,theme.artwork.flatMap{VisualAssetCache.frames[$0]?.path?.first?.first}.map{CGFloat($0)} ?? 0.28)
                        let progress=RoadJourney.progress(slot:index,start:start)
                        RoadNodeButton(node:stop.node,size:stop.size,isFinal:stop.final,artwork:stop.artwork,onStart:onStart,onTutor:onTutor)
                            .id(stop.id).layoutAuditID("road.node."+stop.id)
                            .position(x:TrailGeometry.x(progress,width:g.size.width,theme:theme),y:g.size.height*progress)
                            .transition(.opacity.combined(with:.scale(scale:0.8)))
                    }
                }.frame(width:g.size.width,height:g.size.height)}.aspectRatio(254.0/517.0,contentMode:.fit)
            }}
            // A normal-flow anchor avoids ScrollViewReader's ambiguous bounds
            // for absolutely positioned nodes, especially on compact iPhones.
            Color.clear.frame(height:20).id("road.front."+unit.id)
            resources
        }.animation(reduced ? nil:.spring(duration:0.4,bounce:0.08),value:stops.map(\.id))
    }
    private var completedUnit:some View {
        VStack(spacing:16){CheckpointArt(name:"trophy",size:84).padding(.vertical,18);Text(unit.title).font(.title3.bold());Text("Bölümü tamamladın.").font(.subheadline).foregroundStyle(.secondary)
            Button{onCheckpoint(checkpoint("finish"))}label:{Label("Bölüm özetini gör",systemImage:"checkmark.seal").font(.headline).frame(maxWidth:.infinity,minHeight:48)}.buttonStyle(AppActionStyle()).accessibilityIdentifier("road.unit-summary")
        }.padding(24).frame(maxWidth:.infinity).background(.white,in:RoundedRectangle(cornerRadius:24)).padding(20)
    }
    private var resources:some View {
        VStack(spacing:16){
            Button{withAnimation(reduced ? nil:.easeInOut(duration:0.2)){showExtras.toggle()}}label:{HStack{Image(systemName:"square.stack.3d.up").foregroundStyle(Theme.blue);Text("Özel seviyeler").font(.subheadline.weight(.semibold));Spacer();Image(systemName:showExtras ? "chevron.up":"chevron.down").font(.caption.bold())}.frame(minHeight:48).contentShape(Rectangle())}.buttonStyle(.plain).accessibilityIdentifier("road.extras").accessibilityValue(showExtras ? "Açık":"Kapalı")
            if showExtras{ViewThatFits(in:.horizontal){HStack(spacing:24){extra("review");extra("mastery");extra("treasure")};VStack(spacing:24){extra("review");extra("mastery");extra("treasure")}}.padding(.vertical,10)}
            let completed=nodes.filter(\.completed)
            if !completed.isEmpty {
                Divider()
                Button{withAnimation(reduced ? nil:.easeInOut(duration:0.2)){showHistory.toggle()}}label:{HStack{Image(systemName:"clock.arrow.circlepath").foregroundStyle(Theme.blue);Text("Tamamlanan dersler (\(completed.count))").font(.subheadline.weight(.semibold));Spacer();Image(systemName:showHistory ? "chevron.up":"chevron.down").font(.caption.bold())}.frame(minHeight:48).contentShape(Rectangle())}.buttonStyle(.plain).accessibilityIdentifier("road.history")
                if showHistory{ForEach(completed){node in Button{onStart(node.id)}label:{HStack(alignment:.top,spacing:12){Image(systemName:"checkmark.circle.fill").foregroundStyle(Theme.blue);Text(node.title).font(.subheadline).frame(maxWidth:.infinity,alignment:.leading);Image(systemName:"arrow.up.right").font(.caption)}.padding(.vertical,12).frame(minHeight:48)}.buttonStyle(.plain).accessibilityIdentifier("road.review."+node.id)}}
            }
        }.padding(20).background(.white,in:RoundedRectangle(cornerRadius:22)).padding(20)
    }
    private func extra(_ kind:String)->some View{VStack(spacing:14){RoadCheckpointButton(checkpoint:checkpoint(kind),size:56,onOpen:onCheckpoint);Text(checkpoint(kind).title).font(.caption.weight(.medium)).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)}.frame(minWidth:72,maxWidth:.infinity)}
}

private struct RoadNodeButton:View {
    let node:CourseNode;var size:CGFloat=76;var isFinal=false;var artwork="active-book";var onStart:(String)->Void;var onTutor:()->Void
    @State private var presented=false
    var body:some View {
        Button{presented.toggle()}label:{CheckpointArt(name:artwork,size:size,active:!node.locked && !node.completed).saturation(node.locked ? 0.3:1).overlay(alignment:.bottomTrailing){if node.locked{Image(systemName:"lock.fill").font(.system(size:10,weight:.semibold)).foregroundStyle(.secondary).padding(5).background(.white,in:Circle())}}.frame(minWidth:44,minHeight:44).contentShape(Circle())}.buttonStyle(PressButtonStyle()).accessibilityIdentifier("road.lesson."+node.id).accessibilityValue(isFinal ? "Final dersi":"Ders").accessibilityLabel(node.title+(node.locked ? ", kilitli":node.completed ? ", tamamlandı":", seçenekleri göster"))
        .popover(isPresented:$presented,attachmentAnchor:.rect(.bounds),arrowEdge:.bottom){
            ScrollView{VStack(alignment:.leading,spacing:13){Label(node.completed ? "Tamamlandı":node.locked ? "Sıradaki ders":"Sıra sende",systemImage:node.completed ? "checkmark.circle.fill":node.locked ? "lock.fill":"book.closed.fill").font(.caption.bold()).foregroundStyle(Theme.blue);Text(node.title).font(.title3.bold());if isFinal{Text("Bölümün son dersi").font(.caption.weight(.semibold)).foregroundStyle(Theme.blue)};Text(node.goal).font(.subheadline).foregroundStyle(.secondary);Label("\(node.minutes) dakika",systemImage:"clock").font(.caption).foregroundStyle(.secondary)
                if node.locked{Text("Bu dersi açmak için önceki pratikleri tamamla.").font(.subheadline)}else{Button{presented=false;onStart(node.id)}label:{Text(node.completed ? "Dersi yeniden aç":"Derse başla").font(.headline).frame(maxWidth:.infinity).padding(14).foregroundStyle(.white).background(Theme.blue,in:RoundedRectangle(cornerRadius:14))}.buttonStyle(PressButtonStyle())}
                Button{presented=false;onTutor()}label:{Label("Eğitmenden destek al",systemImage:"person.2").font(.subheadline).frame(maxWidth:.infinity,minHeight:44)}
            }.padding(20)}.frame(width:270).frame(maxHeight:420).presentationCompactAdaptation(.popover)
        }
        .onAppear{
            #if DEBUG
            if (GalleryFixture.page=="course-node" && node.index==2) || (GalleryFixture.page=="course-locked-node" && node.index==3){presented=true}
            #endif
        }
    }
}

struct CourseTeaching:Codable,Sendable {
    var concept:String;var example:WorkedExample;var practice:GuidedPractice;var misconception:TeachingMisconception
    var version:Int?=nil
    var objectives:[String]?=nil
    var sections:[TeachingSection]?=nil
    var additionalExamples:[WorkedExample]?=nil
    var recap:[String]?=nil
    var transfer:GuidedPractice?=nil
}
struct TeachingSection:Codable,Sendable {var title:String;var body:String;var check:String;var answer:String}
struct WorkedExample:Codable,Sendable {var prompt:String;var steps:[String];var answer:String}
struct GuidedPractice:Codable,Sendable {var prompt:String;var hints:[String];var answer:String}
struct TeachingMisconception:Codable,Sendable {var wrong:String;var correction:String}
struct CoursePracticeFeedback:Decodable,Sendable {var verdict:String;var feedback:String;var nextStep:String}
private struct PracticeCheckRequest:Encodable {var response:String;var aiConsent:Bool}
struct CourseLessonView:View {
    @Environment(AppStore.self)private var store
    let courseID:String;let lessonID:String
    @State private var lesson:CourseLesson?
    @State private var error:String?
    @State private var loadingPhase="Dersin yükleniyor…"
    @State private var quiz=false
    @State private var video:TeachingVideo?
    @State private var storeCourseSubject="Matematik"
    @State private var toolPreview=false
    @State private var revealedSteps=1
    @State private var recallAnswers:Set<Int>=[]
    @State private var hints=0
    @State private var showSolution=false
    @State private var response=""
    @State private var aiPermission=AIPermissionGate()
    @State private var checking=false
    @State private var feedback:CoursePracticeFeedback?
    @State private var feedbackError:String?
    @State private var phase="Çözümün kontrol ediliyor…"
    @Environment(\.peerReduceMotion)private var reduced
    var body:some View {Group{
        if let lesson {ScrollViewReader{proxy in ScrollView {
            LazyVStack(alignment:.leading,spacing:24){
                HStack(alignment:.top,spacing:12){CompanionArt(size:52);VStack(alignment:.leading,spacing:8){HStack{Text("Ders \(lesson.index+1)").font(.caption.weight(.medium)).foregroundStyle(Theme.blue);Spacer();Label("\(lesson.minutes) dk",systemImage:"clock").font(.caption).foregroundStyle(.secondary)};Text(lesson.title.replacingOccurrences(of:#"^\d+[.)]\s+"#,with:"",options:.regularExpression)).font(.title2.weight(.semibold))}}
                LessonToolsEntry(subject:storeCourseSubject,topic:lesson.title,content:lesson.toolsText,recallCards:lesson.recallCards)
                AppDisclosure("Bu derste neler öğreneceksin?"){VStack(alignment:.leading,spacing:12){LessonRichText(lesson.goal).font(.subheadline).foregroundStyle(Theme.secondaryText);if let objectives=lesson.teaching?.objectives{Divider();lessonObjectives(objectives)}}.padding(.top,8)}
                if let teaching=lesson.teaching {
                    concept(teaching).id("lesson-concept")
                    if let sections=teaching.sections{ForEach(Array(sections.enumerated()),id:\.offset){index,section in learningSection(section,index:index).id("section-\(index)")}}
                    workedExample(teaching.example)
                    if let examples=teaching.additionalExamples{ForEach(Array(examples.enumerated()),id:\.offset){index,example in AdditionalExampleCard(example:example,number:index+2)}}
                    guidedPractice(teaching.practice).id("guided-practice")
                    misconception(teaching.misconception)
                    if let transfer=teaching.transfer{TransferPracticeCard(practice:transfer)}
                    if let recap=teaching.recap{lessonRecap(recap)}
                }
                else{LessonRichText(lesson.body).font(.body).lineSpacing(6).textSelection(.enabled)}
                videos(lesson)
                NavigationLink(value:Route.courseTutors(storeCourseSubject)){HStack(spacing:13){Image(systemName:"person.2");VStack(alignment:.leading,spacing:5){Text("Birlikte çözmek ister misin?").font(.headline);Text("Konuyu bir eğitmenle çalış.").font(.caption).foregroundStyle(.secondary)};Spacer();Image(systemName:"chevron.right")}.padding(18).background(.white,in:RoundedRectangle(cornerRadius:20))}
                Text("AI ile hazırlanıp ayrı bir incelemeyle kontrol edildi. Takıldığın yeri eğitmeninle de konuşabilirsin.").font(.caption).foregroundStyle(.secondary).layoutAuditID("last.lesson")
            }.padding(22)
        }.background(Theme.canvas).task{
            #if DEBUG
            if GalleryFixture.page=="lesson-math"{proxy.scrollTo("lesson-concept",anchor:.top)}
            if GalleryFixture.page=="course-sections"{proxy.scrollTo("section-1",anchor:.top)}
            if ["course-guided-practice","course-feedback","course-feedback-error","course-feedback-loading"].contains(GalleryFixture.page ?? ""){proxy.scrollTo("guided-practice",anchor:.top)}
            #endif
        }}
        .safeAreaInset(edge:.bottom,spacing:0){BottomActionBar{Button{quiz=true}label:{Label(lesson.completed ? "Bilgini yeniden dene":"\(lesson.questions.count) soruluk kontrole geç",systemImage:"pencil.line").font(.headline).frame(maxWidth:.infinity).padding(18).foregroundStyle(.white).background(Theme.blue,in:RoundedRectangle(cornerRadius:18))}.buttonStyle(PressButtonStyle()).layoutAuditID("action.lesson")}}
        }else if let error{StatePanel(kind:.error,title:"Ders açılamadı",message:error,actionTitle:"Yeniden dene"){Task{await load()}}}else{VStack(spacing:18){CompanionArt(size:96);AppProgress();Text(loadingPhase).font(.subheadline).multilineTextAlignment(.center)}.padding(24)}
    }.aiPermissionPrompt(aiPermission).navigationTitle("Bir küçük adım").navigationBarTitleDisplayMode(.inline).task{await load()
        #if DEBUG
        if GalleryFixture.page?.hasPrefix("lesson-tools-")==true{try? await Task.sleep(for:.milliseconds(300));toolPreview=true}
        #endif
    }.sheet(isPresented:$toolPreview){if let lesson{LessonToolSheet(subject:storeCourseSubject,topic:lesson.title,content:lesson.toolsText,recallCards:lesson.recallCards)}}.navigationDestination(isPresented:$quiz){if let lesson{CoursePracticeView(courseID:courseID,lesson:lesson)}}.sheet(item:$video){TeachingVideoView(video:$0)}}
    private func lessonObjectives(_ objectives:[String])->some View {
        VStack(alignment:.leading,spacing:14){
            ForEach(Array(objectives.enumerated()),id:\.offset){index,objective in HStack(alignment:.top,spacing:12){Text("\(index+1)").font(.caption.weight(.semibold)).foregroundStyle(Theme.blue).frame(width:24,height:24).background(Theme.accentSurface,in:Circle());LessonRichText(objective).font(.subheadline).frame(maxWidth:.infinity,alignment:.leading)}}
        }.padding(.top,8)
    }
    private func learningSection(_ section:TeachingSection,index:Int)->some View {
        VStack(alignment:.leading,spacing:17){
            Text("Keşif \(index+1)").font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Text(section.title).font(.headline)
            LessonRichText(section.body).font(.body).lineSpacing(6).textSelection(.enabled)
            Divider()
            Label("Dur ve hatırla",systemImage:"brain.head.profile").font(.subheadline.bold())
            LessonRichText(section.check).font(.subheadline).lineSpacing(4)
            Button{withAnimation(reduced ? nil:.easeOut(duration:0.18)){if recallAnswers.contains(index){recallAnswers.remove(index)}else{recallAnswers.insert(index)}}}label:{HStack{Text(recallAnswers.contains(index) ? "Yanıtı gizle":"Önce düşün, sonra karşılaştır");Spacer();Image(systemName:recallAnswers.contains(index) ? "chevron.up":"chevron.down")}.font(.subheadline.weight(.semibold)).frame(minHeight:44)}
            if recallAnswers.contains(index){LessonRichText(section.answer).font(.subheadline).lineSpacing(4).padding(16).frame(maxWidth:.infinity,alignment:.leading).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:16))}
        }.padding(20).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:22))
    }
    private func lessonRecap(_ points:[String])->some View {
        VStack(alignment:.leading,spacing:14){Label("Yanına alacakların",systemImage:"bookmark").font(.headline);ForEach(Array(points.enumerated()),id:\.offset){_,point in Label{Text(point).font(.subheadline).lineSpacing(4)}icon:{Image(systemName:"checkmark").foregroundStyle(Theme.blue)}};Text("Şimdi ekranı kapatıp bu fikirleri kendi cümlelerinle anlatmayı dene. Sonra bilgini pratikle kontrol et.").font(.caption).foregroundStyle(.secondary)}.padding(20).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:22))
    }
    private func concept(_ t:CourseTeaching)->some View {VStack(alignment:.leading,spacing:12){Label("Önce fikri anlayalım",systemImage:"lightbulb").font(.headline);LessonRichText(t.concept).font(.body).lineSpacing(5).textSelection(.enabled)}.padding(20).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:22))}
    private func workedExample(_ example:WorkedExample)->some View {VStack(alignment:.leading,spacing:18){
        HStack{Text("Birlikte çözelim").font(.headline);Spacer();Text("\(min(revealedSteps,example.steps.count))/\(example.steps.count) adım").font(.caption).monospacedDigit().foregroundStyle(.secondary)}
        LessonRichText(example.prompt).font(.body.weight(.medium))
        ForEach(Array(example.steps.prefix(revealedSteps).enumerated()),id:\.offset){i,step in HStack(alignment:.top,spacing:13){Text("\(i+1)").font(.caption.bold()).foregroundStyle(Theme.blue).frame(width:28,height:28).background(Theme.accentSurface,in:Circle());LessonRichText(step).font(.body).lineSpacing(4).frame(maxWidth:.infinity,alignment:.leading)}.transition(.opacity)}
        if revealedSteps<example.steps.count{Button{withAnimation(reduced ? nil:.easeInOut(duration:0.2)){revealedSteps+=1}}label:{Label("Sonraki adımı gör",systemImage:"arrow.down").font(.subheadline.weight(.semibold)).frame(minHeight:44)}.buttonStyle(AppActionStyle())}else{LessonRichText(example.answer).font(.subheadline.weight(.medium)).foregroundStyle(Theme.blue).padding(13).frame(maxWidth:.infinity,alignment:.leading).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:14))}
    }.padding(20).background(.white,in:RoundedRectangle(cornerRadius:22))}
    private func guidedPractice(_ practice:GuidedPractice)->some View {VStack(alignment:.leading,spacing:16){
        HStack{Text("Şimdi sıra sende").font(.headline);Spacer();Image(systemName:"pencil.and.outline").foregroundStyle(Theme.blue)}
        LessonRichText(practice.prompt).font(.body.weight(.medium))
        TextField("Sonucu ve çözüm yolunu yaz…",text:$response,axis:.vertical).disabled(checking).lineLimit(4...8).padding(14).background(Theme.canvas,in:RoundedRectangle(cornerRadius:16)).onChange(of:response){_,v in if v.count>1500{response=String(v.prefix(1500))};if !store.isScreenshotPreview{feedback=nil}}
        if hints>0{ForEach(Array(practice.hints.prefix(hints).enumerated()),id:\.offset){_,hint in LessonRichLabel(hint,systemImage:"lightbulb").font(.subheadline).foregroundStyle(.secondary)}}
        HStack{if hints<practice.hints.count{Button("Bir ipucu ver"){withAnimation(reduced ? nil:.easeOut(duration:0.2)){hints+=1}}.frame(minHeight:44)};Spacer();Button(showSolution ? "Çözümü gizle":"Çözümü aç"){showSolution.toggle()}.font(.subheadline).frame(minHeight:44)}
        if showSolution{LessonRichText(practice.answer).font(.subheadline).lineSpacing(4).padding(15).frame(maxWidth:.infinity,alignment:.leading).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:15))}
        Divider();Label("Çözümüne geri bildirim al",systemImage:"text.bubble").font(.subheadline.weight(.semibold))
        Text("Yalnızca bu dersin örneği ve yazdığın çözüm OpenRouter’a gönderilir.").font(.caption).foregroundStyle(.secondary)
        Button{Task{await check()}}label:{HStack{if checking{AppProgress()};Text(checking ? phase:"Çözüm yolumu kontrol et").font(.subheadline.weight(.semibold));Spacer();Image(systemName:"arrow.right")}.padding(14).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:15))}.disabled(checking || response.trimmingCharacters(in:.whitespacesAndNewlines).count<8)
        if let feedbackError{Text(feedbackError).font(.caption).foregroundStyle(.red)}
        if let feedback{VStack(alignment:.leading,spacing:9){Label(feedback.verdict=="correct" ? "Güzel bir çözüm":feedback.verdict=="partial" ? "Bir adım daha açıkla":"Buradan tekrar başlayalım",systemImage:feedback.verdict=="correct" ? "checkmark.circle":"arrow.turn.down.right").font(.subheadline.bold()).foregroundStyle(Theme.blue);LessonRichText(feedback.feedback).font(.subheadline);LessonRichText(feedback.nextStep).font(.subheadline.weight(.medium))}.padding(16).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:16))}
    }.padding(20).background(.white,in:RoundedRectangle(cornerRadius:22))}
    private func misconception(_ mistake:TeachingMisconception)->some View {VStack(alignment:.leading,spacing:10){Label("Küçük bir noktaya dikkat",systemImage:"magnifyingglass").font(.headline);LessonRichText(mistake.wrong).font(.subheadline).foregroundStyle(.secondary);LessonRichText(mistake.correction).font(.body).lineSpacing(4)}.padding(20).background(.white,in:RoundedRectangle(cornerRadius:22))}
    @ViewBuilder private func videos(_ lesson:CourseLesson)->some View {Text("İzleyerek keşfet").font(.title3.bold());if lesson.videos.isEmpty{VStack(alignment:.leading,spacing:10){Label("Bu konu için seçilmiş video henüz yok",systemImage:"play.rectangle").font(.subheadline.weight(.semibold));Link(destination:searchURL(lesson.title)){Label("YouTube’da konu videosu ara",systemImage:"magnifyingglass")};Text("Arama sonuçları doğrulanmış PeerUp dersleri değildir.").font(.caption).foregroundStyle(.secondary)}.padding(18).background(.white,in:RoundedRectangle(cornerRadius:20))}else{ForEach(lesson.videos){v in Button{video=v}label:{HStack(spacing:14){Image(systemName:"play.fill").font(.title3).foregroundStyle(.white).frame(width:48,height:48).background(Theme.blue,in:RoundedRectangle(cornerRadius:15));VStack(alignment:.leading,spacing:5){Text(v.title).font(.headline).foregroundStyle(.primary);Text(v.publisher+" · "+v.language).font(.caption).foregroundStyle(.secondary)};Spacer();Image(systemName:"arrow.up.right").foregroundStyle(.secondary)}.padding(16).background(.white,in:RoundedRectangle(cornerRadius:20))}.buttonStyle(PressButtonStyle())}}}
    private func load() async {
        #if DEBUG
        if store.isScreenshotPreview && ["course-preparing","course-prepare-error"].contains(GalleryFixture.page ?? ""){loadingPhase="Bu dersin örneklerini hazırlayıp kontrol ediyorum…";if GalleryFixture.page=="course-prepare-error"{error="Bu ders hazırlanamadı. Öğrenme yolun kaydedildi; yeniden dene."};return}
        #endif
        if store.isScreenshotPreview{lesson=CourseFixtures.lesson;storeCourseSubject=lesson?.subject ?? "Matematik"
            #if DEBUG
            if GalleryFixture.page=="course-feedback"{response="Önce 5'i 2 ile çarparım, sonra 1 eklerim; 11 olur.";feedback=CoursePracticeFeedback(verdict:"correct",feedback:"İşlem sırasını ve girdinin yerine koymayı doğru açıkladın.",nextStep:"Şimdi aynı kuralı farklı bir girdiyle dene.")}
            if ["course-feedback-error","course-feedback-loading"].contains(GalleryFixture.page ?? ""){response="Önce 5 yerine koyar, ikiyle çarpar, bir eklerim; sonuç 11.";checking=GalleryFixture.page=="course-feedback-loading";feedbackError=checking ? nil:"AI hizmetine ulaşılamadı. Yazdığın çözüm duruyor; yeniden dene."}
            #endif
            return}
        do{let course:LearningCourse=try await store.socialRequest("GET","/courses/"+courseID);storeCourseSubject=course.subject;var fetched:CourseLesson=try await store.socialRequest("GET","/courses/"+courseID+"/lessons/"+lessonID);fetched.subject=course.subject;if fetched.ready==false{lesson=try await AIJobs.perform(store,permission:aiPermission,path:"/ai/course/"+courseID+"/lessons/"+lessonID+"/prepare",body:APIClient.encoder.encode(["aiConsent":true]),onPhase:{loadingPhase=$0})}else{lesson=fetched};error=nil}catch is CancellationError{error="Dersi hazırlamak için AI paylaşım izni gerekiyor. İstersen yeniden deneyebilir veya bir eğitmenle çalışabilirsin."}catch{self.error=error.localizedDescription}
    }
    private func check() async{checking=true;feedbackError=nil;defer{checking=false};if store.isScreenshotPreview{feedback=CoursePracticeFeedback(verdict:"partial",feedback:"Sonucu yazdın; hangi işlemi önce yaptığını da anlat.",nextStep:"Girdinin yerine koyduğun sayıyı açıkla.");return};do{feedback=try await AIJobs.perform(store,permission:aiPermission,path:"/ai/course/"+courseID+"/lessons/"+lessonID+"/check",body:APIClient.encoder.encode(PracticeCheckRequest(response:response,aiConsent:true)),onPhase:{phase=$0})}catch is CancellationError{}catch{feedbackError=error.localizedDescription}}
    private func searchURL(_ text:String)->URL{var c=URLComponents(string:"https://www.youtube.com/results")!;c.queryItems=[URLQueryItem(name:"search_query",value:text+" ders konu anlatımı")];return c.url!}
}

private struct AdditionalExampleCard:View {
    let example:WorkedExample;let number:Int
    @State private var revealed=1
    var body:some View{VStack(alignment:.leading,spacing:16){Label("Örnek \(number) · Bir adım ileri",systemImage:"square.stack.3d.up").font(.headline);LessonRichText(example.prompt).font(.body.weight(.medium));ForEach(Array(example.steps.prefix(revealed).enumerated()),id:\.offset){index,step in HStack(alignment:.top,spacing:12){Text("\(index+1)").font(.caption.bold()).foregroundStyle(Theme.blue).frame(width:26,height:26).background(Theme.accentSurface,in:Circle());LessonRichText(step).font(.body).lineSpacing(4)}};if revealed<example.steps.count{Button("Sonraki adımı ve nedenini gör"){revealed+=1}.frame(minHeight:44)}else{LessonRichText(example.answer).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.blue)}}.padding(20).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:22))}
}
private struct TransferPracticeCard:View {
    let practice:GuidedPractice
    @State private var response=""
    @State private var hints=0
    @State private var solution=false
    var body:some View{VStack(alignment:.leading,spacing:16){Label("Yeni bir yerde kullan",systemImage:"arrow.triangle.branch").font(.headline);LessonRichText(practice.prompt).font(.body).lineSpacing(5);AppTextEditor(text:$response).frame(minHeight:110).accessibilityLabel("Çözümünü ve nedenini yaz").onChange(of:response){_,value in if value.count>2500{response=String(value.prefix(2500))}};ForEach(Array(practice.hints.prefix(hints).enumerated()),id:\.offset){_,hint in LessonRichLabel(hint,systemImage:"lightbulb").font(.subheadline).foregroundStyle(.secondary)};if hints<practice.hints.count{Button("Bir ipucu daha"){hints+=1}.frame(minHeight:44)};Button(solution ? "Örnek çözümü gizle":"Çözümümü örnekle karşılaştır"){solution.toggle()}.frame(minHeight:44);if solution{LessonRichText(practice.answer).font(.subheadline).lineSpacing(4)};Text("Bu alıştırma kendini kontrol etmen içindir; otomatik puan veya ders tamamlama kredisi vermez.").font(.caption).foregroundStyle(.secondary)}.padding(20).background(.white,in:RoundedRectangle(cornerRadius:22))}
}

struct CoursePracticeView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    let courseID:String;let lesson:CourseLesson
    @State private var index=0
    @State private var answers=[-1,-1,-1]
    @State private var result:CourseResult?
    @State private var busy=false
    @State private var error:String?
    init(courseID:String,lesson:CourseLesson,previewResult:CourseResult?=nil){self.courseID=courseID;self.lesson=lesson;_answers=State(initialValue:Array(repeating:-1,count:lesson.questions.count));_result=State(initialValue:previewResult)}
    var body:some View{ScrollView{VStack(alignment:.leading,spacing:22){if let result{review(result)}else{AppProgress(value:Double(index+1),total:Double(lesson.questions.count)).tint(Theme.blue);HStack{PipImage(size:75,pose:.writing);Text("\(index+1) / \(lesson.questions.count) · Sıra sende").font(.headline)};LessonRichText(lesson.questions[index].prompt).font(.title2.bold());LessonToolsEntry(subject:lesson.subject ?? "Matematik",topic:lesson.title,content:lesson.questions[index].prompt);ForEach(0..<4,id:\.self){a in Button{answers[index]=a}label:{HStack{LessonRichText(lesson.questions[index].options[a]).frame(maxWidth:.infinity,alignment:.leading);Image(systemName:answers[index]==a ? "checkmark.circle.fill":"circle")}.font(.body.weight(.medium)).padding(18).foregroundStyle(answers[index]==a ? Theme.blue:Color.primary).background(.white,in:RoundedRectangle(cornerRadius:18)).overlay(RoundedRectangle(cornerRadius:18).stroke(answers[index]==a ? Theme.blue:Color.black.opacity(0.09),lineWidth:answers[index]==a ? 2:1))}.buttonStyle(PressButtonStyle()).accessibilityAddTraits(answers[index]==a ? .isSelected:[])};if let error{Text(error).foregroundStyle(.red)};Button{if index<lesson.questions.count-1{index+=1}else{Task{await submit()}}}label:{HStack{if busy{AppProgress().tint(.white)};Text(index<lesson.questions.count-1 ? "Devam et":"Pratiği tamamla").font(.headline)}.frame(maxWidth:.infinity).padding(18).foregroundStyle(.white).background(Theme.blue,in:RoundedRectangle(cornerRadius:18))}.buttonStyle(PressButtonStyle()).disabled(busy || answers[index]<0).opacity(busy || answers[index]<0 ? 0.5:1);if index>0{Button("Önceki soru"){index-=1}.frame(minHeight:44)}}}.padding(22)}.background(Theme.canvas).navigationTitle("Bilgini dene").navigationBarTitleDisplayMode(.inline).sensoryFeedback(.selection,trigger:answers).sensoryFeedback(.success,trigger:result?.passed==true)}
    private func review(_ r:CourseResult)->some View{VStack(alignment:.leading,spacing:22){PipImage(size:150,pose:r.passed ? .celebrate:.thinking).frame(maxWidth:.infinity);Text(r.passed ? "Bir kanat daha açtın!":"Birlikte tekrar bakalım.").font(.title.bold());Text("\(r.score)/\(r.total) doğru").font(.headline).foregroundStyle(Theme.blue);Text(r.passed ? "İlerlemen kaydedildi. Sonraki dersin açıldı.":"Bütün soruları doğru yanıtlayınca sonraki adım açılır. Açıklamaları inceleyip yeniden dene.").foregroundStyle(.secondary);ForEach(Array(r.questions.enumerated()),id:\.offset){i,q in VStack(alignment:.leading,spacing:8){LessonRichLabel(q.prompt,systemImage:r.answers[i]==q.correct ? "checkmark.circle.fill":"arrow.clockwise").font(.headline);if r.answers.indices.contains(i),q.options.indices.contains(r.answers[i]),r.answers[i] != q.correct{Text("Senin yanıtın: "+q.options[r.answers[i]]).font(.subheadline).foregroundStyle(.secondary)};LessonRichText("Doğru yaklaşım: "+q.options[q.correct ?? 0]).font(.subheadline.weight(.medium)).foregroundStyle(Theme.blue);LessonRichText(q.explanation ?? "").font(.subheadline).foregroundStyle(.secondary)}.padding(18).background(.white,in:RoundedRectangle(cornerRadius:18))};if r.passed{NavigationLink("Öğrenme yoluma dön",value:Route.course(courseID)).buttonStyle(AppActionStyle(prominent:true))}else{Button("Yeniden dene"){result=nil;answers=Array(repeating:-1,count:lesson.questions.count);index=0}.buttonStyle(AppActionStyle(prominent:true))}}}
    private func submit() async{busy=true;defer{busy=false};if store.isScreenshotPreview{result=CourseFixtures.result;return};do{result=try await store.socialRequest("POST","/courses/"+courseID+"/lessons/"+lesson.id+"/submit",body:APIClient.encoder.encode(QuizSubmission(answers:answers)));error=nil;await store.social.profile(store.data.userID)}catch is CancellationError{}catch{self.error=error.localizedDescription}}
}
struct TeachingVideoView:View {
    let video:TeachingVideo
    @Environment(\.dismiss)private var dismiss
    @State private var start=false
    var body:some View{NavigationStack{ScrollView{VStack(alignment:.leading,spacing:22){Text(video.title).font(.title2.bold());Text(video.publisher+" · "+video.language).foregroundStyle(.secondary);if start{YouTubeTeachingPlayer(id:video.id).frame(height:230).clipShape(RoundedRectangle(cornerRadius:18))}else{Button{start=true}label:{VStack(spacing:12){Image(systemName:"play.circle.fill").font(.system(size:56));Text("Videoyu oynat").font(.headline)}.foregroundStyle(.white).frame(maxWidth:.infinity).frame(height:210).background(Color.black,in:RoundedRectangle(cornerRadius:18))}.buttonStyle(PressButtonStyle())};Text("Oynatınca YouTube’a bağlanırsın; sağlayıcının gizlilik koşulları geçerlidir. Video izlemek dersi otomatik tamamlamaz.").font(.caption).foregroundStyle(.secondary);Link(destination:URL(string:video.url)!){Label("Oynatılamıyorsa YouTube’da aç",systemImage:"arrow.up.right.square")};Text("Videolar bağımsız eğitim kaynaklarıdır. PeerUp veya eğitmenlerinle resmî bir ortaklık anlamına gelmez.").font(.caption).foregroundStyle(.secondary)}.padding(22)}.navigationTitle("Video dersi").navigationBarTitleDisplayMode(.inline).toolbar{ToolbarItem(placement:.confirmationAction){Button("Bitti"){dismiss()}}}}}
}
private struct YouTubeTeachingPlayer:UIViewRepresentable {
    let id:String
    func makeUIView(context:Context)->WKWebView{let config=WKWebViewConfiguration();config.allowsInlineMediaPlayback=true;let web=WKWebView(frame:.zero,configuration:config);web.scrollView.isScrollEnabled=false;var req=URLRequest(url:URL(string:"https://www.youtube.com/embed/"+id+"?playsinline=1&rel=0")!);req.setValue("https://com.peerup.student.demo",forHTTPHeaderField:"Referer");web.load(req);return web}
    func updateUIView(_ uiView:WKWebView,context:Context){}
    static func dismantleUIView(_ uiView:WKWebView,coordinator:()){uiView.stopLoading();uiView.loadHTMLString("",baseURL:nil)}
}

@MainActor enum CourseFixtures {
    static var isEmpty:Bool{
        #if DEBUG
        return ["courses-empty","home-first"].contains(GalleryFixture.page ?? "")
        #else
        return false
        #endif
    }
    static var error:String?{
        #if DEBUG
        return GalleryFixture.page=="courses-error" ? "Sunucuya ulaşılamıyor. Yeniden dene.":nil
        #else
        return nil
        #endif
    }
    static var allDone:Bool{
        #if DEBUG
        return GalleryFixture.page=="course-complete"
        #else
        return false
        #endif
    }
    static var failedResult:CourseResult{var r=result;r.passed=false;r.score=3;r.answers=[0,1,2,0,0];r.course=course;return r}
    static var completedCount:Int{
        #if DEBUG
        switch GalleryFixture.page{case "course-start":return 0;case "course-after":return 3;case "course-final":return 5;default:break}
        #endif
        return allDone ? 6:2
    }
    static var course:LearningCourse{LearningCourse(id:"sample-course",subject:"Matematik",description:"Bileşke fonksiyonları öğrenmek istiyorum.",level:"Başlangıç",dailyMinutes:10,title:"Fonksiyonlarda ilk uçuş",summary:"Bir girdiden başlayıp iki fonksiyonu birleştirmeye uzanan altı küçük ders.",lessons:["Bir fonksiyon ne yapar?","Girdi ve çıktı","Fonksiyon gösterimi","Adım adım bileşke","İşlem sırası neden önemli?","Kendi örneğini çöz"].enumerated().map{i,t in CourseNode(id:"sample-lesson-\(i)",title:t,goal:"Fonksiyonların dilini bir örnek üzerinden keşfet.",minutes:10,index:i,completed:i<completedCount,locked:i>completedCount,mascot:i%4)},completedLessons:completedCount,created:"2026-10-13")}
    static var lesson:CourseLesson {
        #if DEBUG
        if GalleryFixture.page=="lesson-live",let file=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask).first?.appendingPathComponent("Verified-Lesson.json"),let data=try? Data(contentsOf:file),let lesson=try? APIClient.decoder.decode(CourseLesson.self,from:data){return lesson}
        #endif
        var value=legacyLesson
        let json=#"{"version":2,"concept":"Fonksiyonlar bir girdiyi belirli bir kurala göre çıktıya dönüştürür. Bu kurallarla hem verilen girdinin sonucunu hesaplayabilir hem bir sonucun hangi girdiden oluştuğunu bulabiliriz. İşlem sırasını ve birimleri açıklamak neden doğru sonuca ulaştığımızı anlamamızı sağlar.","objectives":["Girdi, kural ve çıktıyı birbirinden ayırt et.","Bir fonksiyonun değerini gerekçeli adımlarla hesapla.","Verilen çıktıdan girdiyi bul ve sonucu kontrol et."],"sections":[{"title":"Girdi ve çıktı","body":"Bir fonksiyon her girdiye yalnızca bir çıktı atayan kuraldır. Bir makine benzetmesi kullanabiliriz: sayı makineye girer, belirlenen işlemler uygulanır ve bir sonuç çıkar. Aynı girdiyi aynı kurala tekrar verdiğinde aynı sonuç oluşur. f(x)=2x+1 kuralında x girdiyi temsil eder; f ise kuralın adıdır. Örneğin girdi 3 olduğunda önce ikiyle çarpar, sonra bir eklersin. Bu yüzden çıktı 7 olur. Girdi ile çıktı birbirinin yerine kullanılamaz; başlangıçta hangi değerin verildiğini belirlemek gerekir.","check":"Bu fikri kendi cümlelerinle açıkla ve bir örnek ver.","answer":"Girdiyi belirler, kurala yerleştirir, işlem sırasını uygular ve çıktıyı kontrol ederim."},{"title":"Yerine koyma","body":"Parantezdeki sayı, kuraldaki x harfinin yerine yazılmalıdır. f(4) ifadesi f ile 4 sayısının çarpımı değildir. Bu ifadeyi f(x)=2x+1 kuralında kullanırsak 2×4+1 elde ederiz. İşlem önceliği gereği önce çarpma yapılır ve 8 bulunur. Sonra bir eklenir: 9. Çıktıyı geri kontrol etmek için yerine koyma adımını ve işlem sırasını ayrı ayrı yazabiliriz. Bu alışkanlık kural karmaşıklaştığında veya girdi negatif olduğunda oluşabilecek hataları fark etmene yardımcı olur.","check":"Bu fikri kendi cümlelerinle açıkla ve bir örnek ver.","answer":"Girdiyi belirler, kurala yerleştirir, işlem sırasını uygular ve çıktıyı kontrol ederim."},{"title":"İşlemi tersine çevirme","body":"Bazen çıktı verilir ve girdiyi bulman istenir. Bu durumda kuralı bir denklem olarak ele alırız. f(x)=2x+1 için çıktı 11 olsun: 2x+1=11. Önce her iki taraftan 1 çıkarılır; çünkü son uygulanan işlemin tersini yapıyoruz. 2x=10 kalır. Sonra her iki tarafı 2’ye böleriz ve x=5 bulunur. Bulduğumuz girdiyi asıl kurala yerleştirmek sonucun kontrolüdür: 2×5+1=11. İşlemleri ters çevirirken sırayı da tersine çevirmek gerekir.","check":"Bu fikri kendi cümlelerinle açıkla ve bir örnek ver.","answer":"Girdiyi belirler, kurala yerleştirir, işlem sırasını uygular ve çıktıyı kontrol ederim."},{"title":"Günlük hayat modeli","body":"Fonksiyonları günlük hayatta toplam ücret hesaplamak için kullanabiliriz. Bir takside başlangıç ücreti 20 TL ve kilometre başına ücret 8 TL ise toplam maliyet f(x)=20+8x olur. Burada x gidilen kilometredir; çıktı toplam TL tutarıdır. Beş kilometre için önce 8×5=40 hesaplanır, sonra başlangıç ücreti eklenerek 60 TL bulunur. Birimleri belirtmek neyi hesapladığını anlamanı sağlar. Bu basit model bekleme süresi veya ek ücret içermediğinden, gerçek bir tarifenin yalnızca verilen koşullarını temsil eder.","check":"Bu fikri kendi cümlelerinle açıkla ve bir örnek ver.","answer":"Girdiyi belirler, kurala yerleştirir, işlem sırasını uygular ve çıktıyı kontrol ederim."}],"example":{"prompt":"f(x)=2x+1 için f(3) nedir?","steps":["Girdi 3 olduğu için x yerine 3 yaz: 2×3+1.","Önce çarpma işlemini yap: 2×3=6.","Sonra bir ekle: 6+1=7. Kural bu sırayı gerektirir."],"answer":"f(3)=7."},"additionalExamples":[{"prompt":"f(x)=3x-4 ve f(x)=8 ise girdi nedir?","steps":["Çıktıyı yerine yaz: 3x-4=8.","Her iki tarafa dört ekle: 3x=12. Son işlemi tersine çeviriyoruz.","Her iki tarafı üçe böl: x=4. Yerine koyarak 3×4-4=8 olduğunu kontrol et."],"answer":"Girdi 4."}],"practice":{"prompt":"f(x)=2x+1 için f(5) değerini gerekçesiyle bul.","hints":["Önce girdinin hangi sayı olduğunu belirle.","Çarpma ile toplama işlemlerinin sırasını düşün."],"answer":"2×5+1=11; önce çarp, sonra topla."},"misconception":{"wrong":"f(3) ifadesini f ile 3 sayısının çarpımı sanmak.","correction":"f kuralın adıdır. Parantezdeki 3, x yerine konulacak girdidir."},"recap":["Önce girdiyi ve istenen çıktıyı belirle.","Girdiyi kuralın bütün x yerlerine koy.","İşlem sırasını koru ve birimleri kontrol et."],"transfer":{"prompt":"Bir üyelikte 50 TL sabit ücret ve ziyaret başına 15 TL ödeniyor. Dört ziyarette toplam ne ödersin? Kuralı da yaz.","hints":["Sabit ücret ile ziyaret sayısına bağlı ücreti ayır."],"answer":"f(x)=50+15x. Dört ziyaret için f(4)=50+60=110 TL."}}"#
        value.teaching=try? JSONDecoder().decode(CourseTeaching.self,from:Data(json.utf8))
        #if DEBUG
        let page=GalleryFixture.page ?? ""
        if page.hasPrefix("lesson-"){
            value.subject=page.contains("physics") || page.contains("units") ? "Fizik":page.contains("chemistry") || page.contains("elements") ? "Kimya":page.contains("language") || page.contains("pronunciation") ? "İngilizce":"Matematik"
            value.title=value.subject=="Matematik" ? "İkinci derece denklemleri keşfet":value.subject=="Fizik" ? "Hız ve birimleri":value.subject=="Kimya" ? "Moleküllerin dilini oku":"Bir cümleyi dinle, yeniden söyle"
            value.goal="Fikri anla, araçlarla keşfet ve kendi örneğinle açıkla."
            value.teaching?.concept=value.subject=="Kimya" ? #"Bir moleküldeki atom sayısını alttaki indislerden okuruz. Başta yazılan katsayı ise molekül sayısını değiştirir. $$2\mathrm{H}_{2}+\mathrm{O}_{2}\rightarrow2\mathrm{H}_{2}\mathrm{O}$$ Bu örnekte iki tarafta da dört hidrojen ve iki oksijen atomu vardır."#:value.subject=="Fizik" ? #"Ortalama hız yer değiştirmenin geçen zamana oranıdır. $$v=\frac{\Delta x}{\Delta t}$$ Birimleri de sayılar gibi takip et: $$72\,\mathrm{km/h}=20\,\mathrm{m/s}$$"#:#"Bir ikinci derece denklemin iki, bir veya hiç gerçek kökü olabilir. Bunu diskriminantın işareti söyler. Önce katsayıları tanı: $$ax^{2}+bx+c=0$$ Sonra kökleri hesapla: $$x=\frac{-b\pm\sqrt{b^{2}-4ac}}{2a}$$ Burada $a\neq0$. Grafiğin x eksenini kestiği noktalar, denklemin gerçek kökleridir."#
            value.teaching?.example.prompt = #"$$x^{2}-5x+6=0$$ denklemini çarpanlara ayır."#
            value.teaching?.example.steps=[#"Çarpımları 6, toplamları −5 olan iki sayı −2 ve −3’tür. $$(x-2)(x-3)=0$$"#,#"Bir çarpım sıfırsa çarpanlardan en az biri sıfırdır. $$x_{1}=2,\quad x_{2}=3$$"#]
            value.teaching?.example.answer = #"Kökler $x_{1}=2$ ve $x_{2}=3$."#
        }
        #endif
        value.minutes=25
        return value
    }
    static var legacyLesson:CourseLesson{CourseLesson(id:"sample-lesson-2",title:"Fonksiyonları adım adım çöz",goal:"Girdiyi bir kurala yerleştir, işlem sırasını açıkla ve yeni bir örnekte kullan.",minutes:15,index:2,completed:false,locked:false,mascot:0,body:"Girdi bir kurala göre çıktıya dönüşür.",questions:[AIQuestion(prompt:"f(x)=2x+1 ve g(x)=x² ise f(g(3)) kaçtır?",options:["19","49","13","10"]),AIQuestion(prompt:"f(x)=3x-4 kuralında çıktı 8 ise girdi nedir?",options:["4","8","12","2"]),AIQuestion(prompt:"Bir öğrenci f(3)=2×(3+1)=8 diyor. Hatası nerede?",options:["Toplama adımını çarpmadan önce yaptı","Girdiyi hiç yerine koymadı","Çarpma işlemini unuttu","f harfini toplama işareti sandı"]),AIQuestion(prompt:"f(x)=2x+1 ve g(x)=x+3 için neden f(g(2)) ile g(f(2)) farklıdır?",options:["Kuralların uygulanma sırası sonucu değiştirir","Girdi negatif olduğu için","Fonksiyonlar aynı kurala sahip olduğu için","Her zaman aynı sonuç çıkar"]),AIQuestion(prompt:"Bir taksi ücreti f(x)=20+8x ile hesaplanıyor. 60 TL ücret için kaç kilometre yol gidilmiştir?",options:["5","8","10","20"])],videos:[TeachingVideo(id:"ciYDFcHtswI",title:"Fonksiyon nedir?",publisher:"Khan Academy Türkçe",language:"Türkçe",url:"https://www.youtube.com/watch?v=ciYDFcHtswI")],teaching:CourseTeaching(concept:"Bir fonksiyonu bir işlem makinesi gibi düşün. Girdi içeri girer, belirli bir kural uygulanır ve çıktı oluşur. Kuralın adı f, x ise girdinin yerini tutar.",example:WorkedExample(prompt:"f(x)=2x+1 için f(3) değerini bulalım.",steps:["x yerine 3 yaz: f(3)=2×3+1. Çünkü girdi 3.","Önce çarpma: 2×3=6. İşlem önceliğini koruyoruz.","Sonra 1 ekle: 6+1=7. Çıktımız 7."],answer:"f(3)=7"),practice:GuidedPractice(prompt:"Aynı kuralda f(5) değerini bul. İşlemleri hangi sırayla yaptığını da açıkla.",hints:["Önce x yerine hangi sayıyı koyacağını düşün.","Çarpma adımı toplama adımından önce gelir."],answer:"f(5)=2×5+1=10+1=11. Önce girdiyi yerleştirir, sonra çarpar, en son toplarız."),misconception:TeachingMisconception(wrong:"f(3) ifadesini f×3 gibi düşünmek.",correction:"f kuralın adıdır. Parantezdeki 3, kuralın uygulanacağı girdidir; bir çarpma komutu değildir.")))}
    static var result:CourseResult{var c=course;c.completedLessons=3;c.lessons[2].completed=true;c.lessons[3].locked=false;var qs=lesson.questions;for i in qs.indices{qs[i].correct=0;qs[i].explanation=["Önce g(3)=9, sonra f(9)=2×9+1=19.","3x-4=8 ise 3x=12 ve x=4.","2×3+1 işlemi önce çarpma, sonra toplama gerektirir.","f(g(2))=11, g(f(2))=8; farklı işlem sırası farklı sonuç verir.","20+8x=60 ise 8x=40 ve x=5 kilometre."][i]};return CourseResult(score:5,total:5,passed:true,answers:[0,0,0,0,0],questions:qs,course:c)}
}

struct CourseDashboard:View {
    @Environment(AppStore.self)private var store
    @State private var courses:[LearningCourse]=[]
    @State private var loading=true
    private var current:LearningCourse?{courses.first{$0.completedLessons<$0.lessons.count} ?? courses.first}
    var body:some View{
        VStack(alignment:.leading,spacing:20){
            HStack{Text(current==nil ? "İlk yolun":"Öğrenme yolun").font(.subheadline.weight(.medium)).foregroundStyle(.secondary);Spacer();NavigationLink("Tümü",value:Route.courses).font(.subheadline.weight(.medium))}
            if loading && current==nil{VStack(alignment:.leading,spacing:16){SkeletonBlock(width:180,height:26);SkeletonBlock(height:16);SkeletonBlock(height:52,radius:16)}.modifier(SkeletonPulse())}
            else if let c=current{
                VStack(alignment:.leading,spacing:10){
                    Text(c.title).font(.title.weight(.semibold)).tracking(-0.5).fixedSize(horizontal:false,vertical:true)
                    Text(c.lessons.first{!$0.completed}?.title ?? "Bu yolu tamamladın").font(.subheadline).foregroundStyle(.secondary)
                }
                HStack(spacing:16){AppProgress(value:Double(c.completedLessons),total:Double(max(1,c.lessons.count))).tint(Theme.blue);Text("\(c.completedLessons)/\(c.lessons.count) ders").font(.caption).monospacedDigit().foregroundStyle(.secondary)}
                NavigationLink(value:Route.course(c.id)){Text(c.completedLessons<c.lessons.count ? "Öğrenmeye devam et":"Yolunu gözden geçir").font(.headline).frame(maxWidth:.infinity,minHeight:54).foregroundStyle(.white).background(Theme.blue,in:RoundedRectangle(cornerRadius:16))}.buttonStyle(PressButtonStyle()).accessibilityIdentifier("home.continue-course")
            }else{
                HStack(alignment:.center,spacing:16){VStack(alignment:.leading,spacing:10){Text("Neyi öğrenmek\nistiyorsun?").font(.title.weight(.semibold)).tracking(-0.5);Text("Bir konu anlat. Dersler ve pratiklerle sana bir yol hazırlayalım.").font(.subheadline).foregroundStyle(.secondary)};Spacer(minLength:0);PipImage(size:88,pose:.backpack)}
                NavigationLink(value:Route.courseBuilder){Text("İlk yolumu oluştur").font(.headline).frame(maxWidth:.infinity,minHeight:54).foregroundStyle(.white).background(Theme.blue,in:RoundedRectangle(cornerRadius:16))}.buttonStyle(PressButtonStyle())
            }
        }.padding(24).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:24)).overlay(RoundedRectangle(cornerRadius:24).strokeBorder(Color.primary.opacity(0.06)))
        .task{await load()}
    }
    private func load() async{
        defer{loading=false}
        if store.isScreenshotPreview{courses=CourseFixtures.isEmpty ? []:[CourseFixtures.course];return}
        if let cached:CourseCollection=await store.cachedRead("/courses"){courses=cached.courses;loading=false}
        if let result:CourseCollection=try? await store.socialRequest("GET","/courses"){courses=result.courses}
    }
}

struct BadgeGuideView:View {
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:24) {
                HStack {
                    CompanionArt(index:2,size:90)
                    VStack(alignment:.leading,spacing:8) {
                        Text("Bir adım.\nBir hatıra.").font(.title.bold())
                        Text("Rozetlerin hikâyelerini keşfet.").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Text("Rozet tasarımlarını keşfet. Kazandıkların profilinde görünür.").font(.caption).foregroundStyle(.secondary)
                LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:16) {
                    ForEach(BadgeDefinition.all) { d in
                        VStack(spacing:13) {
                            BadgeMark(definition:d,size:100)
                            Text(d.title).font(.headline).multilineTextAlignment(.center)
                            Text(d.detail).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                        .padding(18).frame(maxWidth:.infinity,minHeight:220,alignment:.top)
                        .background(.white,in:RoundedRectangle(cornerRadius:24))
                    }
                }
            }.padding(20)
        }
        .background(Theme.canvas).navigationTitle("Rozet rehberi").navigationBarTitleDisplayMode(.inline)
    }
}
