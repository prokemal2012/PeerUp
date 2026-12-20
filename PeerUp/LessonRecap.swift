import SwiftUI

struct RecapTask:Codable,Identifiable,Equatable,Sendable {
    var id:String=UUID().uuidString
    var title:String=""
    var done:Bool?=nil
}
struct RecapContent:Codable,Equatable,Sendable {
    var summary:String=""
    var feedback:String=""
    var takeaways:[String]=[]
    var tasks:[RecapTask]=[]
}
struct LessonRecap:Codable,Equatable,Sendable {
    var bookingID:String
    var canEdit:Bool
    var isPublished:Bool
    var revision:Int
    var publishedRevision:Int
    var updatedAt:Date?
    var publishedAt:Date?
    var draft:RecapContent?
    var content:RecapContent?
    var learnerNote:String
}

struct LessonRecapView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.peerReduceMotion)private var reduceMotion
    let id:UUID
    @State private var recap:LessonRecap?
    @State private var error:String?
    @State private var loading=true
    @State private var editor=false
    @State private var note=""
    @State private var noteBusy=false
    @State private var pendingTask:String?
    @State private var notice:String?
    @State private var celebration=0
    private var endpoint:String{"/bookings/\(id.uuidString)/recap"}
    private var session:StudySession?{store.session(id)}
    private var finished:Int{recap?.content?.tasks.filter{$0.done==true}.count ?? 0}
    private var taskCount:Int{recap?.content?.tasks.count ?? 0}
    private var motion:Animation?{reduceMotion ? nil:.snappy(duration:0.25,extraBounce:0.04)}
    var body:some View {
        ScrollView{
            VStack(alignment:.leading,spacing:22){
                if let session{header(session)}
                if let notice{Label(notice,systemImage:"checkmark.circle.fill").font(.subheadline.weight(.medium)).foregroundStyle(Theme.blue).padding(15).frame(maxWidth:.infinity,alignment:.leading).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:16)).transition(.move(edge:.top).combined(with:.opacity)).accessibilityIdentifier("recap.success")}
                if loading && recap==nil{skeleton}
                else if let recap{
                    if let content=recap.content{published(content,recap)}
                    else{empty(recap)}
                }
                if let error{StatePanel(kind:.error,title:"Özet güncellenemedi",message:error);Button("Yeniden dene"){Task{await load()}}.buttonStyle(PressButtonStyle()).frame(minHeight:44).accessibilityIdentifier("recap.retry")}
            }.padding(20)
        }
        .background(Theme.canvas)
        .navigationTitle("Ders özeti").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge:.bottom){if let recap{BottomActionBar{
            if recap.canEdit{PrimaryButton(title:recap.isPublished ? "Özeti düzenle":"Özeti hazırla",icon:"square.and.pencil"){editor=true}.accessibilityIdentifier("recap.edit").layoutAuditID("action.recap")}
            else if recap.isPublished{NavigationLink(value:Route.messages(id)){Label("Eğitmeninle konuş",systemImage:"bubble.left.and.bubble.right").font(.headline).frame(maxWidth:.infinity,minHeight:50).foregroundStyle(.white).background(Theme.blue,in:RoundedRectangle(cornerRadius:17))}.buttonStyle(PressButtonStyle()).layoutAuditID("action.recap")}
        }}}
        .task(id:id){await load()}
        .peerRefreshable{await load()}
        .sheet(isPresented:$editor,onDismiss:{if !store.isScreenshotPreview{Task{await load()}}}){if let recap{NavigationStack{RecapEditorView(id:id,initial:recap){value,published in
            withAnimation(motion){self.recap=value;notice=published ? "Ders özeti öğrencinle paylaşıldı.":"Taslağın yalnızca sana görünür.";if published{celebration+=1}}
        }}}}
        .sensoryFeedback(.success,trigger:celebration)
    }
    private func header(_ session:StudySession)->some View {
        VStack(alignment:.leading,spacing:14){
            HStack(alignment:.top,spacing:14){
                Image(systemName:"book.closed.fill").font(.system(size:22,weight:.medium)).foregroundStyle(Theme.blue).frame(width:52,height:52).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:17))
                VStack(alignment:.leading,spacing:5){Text(session.subject).font(.caption.weight(.semibold)).foregroundStyle(.secondary);Text(session.topic).font(.title2.weight(.bold)).fixedSize(horizontal:false,vertical:true)}
            }
            ViewThatFits(in:.horizontal){HStack{Label(session.peerName,systemImage:"person.crop.circle");Spacer();Text("\(session.duration) dk · "+session.date.formatted(date:.abbreviated,time:.omitted))};VStack(alignment:.leading,spacing:6){Label(session.peerName,systemImage:"person.crop.circle");Text("\(session.duration) dk · "+session.date.formatted(date:.abbreviated,time:.omitted))}}.font(.caption).foregroundStyle(.secondary)
        }.padding(20).frame(maxWidth:.infinity,alignment:.leading).background(.background,in:RoundedRectangle(cornerRadius:24)).accessibilityElement(children:.combine)
    }
    @ViewBuilder private func published(_ content:RecapContent,_ document:LessonRecap)->some View {
        if document.canEdit && document.revision>document.publishedRevision{Label("Yeni değişikliklerin taslakta. Öğrencin son paylaşılan özeti görüyor.",systemImage:"doc.badge.clock").font(.caption).foregroundStyle(.secondary)}
        recapSection("Birlikte öğrendiklerimiz",icon:"lightbulb"){
            Text(content.summary).font(.body).lineSpacing(4).textSelection(.enabled)
            if !content.takeaways.isEmpty{VStack(alignment:.leading,spacing:14){ForEach(Array(content.takeaways.enumerated()),id:\.offset){index,point in HStack(alignment:.top,spacing:12){Text(String(index+1)).font(.caption.weight(.semibold)).foregroundStyle(Theme.blue).frame(width:25,height:25).background(Theme.accentSurface,in:Circle());Text(point).font(.subheadline).fixedSize(horizontal:false,vertical:true)}}}.padding(.top,5)}
        }
        if !content.feedback.isEmpty{recapSection("Eğitmeninden sana",icon:"quote.bubble"){Text(content.feedback).font(.body).lineSpacing(4).textSelection(.enabled)}}
        if !content.tasks.isEmpty{
            VStack(alignment:.leading,spacing:16){
                HStack{Text("Sıradaki küçük adımlar").font(.headline);Spacer();Text("\(finished)/\(taskCount)").font(.subheadline.monospacedDigit().weight(.semibold)).foregroundStyle(Theme.blue).contentTransition(.numericText())}
                GeometryReader{geometry in ZStack(alignment:.leading){Capsule().fill(Theme.blue.opacity(0.10));Capsule().fill(Theme.blue).frame(width:geometry.size.width*CGFloat(finished)/CGFloat(max(1,taskCount)))}}.frame(height:5).accessibilityLabel("Çalışma ilerlemesi").accessibilityValue("\(finished) / \(taskCount)")
                ForEach(content.tasks){task in
                    Button{Task{await toggle(task)}}label:{HStack(alignment:.top,spacing:13){
                        ZStack{RoundedRectangle(cornerRadius:8).fill(task.done==true ? Theme.blue:Theme.canvas).frame(width:28,height:28);if task.done==true{Image(systemName:"checkmark").font(.system(size:12,weight:.bold)).foregroundStyle(.white)}else{RoundedRectangle(cornerRadius:8).strokeBorder(Color.primary.opacity(0.12),lineWidth:1).frame(width:28,height:28)}}
                        Text(task.title).font(.subheadline.weight(.medium)).foregroundStyle(task.done==true ? .secondary:.primary).strikethrough(task.done==true,color:.secondary.opacity(0.5)).fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,alignment:.leading)
                        if pendingTask==task.id{AppProgress().frame(width:18,height:18)}
                    }.padding(.vertical,9).contentShape(Rectangle())}
                    .buttonStyle(PressButtonStyle()).disabled(document.canEdit || pendingTask != nil)
                    .accessibilityLabel(task.title).accessibilityValue(task.done==true ? "Tamamlandı":"Yapılacak")
                    .accessibilityHint(document.canEdit ? "Öğrencinin çalışma durumu":"Tamamlandı durumunu değiştir")
                    .accessibilityIdentifier("recap.task.\(task.id)")
                }
                if finished==taskCount{HStack(spacing:10){PipImage(size:54,pose:.celebrate);Text("Küçük adımlar, kalıcı öğrenme.").font(.subheadline.weight(.semibold))}.transition(.opacity.combined(with:.scale(scale:0.97)))}
            }.padding(20).background(.background,in:RoundedRectangle(cornerRadius:24))
        }
        recapSection(document.canEdit ? "Öğrencinden bir not":"Takıldığın bir nokta var mı?",icon:"text.bubble"){
            if document.canEdit{Text(document.learnerNote.isEmpty ? "Öğrencin henüz bir not eklemedi.":document.learnerNote).foregroundStyle(document.learnerNote.isEmpty ? .secondary:.primary)}
            else{AppTextEditor(text:$note).frame(minHeight:110).accessibilityLabel("Eğitmenine notun").onChange(of:note){_,value in if value.count>2000{note=String(value.prefix(2000))}};Text("Bu notu yalnızca bu dersin eğitmeni görür.").font(.caption).foregroundStyle(.secondary);PrimaryButton(title:noteBusy ? "Paylaşılıyor…":"Notunu paylaş",icon:"arrow.up",isLoading:noteBusy){Task{await shareNote()}}.disabled(noteBusy || note==document.learnerNote).accessibilityIdentifier("recap.share-note")}
        }
        if let date=document.publishedAt{Label("Paylaşıldı · "+date.formatted(date:.abbreviated,time:.shortened),systemImage:"lock.shield").font(.caption).foregroundStyle(.secondary)}
        Text("Özel oturum notların ve kişisel değerlendirmen bu özete eklenmez.").font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("recap.end").layoutAuditID("last.recap")
    }
    private func empty(_ document:LessonRecap)->some View {
        VStack(spacing:18){PipImage(size:138,pose:document.canEdit ? .writing:.study);Text(document.canEdit ? "Ders bitti.\nÖğrendikleri yanında kalsın.":"Dersin özeti yolda.").font(.title2.weight(.bold)).multilineTextAlignment(.center);Text(document.canEdit ? "Öğrendiklerinizi, küçük çalışma adımlarını ve kişisel geri bildirimini tek bir yerde paylaş.":"Eğitmenin paylaştığında notlarınız ve sonraki adımların burada görünecek.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center);if document.canEdit && document.draft != nil{Label("Kaydedilmiş taslağın var",systemImage:"doc.text").font(.caption.weight(.medium)).foregroundStyle(Theme.blue)}}.padding(24).frame(maxWidth:.infinity).background(.background,in:RoundedRectangle(cornerRadius:24))
    }
    private var skeleton:some View{VStack(alignment:.leading,spacing:18){ForEach(0..<3){index in VStack(alignment:.leading,spacing:12){RoundedRectangle(cornerRadius:5).fill(Color.primary.opacity(0.07)).frame(width:145,height:15);ForEach(0..<(index==1 ? 2:4),id:\.self){line in RoundedRectangle(cornerRadius:5).fill(Color.primary.opacity(0.045)).frame(maxWidth:line==2 ? 210:.infinity).frame(height:12)}}.padding(22).frame(maxWidth:.infinity,alignment:.leading).background(.background,in:RoundedRectangle(cornerRadius:24))}}.accessibilityLabel("Ders özeti yükleniyor")}
    private func recapSection<Content:View>(_ title:String,icon:String,@ViewBuilder content:()->Content)->some View{VStack(alignment:.leading,spacing:15){Label(title,systemImage:icon).font(.headline);content()}.padding(20).frame(maxWidth:.infinity,alignment:.leading).background(.background,in:RoundedRectangle(cornerRadius:24))}
    @MainActor private func load() async {
        error=nil
        #if DEBUG
        if store.isScreenshotPreview{if GalleryFixture.page=="recap-loading"{return};if GalleryFixture.page=="recap-error"{error="Bağlantı kurulamadı. Tekrar deneyebilirsin.";loading=false;return};recap=RecapFixtures.document(id:id,tutor:session?.isTutor ?? false,empty:GalleryFixture.page=="recap-empty");note=recap?.learnerNote ?? "";loading=false;if GalleryFixture.page=="recap-editor"{editor=true};if GalleryFixture.page=="recap-success"{notice="Ders özeti öğrencinle paylaşıldı."};return}
        #endif
        if recap==nil,let cached:LessonRecap=await store.cachedResponse(endpoint){recap=cached;note=cached.learnerNote}
        defer{loading=false}
        do{let value:LessonRecap=try await store.socialRequest("GET",endpoint,fresh:true);guard !Task.isCancelled else{return};let unchanged=note==(recap?.learnerNote ?? "");recap=value;if unchanged{note=value.learnerNote}}
        catch is CancellationError{}catch{self.error=error.localizedDescription}
    }
    @MainActor private func toggle(_ task:RecapTask) async {
        guard pendingTask==nil,let original=recap,!original.canEdit else{return};pendingTask=task.id;error=nil
        withAnimation(motion){if let index=recap?.content?.tasks.firstIndex(where:{$0.id==task.id}){recap?.content?.tasks[index].done=task.done != true}}
        defer{pendingTask=nil}
        do{if store.isScreenshotPreview{try await Task.sleep(for:.milliseconds(100))}else{recap=try await store.socialRequest("PATCH",endpoint+"/tasks/"+task.id,body:APIClient.encoder.encode(DoneRequest(done:task.done != true)))};if finished==taskCount && taskCount>0{celebration+=1}}
        catch{withAnimation(motion){recap=original};self.error=error.localizedDescription}
    }
    @MainActor private func shareNote() async {
        guard !noteBusy else{return};noteBusy=true;error=nil;defer{noteBusy=false}
        do{struct Body:Encodable{var note:String};if store.isScreenshotPreview{recap?.learnerNote=note}else{recap=try await store.socialRequest("POST",endpoint+"/note",body:APIClient.encoder.encode(Body(note:note)))};withAnimation(motion){notice="Notun eğitmeninle paylaşıldı."};celebration+=1}catch{self.error=error.localizedDescription}
    }
}

struct RecapEditorView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    let id:UUID
    let onSave:(LessonRecap,Bool)->Void
    @State private var document:LessonRecap
    @State private var draft:RecapContent
    @State private var points:[RecapTask]
    @State private var saved:RecapContent
    @State private var busy=false
    @State private var error:String?
    @State private var notice:String?
    @State private var discard=false
    @State private var conflict=false
    @State private var reloadConfirmation=false
    init(id:UUID,initial:LessonRecap,onSave:@escaping(LessonRecap,Bool)->Void){self.id=id;self.onSave=onSave;_document=State(initialValue:initial);let content=initial.draft ?? initial.content ?? RecapContent(takeaways:[""]);_draft=State(initialValue:content);_saved=State(initialValue:content);_points=State(initialValue:content.takeaways.map{RecapTask(title:$0)})}
    private var assembled:RecapContent{var value=draft;value.takeaways=points.map(\.title);return value}
    private var changed:Bool{assembled != saved}
    private var canPublish:Bool{!draft.summary.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && points.contains{!$0.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}}
    var body:some View {
        ScrollView{VStack(alignment:.leading,spacing:24){
            HStack(alignment:.top,spacing:14){Image(systemName:"square.and.pencil").font(.title2).foregroundStyle(Theme.blue);VStack(alignment:.leading,spacing:6){Text("Öğrendikleri yanında kalsın.").font(.title2.weight(.bold));Text("Önce taslağını hazırla. Paylaştığında yalnızca bu dersin öğrencisi görecek.").font(.subheadline).foregroundStyle(.secondary)}}
            field("Dersin kısa özeti",limit:4000,text:$draft.summary,minHeight:140)
            VStack(alignment:.leading,spacing:12){Text("Öğrenme kazanımları").font(.headline);Text("Öğrencinin artık yapabildiği şeyler.").font(.caption).foregroundStyle(.secondary)
                ForEach($points){$point in HStack(alignment:.top){TextField("Örneğin: Denklemi yerine koyarak kontrol et.",text:$point.title,axis:.vertical).textFieldStyle(AppInputStyle()).onChange(of:point.title){_,value in if value.count>400{point.title=String(value.prefix(400))}};Button{points.removeAll{$0.id==point.id}}label:{Image(systemName:"minus.circle").frame(width:44,height:44)}.accessibilityLabel("Kazanımı kaldır")}}
                if points.count<8{Button("Kazanım ekle",systemImage:"plus"){points.append(RecapTask())}.frame(minHeight:44)}
            }
            field("Kişisel geri bildirimin",limit:2000,text:$draft.feedback,minHeight:105)
            VStack(alignment:.leading,spacing:12){Text("Sıradaki küçük adımlar").font(.headline);Text("Kısa ve yapılabilir çalışma hedefleri. Öğrencin tamamladıklarını işaretleyebilir.").font(.caption).foregroundStyle(.secondary)
                ForEach($draft.tasks){$task in HStack(alignment:.top){TextField("Örneğin: 5 soru çöz ve son adımı kontrol et.",text:$task.title,axis:.vertical).textFieldStyle(AppInputStyle()).onChange(of:task.title){_,value in if value.count>300{task.title=String(value.prefix(300))}};Button{draft.tasks.removeAll{$0.id==task.id}}label:{Image(systemName:"minus.circle").frame(width:44,height:44)}.accessibilityLabel("Çalışma adımını kaldır")}}
                if draft.tasks.count<8{Button("Çalışma adımı ekle",systemImage:"plus"){draft.tasks.append(RecapTask())}.frame(minHeight:44)}
            }
            if let notice{Label(notice,systemImage:"checkmark.circle.fill").font(.subheadline).foregroundStyle(Theme.blue)}
            if let error{StatePanel(kind:.error,title:"Kaydedilemedi",message:error);if conflict{Button("Güncel sürümü aç"){reloadConfirmation=true}.font(.subheadline.weight(.semibold)).frame(minHeight:44).disabled(busy)}}
            Text("Özel notların paylaşılmaz. Bu özete yalnızca öğrencinle paylaşmak istediğin bilgileri ekle.").font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("recap.editor.end").layoutAuditID("last.recap-editor")
        }.padding(22)}.disabled(busy).background(Theme.soft)
        .navigationTitle("Ders özetini hazırla").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge:.bottom){BottomActionBar{
            PrimaryButton(title:busy ? "Kaydediliyor…":document.isPublished ? "Değişiklikleri paylaş":"Öğrencinle paylaş",icon:"paperplane",isLoading:busy){Task{await save(publish:true)}}.disabled(!canPublish || busy).accessibilityIdentifier("recap.publish").layoutAuditID("action.recap-editor")
            Button("Taslağı kaydet"){Task{await save(publish:false)}}.font(.subheadline.weight(.semibold)).frame(maxWidth:.infinity,minHeight:44).disabled(busy || !changed).accessibilityIdentifier("recap.save-draft")
        }}
        .toolbar{ToolbarItem(placement:.topBarLeading){Button("Kapat"){if changed{discard=true}else{dismiss()}}.disabled(busy)}}
        #if DEBUG
        .modifier(LayoutAuditProbe())
        #endif
        .interactiveDismissDisabled(changed || busy)
        .alert("Değişikliklerin kaydedilmedi",isPresented:$discard){Button("Düzenlemeye devam et",role:.cancel){};Button("Kaydetmeden kapat",role:.destructive){dismiss()}}message:{Text("Kaydedilmiş taslağın korunur; son değişikliklerin kaldırılır.")}
        .alert("Güncel sürüm açılsın mı?",isPresented:$reloadConfirmation){Button("Düzenlemeye devam et",role:.cancel){};Button("Güncel sürümü aç",role:.destructive){Task{await loadLatest()}}}message:{Text("Bu ekrandaki son değişikliklerin yerine sunucudaki güncel taslak açılır. Sunucudaki hiçbir içerik silinmez.")}
    }
    @MainActor private func loadLatest() async {
        guard !busy else{return};busy=true;defer{busy=false}
        do{let value:LessonRecap=try await store.socialRequest("GET","/bookings/\(id.uuidString)/recap",fresh:true);document=value;draft=value.draft ?? value.content ?? RecapContent();points=draft.takeaways.map{RecapTask(title:$0)};saved=draft;conflict=false;error=nil;notice="Güncel sürüm açıldı."}catch{self.error=error.localizedDescription}
    }
    private func field(_ label:String,limit:Int,text:Binding<String>,minHeight:CGFloat)->some View{VStack(alignment:.leading,spacing:10){HStack{Text(label).font(.headline);Spacer();Text("\(text.wrappedValue.count)/\(limit)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)};AppTextEditor(text:text).frame(minHeight:minHeight).padding(12).background(Theme.canvas,in:RoundedRectangle(cornerRadius:18)).accessibilityLabel(label).onChange(of:text.wrappedValue){_,value in if value.count>limit{text.wrappedValue=String(value.prefix(limit))}}}}
    @MainActor private func save(publish:Bool) async {
        guard !busy else{return};busy=true;error=nil;notice=nil;defer{busy=false}
        var clean=assembled;clean.takeaways=clean.takeaways.map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}.filter{!$0.isEmpty};clean.tasks=clean.tasks.filter{!$0.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}
        do{
            struct Body:Encodable{var draft:RecapContent;var revision:Int;var publish:Bool}
            let value:LessonRecap
            if store.isScreenshotPreview{var fixture=document;fixture.revision+=1;fixture.draft=clean;if publish{fixture.content=clean;fixture.isPublished=true;fixture.publishedRevision=fixture.revision;fixture.publishedAt=Date()};value=fixture}
            else{value=try await store.socialRequest("PUT","/bookings/\(id.uuidString)/recap",body:APIClient.encoder.encode(Body(draft:clean,revision:document.revision,publish:publish)))}
            document=value;draft=value.draft ?? clean;points=draft.takeaways.map{RecapTask(title:$0)};saved=draft;notice="Taslağın kaydedildi.";onSave(value,publish);if publish{dismiss()}
        }catch{self.error=error.localizedDescription;conflict=(error as? APIError)?.statusCode==409}
    }
}

enum RecapFixtures {
    static func document(id:UUID,tutor:Bool=false,empty:Bool=false)->LessonRecap {
        let content=RecapContent(summary:"Bileşke fonksiyonlarda işlemlerin sırasını birlikte keşfettik. Önce içteki fonksiyonu hesaplayıp çıktısını diğer fonksiyona girdi olarak veriyoruz.",feedback:"Çözüm adımlarını kendi cümlelerinle açıklaman çok iyiydi. Sonucu yerine koyarak kontrol etmeye devam et.",takeaways:["İçteki fonksiyondan başlayarak adımları doğru sırayla uygula.","f(g(x)) ile g(f(x)) ifadelerinin her zaman eşit olmadığını bir örnekle göster."],tasks:[RecapTask(id:"7E4D6678-B8C8-4F6F-900A-70708FBFFAB1",title:"Notlarındaki 5 örneği çöz.",done:true),RecapTask(id:"7E4D6678-B8C8-4F6F-900A-70708FBFFAB2",title:"En zor gelen sorunun son adımını eğitmeninle paylaş.",done:false)])
        return LessonRecap(bookingID:id.uuidString,canEdit:tutor,isPublished:!empty,revision:empty ? 0:1,publishedRevision:empty ? 0:1,updatedAt:Date(),publishedAt:empty ? nil:Date(),draft:tutor && !empty ? content:nil,content:empty ? nil:content,learnerNote:"")
    }
}
