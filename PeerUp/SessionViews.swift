import SwiftUI

struct SessionsView:View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isRootTabActive)private var tabActive
    @Environment(AppStore.self)private var store
    @State private var segment="Yaklaşan"
    init(initialSegment:String="Yaklaşan"){_segment=State(initialValue:initialSegment)}
    var filtered:[StudySession]{store.data.sessions.filter{s in switch segment{case "Davetler":return [.pending,.incoming].contains(s.status);case "Geçmiş":return [.completed,.cancelled,.declined].contains(s.status);default:return s.status == .scheduled}}.sorted{$0.date<$1.date}}
    var body:some View {
        ScrollView{
            VStack(alignment:.leading,spacing:20){
                Text("Birlikte öğrenmek için\nayırdığın zaman.").font(.title2.weight(.semibold))
                AppChoiceField("Oturum türü",selection:$segment,options:["Yaklaşan","Davetler","Geçmiş"],segments:true)
                ForEach(filtered){s in NavigationLink(value:Route.session(s.id)){OutlinePanel{VStack(alignment:.leading,spacing:13){StatusBadge(status:s.status);Text(s.topic).font(.title3.weight(.semibold));Text("\(s.peerName) · \(s.subject)").font(.subheadline);Text(s.date.formatted(date:.abbreviated,time:.shortened)).font(.subheadline).foregroundStyle(.secondary);Label("\(s.duration) dakika · \(s.format)",systemImage:"clock").font(.caption).foregroundStyle(.secondary)}}}.buttonStyle(.plain)}
                if filtered.isEmpty{StatePanel(kind:.empty,title:"Burada henüz oturum yok.",message:"Uygun bir eğitmenle öğrenme oturumu planla.",artwork:.calendar)}
                NavigationLink("Yeni oturum planla",value:Route.matches).frame(maxWidth:.infinity).padding(17).background(Color(uiColor:.secondarySystemBackground),in:Capsule())
            }.padding(21)
        }.navigationTitle("Oturumların").navigationBarTitleDisplayMode(.inline).peerRefreshable{await store.refresh()}
            .task(id:"\(scenePhase)-\(tabActive)"){guard scenePhase == .active && tabActive else{return};while !Task.isCancelled{await store.refresh();do{try await Task.sleep(for:.seconds(20))}catch{break}}}
    }
}
struct StatusBadge:View {
    let status:SessionStatus
    var body:some View{Text(status.rawValue).font(.caption.weight(.medium)).padding(.horizontal,11).padding(.vertical,7).foregroundStyle(status == .scheduled || status == .completed ? Theme.purple:Color.secondary).background(Color.secondary.opacity(0.1),in:Capsule())}
}
struct SessionDetailView:View {
    @Environment(AppStore.self)private var store
    let id:UUID
    @State private var notes=""
    @State private var saved=false
    @State private var cancel=false
    @State private var report=false
    var body:some View{
        ScrollView{
            if let s=store.session(id){
                VStack(alignment:.leading,spacing:18){
                    OutlinePanel{VStack(alignment:.leading,spacing:14){StatusBadge(status:s.status);Text(s.topic).font(.title2.weight(.semibold));HStack{Avatar(emoji:String(s.peerName.prefix(1)));Text("\(s.peerName) ile · \(s.subject)")};Text(s.date.formatted(date:.complete,time:.shortened)).foregroundStyle(.secondary)}}
                    OutlinePanel{HStack{Label("\(s.duration) dakika",systemImage:"clock");Spacer();Label(s.format,systemImage:s.format=="Okulda" ? "building.2":"video")}.font(.subheadline).foregroundStyle(.secondary)}
                    if s.status == .incoming{
                        Text("Yeni bir rezervasyon isteği.").font(.headline)
                        Text("Öğrencinin seçtiği zaman sana uygunsa kabul et. Onay sırasında sunucu takvimindeki çakışmaları tekrar kontrol eder.").foregroundStyle(.secondary)
                        PrimaryButton(title:store.isBusy ? "İşleniyor…":"Rezervasyonu kabul et"){Task{_=await store.sessionAction(id,"accept")}}.disabled(store.isBusy)
                        Button("İsteği reddet",role:.destructive){Task{_=await store.sessionAction(id,"decline")}}.frame(minHeight:44).disabled(store.isBusy)
                    }else if s.status == .pending{
                        Text("Eğitmenin yanıtı bekleniyor.").font(.headline)
                        Text("İstek eğitmenin Davetler bölümünde görünür. Kabul edildiğinde oturum planına eklenir.").foregroundStyle(.secondary)
                    }else if s.status == .scheduled{
                        NavigationLink(value:Route.prepare(id)){Label("Oturuma hazırlan",systemImage:"checklist").font(.headline).padding(18).frame(maxWidth:.infinity).background(Theme.blue.opacity(0.4),in:RoundedRectangle(cornerRadius:22))}
                        Text("Birlikte çalışma planı").font(.title3).padding(.top,10)
                        LessonRow(icon:"book",title:"Hedefinizi paylaşın",subtitle:"Neyi anlamak istiyorsunuz?",minutes:5)
                        LessonRow(icon:"arrow.triangle.branch",title:"Bir örneği birlikte çözün",subtitle:"Adım adım düşünün",minutes:max(5,s.duration-15))
                        LessonRow(icon:"lightbulb",title:"Birbirinize anlatın",subtitle:"Kendi kelimelerinizle",minutes:5)
                        LessonRow(icon:"checkmark",title:"Sonraki adımı belirleyin",subtitle:"Yeni bir küçük hedef",minutes:5)
                        Text("Özel oturum notun").font(.headline)
                        AppTextEditor(text:$notes).frame(minHeight:100).padding(10).scrollContentBackground(.hidden).background(Color(uiColor:.secondarySystemBackground),in:RoundedRectangle(cornerRadius:18)).accessibilityLabel("Özel oturum notun")
                        HStack{Text("Yalnızca sana görünür.").font(.caption).foregroundStyle(.secondary);Spacer();Button(saved ? "Kaydedildi":"Kaydet"){Task{saved=await store.saveNotes(id,notes)}}.disabled(store.isBusy)}
                        if s.date<=Date(){NavigationLink("Oturumu tamamla",value:Route.reflection(id)).frame(maxWidth:.infinity).padding(17).foregroundStyle(Color(uiColor:.systemBackground)).background(Color.primary,in:Capsule())}
                        else{Text("Oturum başladıktan sonra değerlendirme yapabilirsin.").font(.caption).foregroundStyle(.secondary)}
                    }else if s.status == .completed{
                        Label("Oturum tamamlandı",systemImage:"checkmark.circle.fill").font(.headline)
                        NavigationLink(value:Route.recap(id)){RecapEntryCard(isTutor:s.isTutor)}.buttonStyle(PressButtonStyle()).accessibilityIdentifier("session.recap")
                        if !s.reflection.isEmpty{OutlinePanel{Text(s.reflection)}}
                        if !s.feedback.isEmpty{Text(s.feedback).foregroundStyle(.secondary)}
                        NavigationLink("Özel değerlendirmemi düzenle",value:Route.reflection(id)).frame(minHeight:44)
                        if !s.isTutor{NavigationLink{RateSessionView(session:s)}label:{Label("Eğitmeni değerlendir",systemImage:"star.fill")}}
                    }
                    if [.scheduled,.pending,.incoming,.completed].contains(s.status){NavigationLink("\(s.peerName) ile mesajlaş",value:Route.messages(id)).frame(maxWidth:.infinity).padding(16).background(Color(uiColor:.secondarySystemBackground),in:Capsule())}
                    Text(s.format=="Okulda" ? "Okul buluşmalarını onaylı çalışma alanlarında yapın.":"Görüşme bağlantısını oturum mesajlarında paylaşabilirsiniz. Yerleşik video görüşme henüz yok.").font(.caption).foregroundStyle(.secondary)
                }.padding(21)
            }else{EmptyState(icon:"calendar",title:"Oturum bulunamadı.",subtitle:"Oturum listesine geri dön.")}
        }.navigationTitle("Oturum").navigationBarTitleDisplayMode(.inline)
            .onAppear{notes=store.session(id)?.notes ?? ""}.peerRefreshable{await store.refresh()}
            .toolbar{ToolbarItem(placement:.topBarTrailing){Menu{Button("Sorun bildir",systemImage:"flag"){report=true};if let s=store.session(id),[.scheduled,.pending,.incoming].contains(s.status){Button("Rezervasyonu iptal et",systemImage:"xmark.circle",role:.destructive){cancel=true}}}label:{Image(systemName:"ellipsis")}.accessibilityLabel("Oturum işlemleri")}}
            .alert("Rezervasyon iptal edilsin mi?",isPresented:$cancel){Button("Vazgeç",role:.cancel){};Button("İptal et",role:.destructive){Task{_=await store.sessionAction(id,"cancel")}}}message:{Text("Oturum iki katılımcının takviminden kaldırılır.")}
            .sheet(isPresented:$report){ReportView(peerName:store.session(id)?.peerName ?? "",peerID:store.session(id)?.peerID ?? "")}
    }
}
struct RecapEntryCard:View {
    var isTutor=false
    var body:some View{HStack(alignment:.center,spacing:14){Image(systemName:"text.book.closed.fill").font(.system(size:21,weight:.medium)).foregroundStyle(Theme.blue).frame(width:48,height:48).background(.background,in:RoundedRectangle(cornerRadius:15));VStack(alignment:.leading,spacing:5){Text(isTutor ? "Dersin özetini paylaş":"Dersin yanında kalsın.").font(.headline);Text(isTutor ? "Kazanımlar, geri bildirim ve sonraki adımlar.":"Notların, kazanımların ve küçük çalışma adımların.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)};Spacer(minLength:0);Image(systemName:"chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.blue)}.padding(18).frame(maxWidth:.infinity,alignment:.leading).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:23)).contentShape(RoundedRectangle(cornerRadius:23))}
}
struct MessagesView:View{
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isRootTabActive)private var tabActive
    @Environment(AppStore.self)private var store
    let id:UUID
    @State private var message=""
    @State private var report=false
    var body:some View{
        VStack(spacing:0){
            ScrollViewReader{proxy in ScrollView{LazyVStack(alignment:.leading,spacing:15){Text("Yalnızca bu oturumun katılımcıları görebilir. Özel kişisel bilgi paylaşma.").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth:.infinity).padding(14);if let s=store.session(id){if s.messages.isEmpty{StatePanel(kind:.empty,title:"İlk merhabayı sen söyle.",message:"Konuyu ve çalışma hedefini paylaşarak başlayabilirsin.",artwork:.friends)};ForEach(s.messages){m in VStack(alignment:m.isMine ? .trailing:.leading,spacing:5){Text(m.text).padding(15).foregroundStyle(m.isMine ? Color.black.opacity(0.85):Color.primary).background(m.isMine ? Theme.sage:Color(uiColor:.secondarySystemBackground),in:RoundedRectangle(cornerRadius:18));Text(m.senderName+" · "+m.date.formatted(date:.omitted,time:.shortened)).font(.caption2).foregroundStyle(.secondary)}.frame(maxWidth:.infinity,alignment:m.isMine ? .trailing:.leading).id(m.id)}}}.padding(20)}.onChange(of:store.session(id)?.messages.count ?? 0){_,_ in if let last=store.session(id)?.messages.last{proxy.scrollTo(last.id,anchor:.bottom)}}}
            HStack{TextField("Bir mesaj yaz…",text:$message,axis:.vertical).lineLimit(1...4).padding(13).background(Color(uiColor:.secondarySystemBackground),in:Capsule());Button{let text=message.trimmingCharacters(in:.whitespacesAndNewlines);guard !text.isEmpty else{return};Task{if await store.sendMessage(id,text){message=""}}}label:{Image(systemName:"arrow.up").frame(width:44,height:44).foregroundStyle(.white).background(Theme.purple,in:Circle())}.disabled(store.isBusy || message.isEmpty).accessibilityLabel("Mesaj gönder")}.padding(20)
        }.navigationTitle(store.session(id)?.peerName ?? "Mesajlar").navigationBarTitleDisplayMode(.inline)
            .task(id:"\(scenePhase)-\(tabActive)"){guard scenePhase == .active && tabActive else{return};while !Task.isCancelled{await store.refresh();do{try await Task.sleep(for:.seconds(5))}catch{break}}}
            .toolbar{ToolbarItem(placement:.topBarTrailing){Button{report=true}label:{Image(systemName:"flag")}.accessibilityLabel("Sorun bildir")}}
            .sheet(isPresented:$report){ReportView(peerName:store.session(id)?.peerName ?? "",peerID:store.session(id)?.peerID ?? "")}
    }
}
struct ReflectionView:View{
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    let id:UUID
    @State private var reflection=""
    @State private var feedback="Faydalıydı"
    @State private var complete=false
    var body:some View{
        ScrollView{LazyVStack(alignment:.leading,spacing:22){if complete{EmptyState(icon:"checkmark.circle",title:"Bir adım daha ilerledin.",subtitle:"Birlikte öğrenmek için ayırdığın zaman değerli.");OutlinePanel{Text("Bu hafta \(store.weeklyCompleted) / \(store.data.weeklyGoal) oturum").font(.title3.weight(.semibold))};PrimaryButton(title:"Oturuma dön"){dismiss()}}else{Text("Bugün ne öğrendin?").font(.largeTitle.weight(.semibold));Text("Kısa bir düşünce, bir sonraki adımı netleştirir.").foregroundStyle(.secondary);Text("Artık daha iyi anladığım şey…").font(.headline);AppTextEditor(text:$reflection).frame(minHeight:150).padding(10).scrollContentBackground(.hidden).background(Color(uiColor:.secondarySystemBackground),in:RoundedRectangle(cornerRadius:18)).accessibilityLabel("Özel yansıman");AppChoiceField("Oturum nasıldı?",selection:$feedback,options:["Faydalıydı","Biraz daha çalışmalıyım","Destek istiyorum"]);Text("Bu değerlendirme özel. Herkese açık puan oluşturmaz.").font(.caption).foregroundStyle(.secondary);PrimaryButton(title:store.isBusy ? "Kaydediliyor…":"Tamamla ve kaydet"){Task{complete=await store.complete(id,reflection:reflection,feedback:feedback)}}.disabled(store.isBusy)}}.padding(22)}.navigationTitle("Değerlendirme").navigationBarTitleDisplayMode(.inline).onAppear{reflection=store.session(id)?.reflection ?? ""}
    }
}
struct NotificationSheet:View{
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    var navigate:(Route)->Void
    var body:some View{NavigationStack{AppList{ForEach(store.data.sessions.filter{$0.status == .incoming}){s in Button{navigate(.session(s.id))}label:{Label("\(s.peerName)’den rezervasyon isteği\n\(s.subject)",systemImage:"calendar")}};if !store.data.sessions.contains(where:{$0.status == .incoming}){Text("Yeni rezervasyon isteğin yok.").foregroundStyle(.secondary)}}.navigationTitle("Bildirimler").toolbar{ToolbarItem(placement:.confirmationAction){Button("Bitti"){dismiss()}}}.task{await store.refresh()}}.presentationDetents([.medium,.large])}
}
