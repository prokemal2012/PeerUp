import SwiftUI

struct RoadCheckpoint:Codable,Identifiable,Hashable {
    var id:String;var unitID:String;var kind:String;var title:String;var locked:Bool;var completed:Bool;var score:Int;var total:Int
    var artwork:String{locked ? "locked":kind=="review" ? "target":kind=="mastery" ? "crown":kind=="treasure" ? "treasure":"finish"}
    var detail:String{switch kind{case "review":return "İlk yarıda öğrendiklerini karma sorularla hatırla.";case "mastery":return "Bütün bölümün kavramlarını bir araya getiren daha uzun bir pratik.";case "treasure":return "Bu bölümün önemli fikirlerini ve derslerini bir arada aç.";default:return "Tamamladığın bölüme dönüp bak. Sıradaki yolunu seç."}}
    var action:String{kind=="review" || kind=="mastery" ? "Seviyeye başla":kind=="treasure" ? "Sandığı aç":"Finali gör"}
}
struct CheckpointContent:Decodable {
    var checkpoint:RoadCheckpoint;var unitTitle:String;var revision:String?;var questions:[AIQuestion]?;var points:[String]?;var lessons:[CheckpointLesson]?;var completedLessons:Int?;var minutes:Int?;var course:LearningCourse?
}
struct CheckpointLesson:Decodable,Identifiable {var id:String;var title:String;var goal:String}
struct CheckpointResult:Decodable {var score:Int;var total:Int;var passed:Bool;var answers:[Int];var questions:[AIQuestion];var course:LearningCourse}
private struct CheckpointSubmission:Encodable{var revision:String;var answers:[Int]}

struct CheckpointArt:View {
    var name:String;var size:CGFloat=82;var active=false
    var body:some View {
        Color.clear.frame(width:size,height:size).overlay {
            if let image=VisualAssetCache.image("checkpoint-"+name),let frame=VisualAssetCache.frames["checkpoint-"+name],let anchor=frame.anchor,anchor.count==4 {
                let scale=size/CGFloat(anchor[2])
                Image(uiImage:image).resizable().interpolation(.high).scaledToFit()
                    .frame(width:CGFloat(frame.rect[2])*scale,height:CGFloat(frame.rect[3])*scale)
                    .offset(x:(CGFloat(frame.rect[2])/2-CGFloat(anchor[0])-CGFloat(anchor[2])/2)*scale,y:(CGFloat(frame.rect[3])/2-CGFloat(anchor[1])-CGFloat(anchor[3])/2)*scale)
            }else{Image(systemName:"book.closed.fill").resizable().scaledToFit().padding(18).foregroundStyle(Theme.blue)}
        }.shadow(color:active ? Theme.blue.opacity(0.18):.black.opacity(0.08),radius:active ? 8:3,y:3)
            .accessibilityHidden(true).allowsHitTesting(false)
    }
}

