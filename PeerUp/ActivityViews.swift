import SwiftUI

struct ActivityView:View {
    @Environment(AppStore.self)private var store
    @State private var summary=LearningSummary()
    @State private var loading=true
    @State private var error:String?
    private var stats:LearningStats?{summary.stats}
    var body:some View {
        ScrollViewReader{proxy in ScrollView{VStack(alignment:.leading,spacing:24){
            HStack(alignment:.top){VStack(alignment:.leading,spacing:8){Text("Küçük adımlar.\nGözle görülür ilerleme.").font(.system(.largeTitle,design:.default,weight:.bold)).tracking(-0.8);Text("Başkasının değil, kendi yolculuğun.").font(.subheadline).foregroundStyle(.secondary)};Spacer();PipIllustration(size:72,pose:.proud)}
            if store.isScreenshotPreview{Label("Örnek ilerleme · gerçek puan değildir",systemImage:"info.circle").font(.caption).foregroundStyle(.secondary)}
            if loading{AppProgress("İlerlemen yükleniyor…")}
            if let error{StatePanel(kind:.error,title:"İlerlemene ulaşamadık",message:error,actionTitle:"Yeniden dene",action:{Task{await load()}})}
            milestone
            HStack(spacing:10){metric("Pratik",value:"\(stats?.attempts ?? 0)",icon:"pencil.line",color:Theme.blue);metric("Başarı",value:"\(stats?.accuracy ?? 0)%",icon:"target",color:Theme.sage);metric("Oturum",value:"\(store.data.sessions.filter{$0.status == .completed}.count)",icon:"person.2.fill",color:Theme.amber)}
            weekly
            if let subjects=stats?.subjects,!subjects.isEmpty{Text("Konu konu güçleniyorsun").font(.title3.bold());ForEach(subjects,id:\.subject){p in VStack(alignment:.leading,spacing:12){HStack{Text(p.subject).font(.headline);Spacer();Text("\(p.passed) / \(p.attempts)").font(.subheadline.bold()).monospacedDigit()};AppProgress(value:Double(p.passed),total:Double(max(1,p.attempts))).tint(Theme.accent);Text("%80 ve üzeri tamamlanan pratik / tüm denemeler").font(.caption).foregroundStyle(.secondary)}.padding(20).background(Theme.soft,in:RoundedRectangle(cornerRadius:24))}}
            if !loading && stats?.attempts==0{StatePanel(kind:.empty,title:"İlk adımın için yer var",message:"Bir konu seç, kısa dersi keşfet ve pratiğini tamamla.",mascot:.cheer).id("activity.empty-card")}
            NavigationLink{AIWorkshopView(initialKind:"quiz")}label:{Label("Bir küçük pratik daha",systemImage:"arrow.right.circle.fill").font(.headline).frame(maxWidth:.infinity).padding(20).foregroundStyle(.white).background(Theme.accent,in:RoundedRectangle(cornerRadius:18)).shadow(color:Color.black.opacity(0.07),radius:8,y:3)}
            HStack{NavigationLink("Geçmişim",value:Route.history);Spacer();NavigationLink("Rozetlerim",value:Route.achievements)}.font(.subheadline.bold()).frame(minHeight:44)
            Text("Yazılı cevapların AI ile değerlendirilir; puanlar yaklaşık öğrenme geri bildirimidir. Haftalık pratik günleri UTC saatine göre gösterilir. Kaçırılan bir gün ilerlemeni silmez.").font(.caption).foregroundStyle(.secondary).layoutAuditID("last.activity")
        }.padding(20).padding(.bottom,20)}.background(Theme.canvas).navigationTitle("İlerleme").navigationBarTitleDisplayMode(.inline).task{await load()
            #if DEBUG
            if GalleryFixture.page=="activity-empty"{try? await Task.sleep(for:.milliseconds(100));proxy.scrollTo("activity.empty-card",anchor:.center)}
            #endif
        }.peerRefreshable{await store.refresh();await load()}}
    }
    private var milestone:some View{HStack(spacing:22){GoalRing(progress:Double(min(20,summary.completedLessons))/20);VStack(alignment:.leading,spacing:8){Text("\(summary.completedLessons) / 20").font(.title.bold()).monospacedDigit();Text("Tamamlanan pratik").font(.subheadline);Text(summary.completedLessons>=20 ? "Katılım belgen hazır.":"Belgene \(max(0,20-summary.completedLessons)) küçük adım kaldı.").font(.caption).foregroundStyle(.secondary);NavigationLink("Belgeme bak",value:Route.certificates).font(.subheadline.bold()).frame(minHeight:44)}}.padding(22).frame(maxWidth:.infinity,alignment:.leading).background(Theme.soft,in:RoundedRectangle(cornerRadius:28))}
    private func metric(_ title:String,value:String,icon:String,color:Color)->some View{VStack(alignment:.leading,spacing:14){Image(systemName:icon).foregroundStyle(color);Text(value).font(.title2.bold()).monospacedDigit();Text(title).font(.caption).foregroundStyle(.secondary)}.frame(maxWidth:.infinity,alignment:.leading).padding(16).background(color.opacity(0.08),in:RoundedRectangle(cornerRadius:22))}
    private var weekly:some View{VStack(alignment:.leading,spacing:18){HStack{Text("Son 7 gün").font(.headline);Spacer();Text("\(stats?.weekly.reduce(0){$0+$1.count} ?? 0) pratik").font(.caption.bold()).foregroundStyle(Theme.blue)};HStack(alignment:.bottom,spacing:10){ForEach(stats?.weekly ?? [],id:\.day){day in VStack(spacing:10){Text("\(day.count)").font(.caption.bold()).monospacedDigit();RoundedRectangle(cornerRadius:10).fill(day.count>0 ? Theme.blue:Theme.blue.opacity(0.12)).frame(height:max(12,CGFloat(day.count)*24)).frame(maxHeight:120);Text(String(day.day.suffix(2))).font(.caption).foregroundStyle(.secondary)}.frame(maxWidth:.infinity)}}.frame(height:160,alignment:.bottom);Text("Tamamlanan denemeler · Ayın günü").font(.caption).foregroundStyle(.secondary)}.padding(22).background(Theme.soft,in:RoundedRectangle(cornerRadius:28))}
    private func load() async{loading=true;defer{loading=false};if store.isScreenshotPreview{summary=LearningFixtures.summary;summary.stats=LearningFixtures.stats
        #if DEBUG
        if GalleryFixture.page=="activity-empty"{summary=LearningSummary();summary.stats=LearningStats(attempts:0,accuracy:0,weekly:LearningFixtures.stats.weekly.map{PracticeDay(day:$0.day,count:0)},subjects:[])}
        #endif
        error=nil;return};do{summary=try await store.socialRequest("GET","/learning");error=nil}catch{self.error=error.localizedDescription}}
}
struct ActivityChartCard:View {
    @Environment(AppStore.self)private var store
    @State private var average=false
    @State private var compare=false
    private var weekStart:Date {Calendar.current.dateInterval(of:.weekOfYear,for:Date())?.start ?? Date()}
    private func values(previous:Bool)->[Double] {
        let cal=Calendar.current
        let start=previous ? cal.date(byAdding:.day,value:-7,to:weekStart)!:weekStart
        return (0..<7).map{day in let d=cal.date(byAdding:.day,value:day,to:start)!;return Double(store.data.sessions.filter{s in s.status == .completed && s.completedAt.map{cal.isDate($0,inSameDayAs:d)}==true}.reduce(0){$0+$1.duration})}
    }
    var body:some View {
        let current=values(previous:false),last=values(previous:true)
        let maxValue=max(30,(current+last).max() ?? 30)
        let total=Int(current.reduce(0,+))
        return VStack(alignment:.leading,spacing:0){
            VStack(alignment:.leading,spacing:22){
                HStack{Text("Öğrenme ritmin").font(.headline);Spacer();Text("\(total) dk").font(.subheadline).monospacedDigit().foregroundStyle(Theme.blue)}
                GeometryReader{geo in
                    let width=geo.size.width
                    ZStack(alignment:.bottom){
                        HStack(alignment:.bottom,spacing:7){ForEach(0..<7,id:\.self){i in VStack(spacing:0){Spacer(minLength:0);Text("\(Int(current[i]))").font(.caption2).foregroundStyle(current[i]>0 ? Theme.black:.white.opacity(0.8)).padding(.top,10);Spacer(minLength:5);Text(dayLabel(i)).font(.caption2).foregroundStyle(current[i]>0 ? Theme.black:.white.opacity(0.8)).padding(.bottom,13)}.frame(maxWidth:.infinity).frame(height:max(66,CGFloat(current[i]/maxValue)*130+66)).background(current[i]>0 ? Color.white:Color.white.opacity(0.12),in:Capsule()).overlay(Capsule().stroke(.white.opacity(current[i]>0 ? 0:0.45),style:StrokeStyle(lineWidth:1,dash:current[i]>0 ? []:[4,5])))}}
                        if compare{chartPath(last,max:maxValue,width:width,height:170).stroke(.white.opacity(0.65),style:StrokeStyle(lineWidth:2,dash:[5,5]))}
                        chartPath(current,max:maxValue,width:width,height:170).stroke(LinearGradient(colors:[Theme.sage,Theme.blue],startPoint:.leading,endPoint:.trailing),style:StrokeStyle(lineWidth:5,lineCap:.round,lineJoin:.round))
                        if average{let mean=current.reduce(0,+)/7;Path{p in let y=170-CGFloat(mean/maxValue)*120-38;p.move(to:CGPoint(x:0,y:y));p.addLine(to:CGPoint(x:width,y:y))}.stroke(Theme.blue.opacity(0.6),style:StrokeStyle(lineWidth:1,dash:[3,4]))}
                    }
                }.frame(height:200)
                HStack(spacing:14){Label("Bu hafta",systemImage:"circle.fill");if compare{Label("Önceki hafta",systemImage:"circle.dashed")}}.font(.caption2).foregroundStyle(.white.opacity(0.7))
            }.padding(23).foregroundStyle(.white).background(Theme.black,in:RoundedRectangle(cornerRadius:35))
            VStack(spacing:12){AppToggle("Ortalama çizgisi",isOn:$average);AppToggle("Önceki haftayla karşılaştır",isOn:$compare)}.font(.caption).tint(Theme.accent).padding(20)
            if total==0{Text("İlk tamamlanan oturumundan sonra bu alan gerçek çalışma sürelerinle dolacak.").font(.caption).foregroundStyle(.secondary).padding(.horizontal,20).padding(.bottom,18)}
        }.background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:35))
    }
    private func dayLabel(_ index:Int)->String {let date=Calendar.current.date(byAdding:.day,value:index,to:weekStart)!;return date.formatted(.dateTime.weekday(.abbreviated))}
    private func chartPath(_ values:[Double],max:Double,width:CGFloat,height:CGFloat)->Path {Path{p in for i in values.indices{let pt=CGPoint(x:(CGFloat(i)+0.5)*width/7,y:height-CGFloat(values[i]/max)*120-38);if i==0{p.move(to:pt)}else{p.addLine(to:pt)}}}}
}