/// All questions and scoring come from the authenticated backend. This screen
/// never awards lesson or certificate credit for repeating existing material.
struct RoadCheckpointView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    @Environment(\.peerReduceMotion)private var reduced
    let courseID:String;let checkpoint:RoadCheckpoint
    @State private var content:CheckpointContent?
    @State private var answers:[Int]=[]
    @State private var index=0
    @State private var result:CheckpointResult?
    @State private var error:String?
    @State private var busy=false
    private var path:String{"/courses/"+courseID+"/checkpoints/"+checkpoint.unitID+"/"+checkpoint.kind}
    private var isQuiz:Bool{checkpoint.kind=="review" || checkpoint.kind=="mastery"}
    var body:some View {
        Group{
            if let content {
                ScrollViewReader{proxy in ScrollView{VStack(alignment:.leading,spacing:24){
                    if let result {review(result)}
                    else if isQuiz,let questions=content.questions,!questions.isEmpty,questions.indices.contains(index),answers.indices.contains(index) {
                        VStack(alignment:.leading,spacing:16){HStack(spacing:14){CheckpointArt(name:checkpoint.artwork,size:58);VStack(alignment:.leading,spacing:5){Text(checkpoint.title).font(.title3.weight(.bold));Text(content.unitTitle).font(.caption).foregroundStyle(.secondary)}};AppProgress(value:Double(index+1),total:Double(questions.count));HStack{Text("SORU \(index+1) / \(questions.count)").font(.caption.weight(.bold)).foregroundStyle(Theme.blue);Spacer();Text("Kendi hızında").font(.caption).foregroundStyle(.secondary)}}.id("question-top")
                        Text(questions[index].prompt).font(.title2.weight(.semibold)).fixedSize(horizontal:false,vertical:true)
                        ForEach(questions[index].options.indices,id:\.self){option in
                            Button{answers[index]=option}label:{HStack(alignment:.top,spacing:12){Text(questions[index].options[option]).frame(maxWidth:.infinity,alignment:.leading);Image(systemName:answers[index]==option ? "checkmark.circle.fill":"circle")}.font(.body.weight(.medium)).padding(18).foregroundStyle(answers[index]==option ? Theme.blue:Color.primary).background(.white,in:RoundedRectangle(cornerRadius:18)).overlay(RoundedRectangle(cornerRadius:18).strokeBorder(answers[index]==option ? Theme.blue:Color.primary.opacity(0.09),lineWidth:answers[index]==option ? 2:1))}.buttonStyle(PressButtonStyle()).disabled(busy).accessibilityIdentifier("checkpoint.answer.\(option)").accessibilityAddTraits(answers[index]==option ? .isSelected:[])
                        }
                        Text(checkpoint.kind=="mastery" ? "Bölüm boyunca öğrendiğin fikirleri birlikte kullan. Yanlışlarını sonunda açıklamalarıyla inceleyebilirsin.":"Hatırlamaya çalışmak öğrenmenin bir parçası. Sonunda bütün açıklamaları göreceksin.").font(.caption).foregroundStyle(.secondary)
                    }else if !isQuiz{summary(content)}
                    else{StatePanel(kind:.empty,title:"Bu pratik henüz hazır değil.",message:"Önce bölümdeki dersleri açıp tamamla.",actionTitle:"Yoluma dön",action:{dismiss()})}
                    if let error{Label(error,systemImage:"exclamationmark.circle").font(.subheadline).foregroundStyle(.red).padding(16).background(.red.opacity(0.05),in:RoundedRectangle(cornerRadius:16))}
                    Color.clear.frame(height:1).layoutAuditID("last.checkpoint")
                }.padding(22).frame(maxWidth:700).frame(maxWidth:.infinity)}.onChange(of:index){_,_ in withAnimation(reduced ? nil:.easeOut(duration:0.16)){proxy.scrollTo("question-top",anchor:.top)}}.onChange(of:result != nil){_,_ in proxy.scrollTo("question-top",anchor:.top)}}
            }else if let error{StatePanel(kind:.error,title:"Yol noktası açılamadı",message:error,actionTitle:"Yeniden dene",action:{Task{await load()}})}
            else{VStack(spacing:20){CheckpointArt(name:checkpoint.artwork,size:82);AppProgress("Özel seviyen yükleniyor…")}.padding(24)}
        }.background(Theme.canvas).navigationTitle(checkpoint.title).navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge:.bottom,spacing:0){if let content{BottomActionBar{footer(content)}}}
            .task{await load()}.sensoryFeedback(.selection,trigger:answers).sensoryFeedback(.success,trigger:result?.passed==true)
    }
    @ViewBuilder private func footer(_ c:CheckpointContent)->some View {
        if result != nil || !isQuiz {Button{dismiss()}label:{Label("Öğrenme yoluma dön",systemImage:"arrow.turn.up.left").font(.headline).frame(maxWidth:.infinity).padding(17).foregroundStyle(.white).background(Theme.blue,in:RoundedRectangle(cornerRadius:17))}.buttonStyle(PressButtonStyle()).layoutAuditID("action.checkpoint")}
        else if let questions=c.questions,questions.indices.contains(index),answers.indices.contains(index){
            HStack(spacing:12){if index>0{Button{index-=1}label:{Image(systemName:"arrow.left").font(.headline).frame(width:48,height:54).background(.white,in:RoundedRectangle(cornerRadius:16))}.accessibilityLabel("Önceki soru").disabled(busy)}
                PrimaryButton(title:busy ? "Kontrol ediliyor…":index<questions.count-1 ? "Devam et":"Sonucu gör",icon:"arrow.right",isLoading:busy){if index<questions.count-1{index+=1}else{Task{await submit(c)}}}.disabled(busy || answers[index]<0).accessibilityIdentifier("checkpoint.next").layoutAuditID("action.checkpoint")
            }
        }
    }
    private func summary(_ c:CheckpointContent)->some View {
        VStack(alignment:.leading,spacing:24){
            CheckpointArt(name:checkpoint.kind=="finish" ? "trophy":"treasure",size:112).frame(maxWidth:.infinity).padding(.vertical,12)
            Text(checkpoint.kind=="finish" ? "Bir bölüm daha,\nbir adım daha ileri.":"Yanına alacakların.").font(.largeTitle.weight(.bold)).id("question-top")
            Text(c.unitTitle).font(.title3.weight(.semibold))
            if checkpoint.kind=="finish"{HStack(spacing:12){stat("DERS",value:String(c.completedLessons ?? 0));stat("PLANLANAN DK",value:String(c.minutes ?? 0))};Text("Bölümdeki dersleri başarıyla tamamladın. Özel pratikleri istediğin zaman yeniden açabilirsin.").font(.subheadline).foregroundStyle(.secondary)}
            VStack(alignment:.leading,spacing:16){Label("Önemli fikirler",systemImage:"bookmark").font(.headline);ForEach(Array((c.points ?? []).enumerated()),id:\.offset){_,point in Label{Text(point).font(.subheadline).fixedSize(horizontal:false,vertical:true)}icon:{Image(systemName:"checkmark").foregroundStyle(Theme.blue)}}}.padding(20).background(.white,in:RoundedRectangle(cornerRadius:22))
            ForEach(c.lessons ?? []){lesson in NavigationLink(value:Route.courseLesson(courseID,lesson.id)){HStack{VStack(alignment:.leading,spacing:6){Text(lesson.title).font(.subheadline.weight(.semibold));Text(lesson.goal).font(.caption).foregroundStyle(.secondary)};Spacer();Image(systemName:"arrow.up.right")}.padding(18).background(.white,in:RoundedRectangle(cornerRadius:18))}.buttonStyle(PressButtonStyle())}
            if checkpoint.kind=="finish"{NavigationLink(value:Route.courseBuilder){Label("Yeni bir merak keşfet",systemImage:"plus").font(.headline).frame(maxWidth:.infinity,minHeight:48)}.buttonStyle(AppActionStyle())}
        }
    }
    private func stat(_ title:String,value:String)->some View{VStack(alignment:.leading,spacing:7){Text(value).font(.title.weight(.bold)).monospacedDigit();Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)}.padding(18).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:19))}
    private func review(_ r:CheckpointResult)->some View {
        VStack(alignment:.leading,spacing:22){CheckpointArt(name:r.passed ? "trophy":checkpoint.artwork,size:108).frame(maxWidth:.infinity).padding(.top,12).id("question-top");Text(r.passed ? "Fikirler yerine oturdu.":"Biraz daha pekiştirelim.").font(.largeTitle.bold());Text("\(r.score) / \(r.total) doğru").font(.title3.weight(.semibold)).foregroundStyle(Theme.blue);Text(r.passed ? "Bu özel seviyedeki başarın kaydedildi.":"Açıklamaları incele ve yeniden dene. En iyi sonucun korunur.").font(.subheadline).foregroundStyle(.secondary)
            ForEach(Array(r.questions.enumerated()),id:\.offset){i,q in VStack(alignment:.leading,spacing:10){Label(q.prompt,systemImage:r.answers.indices.contains(i) && r.answers[i]==q.correct ? "checkmark.circle.fill":"arrow.clockwise").font(.headline);if let correct=q.correct,q.options.indices.contains(correct){Text(q.options[correct]).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.blue)};if let explanation=q.explanation{Text(explanation).font(.subheadline).foregroundStyle(.secondary)}}.padding(18).background(.white,in:RoundedRectangle(cornerRadius:20))}
            Button{result=nil;index=0;answers=Array(repeating:-1,count:content?.questions?.count ?? 0);error=nil}label:{Label("Yeniden pratik yap",systemImage:"arrow.clockwise").font(.headline).frame(maxWidth:.infinity,minHeight:48)}.buttonStyle(AppActionStyle())
            Text("Özel pratikler ders veya katılım belgesi sayısını artırmaz.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private func load() async {
        error=nil
        if store.isScreenshotPreview{content=CheckpointFixtures.content(checkpoint);answers=Array(repeating:-1,count:content?.questions?.count ?? 0)
            #if DEBUG
            if GalleryFixture.page=="checkpoint-success"{result=CheckpointFixtures.result(checkpoint)}
            if GalleryFixture.page=="checkpoint-error"{content=nil;error="Bağlantı kesildi. İlerlemen duruyor; yeniden dene."}
            #endif
            return
        }
        do{let c:CheckpointContent=try await store.socialRequest("GET",path);content=c;answers=Array(repeating:-1,count:c.questions?.count ?? 0);index=0}catch is CancellationError{}catch{self.error=error.localizedDescription}
    }
    private func submit(_ c:CheckpointContent) async {
        guard !busy,let revision=c.revision else{return};busy=true;error=nil;defer{busy=false}
        if store.isScreenshotPreview{result=CheckpointFixtures.result(checkpoint);return}
        do{result=try await store.socialRequest("POST",path+"/submit",body:APIClient.encoder.encode(CheckpointSubmission(revision:revision,answers:answers)))}catch is CancellationError{}catch{self.error=error.localizedDescription}
    }
}

@MainActor enum CheckpointFixtures {
    static func state(_ course:LearningCourse,_ unit:CourseUnit,_ kind:String)->RoadCheckpoint {
        let nodes=Array(course.lessons.dropFirst(unit.startIndex).prefix(unit.lessonCount));let required=kind=="review" ? Array(nodes.prefix(max(1,(nodes.count+1)/2))):nodes
        let unlocked = !required.isEmpty && required.allSatisfy(\.completed)
        return RoadCheckpoint(id:unit.id+":"+kind,unitID:unit.id,kind:kind,title:kind=="review" ? "Hatırlama molası":kind=="mastery" ? "Ustalık sınaması":kind=="treasure" ? "Bilgi sandığı":"Bölüm finali",locked:!unlocked,completed:kind=="finish" && unlocked,score:0,total:0)
    }
    static func content(_ state:RoadCheckpoint)->CheckpointContent {CheckpointContent(checkpoint:state,unitTitle:CourseFixtures.course.title,revision:"preview",questions:CourseFixtures.lesson.questions,points:CourseFixtures.lesson.teaching?.recap,lessons:CourseFixtures.course.lessons.map{CheckpointLesson(id:$0.id,title:$0.title,goal:$0.goal)},completedLessons:6,minutes:60,course:CourseFixtures.course)}
    static func result(_ state:RoadCheckpoint)->CheckpointResult{let r=CourseFixtures.result;return CheckpointResult(score:r.score,total:r.total,passed:true,answers:r.answers,questions:r.questions,course:r.course)}
}

struct RoadCheckpointButton:View {
    let checkpoint:RoadCheckpoint;var size:CGFloat=64;var onOpen:(RoadCheckpoint)->Void
    @State private var presented=false
    var body:some View {
        Button{presented.toggle()}label:{CheckpointArt(name:checkpoint.kind=="review" ? "target":checkpoint.kind=="mastery" ? "crown":checkpoint.kind=="treasure" ? "treasure":"finish",size:size,active:!checkpoint.locked && !checkpoint.completed).saturation(checkpoint.locked ? 0.15:1).overlay(alignment:.bottomTrailing){if checkpoint.locked{Image(systemName:"lock.fill").font(.system(size:12,weight:.semibold)).foregroundStyle(.secondary).padding(6).background(.white,in:Circle())}}.overlay(alignment:.bottomTrailing){if checkpoint.completed && checkpoint.kind != "finish"{Image(systemName:"checkmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white,Theme.blue).font(.title3).background(.white,in:Circle()).offset(x:2,y:2)}}}.buttonStyle(PressButtonStyle()).accessibilityIdentifier("road.checkpoint."+checkpoint.kind).accessibilityLabel(checkpoint.title+(checkpoint.locked ? ", kilitli":checkpoint.completed ? ", tamamlandı":", seçenekleri göster"))
            .popover(isPresented:$presented,attachmentAnchor:.rect(.bounds),arrowEdge:.bottom){ScrollView{VStack(alignment:.leading,spacing:14){Text(checkpoint.kind=="finish" ? "BÖLÜM SONU":"ÖZEL DURAK").font(.caption.weight(.bold)).foregroundStyle(Theme.blue);Text(checkpoint.title).font(.title3.bold());Text(checkpoint.detail).font(.subheadline).foregroundStyle(.secondary)
                if checkpoint.locked{Label(checkpoint.kind=="review" ? "Bölümün ilk yarısındaki dersleri tamamla.":"Bu bölümdeki bütün dersleri tamamla.",systemImage:"lock").font(.subheadline)}else{if checkpoint.total>0{Text("En iyi sonuç: \(checkpoint.score)/\(checkpoint.total)").font(.subheadline.weight(.semibold))};Button{presented=false;onOpen(checkpoint)}label:{Label(checkpoint.action,systemImage:"arrow.right").font(.headline).padding(15).frame(maxWidth:.infinity).foregroundStyle(.white).background(Theme.blue,in:RoundedRectangle(cornerRadius:16))}.buttonStyle(PressButtonStyle()).accessibilityIdentifier("road.special.start")}
                if checkpoint.kind=="review" || checkpoint.kind=="mastery"{Text("Ek pratik. Ana ders ilerlemeni değiştirmez.").font(.caption).foregroundStyle(.secondary)}
            }.padding(20)}.frame(width:270).frame(maxHeight:400).presentationCompactAdaptation(.popover)}
    }
}
