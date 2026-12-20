import SwiftUI

struct HomeView:View {
    @Environment(AppStore.self) private var store
    @Binding var path:[Route]
    @State private var notifications=false
    @State private var goal=false
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:24){
                HStack(spacing:12){MemberPhoto(id:store.social.mine?.profile.avatarID,name:store.data.profile.name,size:48);VStack(alignment:.leading,spacing:4){Text("Merhaba, \(store.data.profile.name)").font(.headline);Text("Bugün bir adım daha.").font(.caption).foregroundStyle(.secondary)};Spacer();Button{notifications=true}label:{Image(systemName:"bell").font(.system(size:19,weight:.medium)).frame(width:44,height:44).background(.white,in:Circle()).overlay(Circle().stroke(.black.opacity(0.08),lineWidth:1))}.accessibilityLabel("Bildirimler")}
                if store.isOffline{Label("Bağlantı kesildi. Yenilemek için aşağı çek.",systemImage:"wifi.slash").font(.caption).foregroundStyle(.secondary)}
                progressSummary
                VStack(alignment:.leading,spacing:14){sectionTitle("Bugün ne yapmak istersin?");HStack(spacing:10){actionCard("Destek al",subtitle:"Eğitmenini bul",icon:"person.2.fill",color:Theme.blue){path.append(.finder)};actionCard("Birlikte çalış",subtitle:"Planını oluştur",icon:"book.closed.fill",color:Theme.amber){path.append(.buddy)};actionCard("Paylaş",subtitle:"Eğitmen ol",icon:"lightbulb.fill",color:Theme.sage){path.append(.tutorProgram)}}}
                roadmap
                VStack(alignment:.leading,spacing:14){HStack{sectionTitle("Oturumlarına bir bakış");Spacer();Button("Tümü"){path.append(.sessions)}.font(.caption.weight(.semibold))};LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:10){metric("Planlandı",value:store.data.sessions.filter{$0.status == .scheduled}.count,icon:"calendar",color:Theme.amber);metric("Yanıt bekliyor",value:store.data.sessions.filter{$0.status == .pending}.count,icon:"clock",color:Theme.blue.opacity(0.65));metric("Tamamlandı",value:store.data.sessions.filter{$0.status == .completed}.count,icon:"checkmark.circle",color:Theme.sage);metric("Gelen istek",value:store.data.sessions.filter{$0.status == .incoming}.count,icon:"tray",color:.white)}}
                nextSession
                NavigationLink(value:Route.community){HStack{PipIllustration(size:65,pose:.heart);VStack(alignment:.leading,spacing:6){Text("Merak bulaşıcıdır.").font(.headline);Text("Topluluğunu keşfet.").font(.caption)};Spacer();Image(systemName:"arrow.up.right")}.padding(16).background(.white,in:RoundedRectangle(cornerRadius:26))}.buttonStyle(PressButtonStyle())
                DemoNote()
            }.padding(.horizontal,20).padding(.top,12).padding(.bottom,16)
        }.background(Theme.canvas).toolbar(.hidden,for:.navigationBar).peerRefreshable{await store.refresh()}.task{await store.refreshIfNeeded()}
            .sheet(isPresented:$notifications){NotificationSheet{route in notifications=false;path.append(route)}}.sheet(isPresented:$goal){GoalSheet()}
    }
    private var progressSummary:some View {
        let progress=min(1,Double(store.weeklyCompleted)/Double(max(1,store.data.weeklyGoal)))
        return Button{goal=true}label:{HStack(spacing:20){VStack(alignment:.leading,spacing:9){Label("BU HAFTA",systemImage:"sparkle").font(.caption2.weight(.semibold)).tracking(1).foregroundStyle(.secondary);Text("Küçük adımlar.\nBüyük bir yol.").font(.title2.weight(.semibold));Text("\(store.weeklyCompleted) / \(store.data.weeklyGoal) oturum tamamlandı").font(.subheadline).foregroundStyle(.secondary)};Spacer(minLength:0);ZStack{Circle().stroke(Theme.blue.opacity(0.23),lineWidth:7);Circle().trim(from:0,to:progress).stroke(Theme.black,style:StrokeStyle(lineWidth:7,lineCap:.round)).rotationEffect(.degrees(-90));VStack(spacing:4){Text("\(Int(progress*100))%").font(.title3.weight(.semibold)).monospacedDigit();Text("hedefin").font(.caption2).foregroundStyle(.secondary)}}.frame(width:84,height:84).accessibilityLabel("Haftalık hedef yüzde \(Int(progress*100))")}.padding(22).background(.white,in:RoundedRectangle(cornerRadius:28)).overlay(RoundedRectangle(cornerRadius:28).stroke(.black.opacity(0.035),lineWidth:1))}.buttonStyle(PressButtonStyle()).accessibilityHint("Haftalık hedefini düzenle")
    }
    private func sectionTitle(_ title:String)->some View{Text(title).font(.subheadline.weight(.bold))}
    private func actionCard(_ title:String,subtitle:String,icon:String,color:Color,action:@escaping()->Void)->some View {
        Button(action:action){VStack(alignment:.leading,spacing:14){Image(systemName:icon).font(.system(size:24,weight:.medium)).frame(height:30);VStack(alignment:.leading,spacing:5){Text(title).font(.caption.weight(.bold));Text(subtitle).font(.caption2).foregroundStyle(Theme.black.opacity(0.65)).fixedSize(horizontal:false,vertical:true)}}.frame(maxWidth:.infinity,alignment:.leading).padding(14).frame(minHeight:132,alignment:.topLeading).background(color,in:RoundedRectangle(cornerRadius:24)).foregroundStyle(Theme.black)}.buttonStyle(PressButtonStyle())
    }
    private var roadmap:some View {
        VStack(alignment:.leading,spacing:17){HStack{sectionTitle("Öğrenme yolun");Spacer();Button(store.data.plan == nil ? "Oluştur":"Devam et"){path.append(store.data.plan == nil ? .buddy:.plan)}.font(.caption.weight(.semibold))}
            if let plan=store.data.plan {
                VStack(alignment:.leading,spacing:19){HStack{VStack(alignment:.leading,spacing:6){Text(plan.subject.uppercased()).font(.system(size:9,weight:.bold)).tracking(1);Text(plan.topic).font(.title3.weight(.bold))};Spacer();Text("\(plan.duration) dk").font(.caption).padding(9).background(.white.opacity(0.65),in:Capsule())}
                    ForEach(Array(plan.steps.enumerated()),id:\.element.id){index,step in Button{path.append(.plan)}label:{HStack(spacing:12){Image(systemName:step.done ? "checkmark":"book.closed").font(.caption.weight(.bold)).frame(width:32,height:32).background(step.done ? Theme.black:.white,in:Circle()).foregroundStyle(step.done ? .white:Theme.black);Text(step.title).font(.subheadline.weight(.medium));Spacer();Text("\(step.minutes) dk").font(.caption).foregroundStyle(.secondary)}.padding(10).background(.white.opacity(step.done ? 0.35:0.7),in:Capsule())}.buttonStyle(PressButtonStyle())}
                }.padding(20).background(Theme.blue.opacity(0.5),in:RoundedRectangle(cornerRadius:28))
            } else {Button{path.append(.buddy)}label:{HStack(spacing:16){Image(systemName:"flag.checkered").font(.title2).frame(width:48,height:48).background(.white,in:Circle());VStack(alignment:.leading,spacing:5){Text("Bir konu. Küçük bir hedef.").font(.headline);Text("İlk çalışma planını oluştur.").font(.caption).foregroundStyle(.secondary)};Spacer();Image(systemName:"arrow.up.right")}.padding(20).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:28))}.buttonStyle(PressButtonStyle())}
        }
    }
    private func metric(_ title:String,value:Int,icon:String,color:Color)->some View {
        Button{path.append(.sessions)}label:{VStack(alignment:.leading,spacing:13){Image(systemName:icon).font(.body).frame(width:30,height:30).background(.black.opacity(0.04),in:Circle());HStack(alignment:.bottom){Text(title).font(.caption.weight(.medium));Spacer();Text("\(value)").font(.title2.weight(.medium)).monospacedDigit()}}.padding(17).background(color,in:RoundedRectangle(cornerRadius:25)).foregroundStyle(Theme.black)}.buttonStyle(PressButtonStyle())
    }
    private var nextSession:some View {
        VStack(alignment:.leading,spacing:14){sectionTitle("Sıradaki buluşma")
            if let next=store.nextSession {Button{path.append(.session(next.id))}label:{HStack(spacing:14){Image(systemName:"calendar").font(.title2).frame(width:45,height:45).background(.white.opacity(0.15),in:Circle());VStack(alignment:.leading,spacing:7){Text(next.topic).font(.headline);Text("\(next.peerName) · \(next.date.formatted(date:.abbreviated,time:.shortened))").font(.caption).foregroundStyle(.white.opacity(0.75))};Spacer();Image(systemName:"arrow.up.right")}.padding(20).foregroundStyle(.white).background(Theme.black,in:RoundedRectangle(cornerRadius:28))}.buttonStyle(PressButtonStyle())}
            else {Button{path.append(.matches)}label:{HStack{VStack(alignment:.leading,spacing:7){Text("Takviminde yeni bir yer aç.").font(.headline);Text("Uygun bir eğitmenle ilk oturumunu planla.").font(.caption).foregroundStyle(.secondary)};Spacer();Image(systemName:"arrow.right").frame(width:38,height:38).background(Theme.blue.opacity(0.4),in:Circle())}.padding(20).background(.white,in:RoundedRectangle(cornerRadius:28))}.buttonStyle(PressButtonStyle())}
        }
    }
}
struct MenuEntry{let title:String;let icon:String;let route:Route}
struct SearchControl:View {
    @Binding var text:String
    var activeFilters=0
    var filters:()->Void
    var body:some View {
        HStack(spacing:12){
            AppSearchField(placeholder:"Ders, konu veya isim ara",text:$text)
            Button(action:filters){
                Image(systemName:activeFilters>0 ? "line.3.horizontal.decrease.circle.fill":"slider.horizontal.3")
                    .font(.system(size:20,weight:.medium))
                    .foregroundStyle(activeFilters>0 ? Theme.blue:Color.primary)
                    .frame(width:52,height:52)
                    .background(.white,in:RoundedRectangle(cornerRadius:16))
                    .overlay(alignment:.topTrailing){
                        if activeFilters>0{
                            Text("\(activeFilters)").font(.system(size:10,weight:.semibold))
                                .foregroundStyle(.white).padding(4).background(Theme.blue,in:Circle()).offset(x:3,y:-3)
                        }
                    }
            }.buttonStyle(PressButtonStyle()).accessibilityLabel(activeFilters>0 ? "Filtreler, \(activeFilters) etkin":"Filtreler")

        }
    }
}

struct MatchesView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.peerReduceMotion)private var reduceMotion
    @State private var search=""
    @State private var preferences:DiscoveryPreferences
    @State private var filters=false
    @State private var sortByMatch=true
    init(preferences:DiscoveryPreferences=DiscoveryPreferences()){_preferences=State(initialValue:preferences)}
    private var quickSubjects:[String]{var values=["Tümü"]+Array(allSubjects.prefix(4))+["İngilizce"];if !values.contains(preferences.subject){values.insert(preferences.subject,at:1)};return values}
    private var activeFilters:Int{[preferences.subject,preferences.day,preferences.format].filter{$0 != "Tümü"}.count}
    var filtered:[Peer]{
        let peers=store.tutors.filter{TutorRanking.matches($0,search:search,preferences:preferences)}
        // Compute each match score once, rather than for both sides of every comparison.
        return peers.map{(peer:$0,score:sortByMatch ? TutorRanking.score($0,profile:store.data.profile,preferences:preferences):0)}
            .sorted{if $0.score != $1.score{return $0.score>$1.score};return $0.peer.name.localizedStandardCompare($1.peer.name) == .orderedAscending}.map(\.peer)
    }
    var body:some View {
        let matches=filtered
        ScrollView{LazyVStack(alignment:.leading,spacing:19){
            HStack(alignment:.top){VStack(alignment:.leading,spacing:8){Text("Eğitmenini bul").font(.largeTitle.weight(.bold)).tracking(-0.6);Text("Bir konu, doğru öğrenme arkadaşı.").font(.subheadline).foregroundStyle(.secondary)};Spacer();NavigationLink(value:Route.savedTutors){Image(systemName:"bookmark").font(.system(size:20)).frame(width:44,height:44).foregroundStyle(.primary).background(.white,in:Circle())}.accessibilityLabel("Kaydedilen eğitmenler")}
            SearchControl(text:$search,activeFilters:activeFilters){filters=true}
            SubjectChips(values:quickSubjects,selection:$preferences.subject)
            if store.isLoadingTutors && store.tutors.isEmpty {DiscoveryLoadingView()}
            else if let error=store.tutorError {StatePanel(kind:.error,title:"Bağlantıyı yeniden deneyelim.",message:error,actionTitle:"Tekrar dene"){Task{await store.loadTutors(force:true)}}}
            else if matches.isEmpty {StatePanel(kind:.empty,title:store.tutors.isEmpty ? "İlk eğitmenler yolda.":"Biraz daha geniş bakalım.",message:store.tutors.isEmpty ? "Öğretim kontrolünden geçen eğitmenler burada görünecek. Sen de bildiğin bir konuyu paylaşabilirsin.":"Bu tercihlere uyan bir profil bulunamadı. Gün veya ders filtresini genişlet.",artwork:store.tutors.isEmpty ? .friends:.search,actionTitle:store.tutors.isEmpty ? nil:"Filtreleri temizle",action:{search="";preferences=DiscoveryPreferences()});if store.tutors.isEmpty{NavigationLink("Eğitmen olmak istiyorum",value:Route.tutorApply).font(.headline).frame(minHeight:44)}}
            else {HStack{Text("\(matches.count) eğitmen").font(.caption.weight(.semibold));Spacer();Menu{Button("Sana uygun"){sortByMatch=true};Button("Ada göre"){sortByMatch=false}}label:{Label(sortByMatch ? "Önerilen":"Ada göre",systemImage:"arrow.up.arrow.down").font(.caption)}}
                ForEach(Array(matches.enumerated()),id:\.element.id){index,peer in TutorCard(peer:peer,featured:index==0 && sortByMatch)}
            }
            NavigationLink(value:Route.finder){Label("Seçmeme yardımcı ol",systemImage:"questionmark.circle").font(.subheadline.weight(.medium)).frame(minHeight:44)}
            NavigationLink("Eşleşme ve rezervasyon nasıl çalışır?",value:Route.howItWorks).font(.caption).frame(minHeight:44).layoutAuditID("last.tutors")
        }.padding(20)}.background(Theme.canvas).navigationTitle("Eğitmenler").navigationBarTitleDisplayMode(.inline)
            .animation(reduceMotion ? nil:.easeOut(duration:0.2),value:preferences)
            .sensoryFeedback(.selection,trigger:preferences)
            .peerRefreshable{await store.loadTutors(force:true)}.task{await store.loadTutors()}
            .sheet(isPresented:$filters){NavigationStack{ScrollView{DiscoveryFilters(preferences:$preferences).padding(20)}.background(Theme.canvas).navigationTitle("Filtreler").navigationBarTitleDisplayMode(.inline).toolbar{ToolbarItem(placement:.cancellationAction){Button("Sıfırla"){preferences=DiscoveryPreferences()}};ToolbarItem(placement:.confirmationAction){Button("Bitti"){filters=false}}}}.presentationDetents([.large]).presentationDragIndicator(.visible)}
    }
}
struct PeerDetailView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    let peer:Peer
    @State private var booking=false
    @State private var report=false
    @State private var blockAlert=false
    var body:some View {
        ScrollView{
            VStack(alignment:.leading,spacing:18){
                HStack{MemberPhoto(id:peer.avatarID,name:peer.name,size:67);VStack(alignment:.leading,spacing:6){Text(peer.name).font(.title2.weight(.semibold));Label(peer.reviewed ? peer.reviewLabel:"Birlikte çalışma",systemImage:"checkmark.seal").font(.caption).foregroundStyle(.secondary)};Spacer()}.padding(.vertical,12)
                Text(peer.topic).font(.largeTitle.weight(.semibold))
                Text(peer.bio).font(.body).foregroundStyle(.secondary)
                OutlinePanel{VStack(alignment:.leading,spacing:12){Text("Destek verdiği dersler").font(.headline);Text(peer.subjects.joined(separator:" · "));Divider();Text("Deneyim").font(.headline);Text(peer.experience).font(.subheadline).foregroundStyle(.secondary)}}
                OutlinePanel{VStack(alignment:.leading,spacing:10){Text("Uygun zamanlar").font(.headline);Text(peer.days.joined(separator:", ")+" · "+peer.time);Label(peer.format,systemImage:"video").font(.subheadline).foregroundStyle(.secondary);Text("Saatler İstanbul saatine göredir.").font(.caption).foregroundStyle(.secondary)}}
                NavigationLink("Profilini ve rozetlerini gör",value:Route.publicProfile(peer.id)).font(.headline).frame(minHeight:44)
                NavigationLink("Puanlar ve yorumlar",value:Route.ratings(peer.id)).font(.headline).frame(minHeight:44)
                PrimaryButton(title:peer.isSample == true ? "Test oturumu planla":"Oturum planla"){booking=true};if peer.isSample == true{Text("Örnek rezervasyon otomatik onaylanır. Gerçek görüşme yapılmaz.").font(.caption).foregroundStyle(.secondary)}
                Text(peer.isSample == true ? "Test rezervasyonu oluşturabilirsin.":"Rezervasyon, karşı taraf kabul ettiğinde onaylanır.").font(.caption).foregroundStyle(.secondary)
            }.padding(22)
        }.navigationTitle("Eğitmen profili").navigationBarTitleDisplayMode(.inline)
            .toolbar{ToolbarItem(placement:.topBarTrailing){Menu{Button("Sorun bildir",systemImage:"flag"){report=true};Button("Kişiyi engelle",systemImage:"hand.raised",role:.destructive){blockAlert=true}}label:{Image(systemName:"ellipsis")}.accessibilityLabel("Güvenlik işlemleri")}}
            .sheet(isPresented:$booking){BookingView(peer:peer)}
            .sheet(isPresented:$report){ReportView(peerName:peer.name,peerID:peer.id)}
            .alert("\(peer.name) engellensin mi?",isPresented:$blockAlert){Button("Vazgeç",role:.cancel){};Button("Engelle",role:.destructive){Task{if await store.block(peer.id){dismiss()}}}}message:{Text("Bu kişiyle yeni rezervasyon ve mesajlaşma kapatılır.")}
    }
}
struct BookingView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    let peer:Peer
    @State private var topic=""
    @State private var subject=""
    @State private var date=Date().addingTimeInterval(86400)
    @State private var duration=30
    @State private var format="Çevrim içi"
    @State private var key=UUID().uuidString
    @State private var sent=false
    @State private var bookingError:String?
    @State private var initialized=false
    init(peer:Peer,initialError:String?=nil){self.peer=peer;_bookingError=State(initialValue:initialError)}
    var body:some View {
        NavigationStack{
            if sent {RequestSentView(name:peer.name,subject:subject,date:date,duration:duration){dismiss()}}
            else {AppForm{
                if let bookingError {AppSection{Label(bookingError,systemImage:"exclamationmark.circle").foregroundStyle(.red);Text("Seçimlerin korundu. Zamanı kontrol ederek yeniden gönderebilirsin.").font(.caption)}}

                    AppSection{Text("\(peer.name) ile çalış").font(.headline);Text(peer.days.joined(separator:", ")+" · "+peer.time+" (İstanbul)").font(.caption).foregroundStyle(.secondary)}
                    AppSection("Oturum bilgileri"){AppChoiceField("Ders",selection:$subject,options:peer.subjects);TextField("Konu",text:$topic);AppDateField("Tarih ve saat",selection:$date,in:Date()...).environment(\.timeZone,TimeZone(identifier:"Europe/Istanbul")!);AppChoiceField("Süre",selection:$duration,options:[30,45,60],label:{"\($0) dakika"});AppChoiceField("Biçim",selection:$format,options:peer.format=="Her ikisi de" ? ["Çevrim içi","Okulda"]:[peer.format])}
                    AppSection{if peer.isSample == true{Label("Örnek rezervasyon · otomatik onaylanır; gerçek görüşme yok.",systemImage:"info.circle").font(.caption)};Text("Sunucu eğitmenin uygunluğunu ve çakışan onaylı oturumları kontrol eder. Eğitmen kabul edene kadar rezervasyon beklemede kalır.").font(.caption).foregroundStyle(.secondary)}

            }.navigationTitle("Rezervasyon").navigationBarTitleDisplayMode(.inline).safeAreaInset(edge:.bottom){BottomActionBar{if let bookingError{Text(bookingError).font(.caption).foregroundStyle(.red)};PrimaryButton(title:store.isBusy ? "Gönderiliyor…":"Rezervasyon isteği gönder",icon:"arrow.right",isLoading:store.isBusy){Task{bookingError=nil;sent=await store.book(BookingRequest(tutorID:peer.id,subject:subject,topic:topic,date:date,duration:duration,format:format),key:key);if !sent{bookingError=store.actionError;store.actionError=nil}}}.disabled(store.isBusy || topic.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)}}
                .toolbar{ToolbarItem(placement:.cancellationAction){Button(sent ? "Bitti":"Vazgeç"){dismiss()}}}
                .onAppear{if !initialized{topic=store.data.profile.topic;subject=peer.subjects.first ?? peer.subject;format=peer.format=="Her ikisi de" ? "Çevrim içi":peer.format;date=nextSlot();initialized=true}}
            }
        }
    }
    private func nextSlot()->Date {
        var calendar=Calendar(identifier:.gregorian);calendar.timeZone=TimeZone(identifier:"Europe/Istanbul")!
        let time=peer.time.components(separatedBy:"–").first ?? "16:00",parts=time.split(separator:":")
        let hour=Int(parts.first ?? "16") ?? 16,minute=Int(parts.last ?? "00") ?? 0
        for i in 0..<90{if let day=calendar.date(byAdding:.day,value:i,to:Date()),peer.days.contains(weekDays[(calendar.component(.weekday,from:day)+5)%7]),let slot=calendar.date(bySettingHour:hour,minute:minute,second:0,of:day),slot>Date().addingTimeInterval(3600){return slot}}
        return Date().addingTimeInterval(86400)
    }

}
struct OfferView:View {
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    @State private var subject="Fransızca"
    @State private var topic=""
    @State private var detail=""
    var body:some View {
        AppForm{
            AppSection{Text("Paylaşabileceğin bir konu ekle.").font(.title2.weight(.semibold))}
            AppSection("Destek teklifin"){AppChoiceField("Ders",selection:$subject,options:allSubjects);TextField("Konu",text:$topic);TextField("Birlikte nasıl çalışabiliriz?",text:$detail,axis:.vertical).lineLimit(3...6)}

            AppSection{Text("Teklif profilinde saklanır. Öğrencilerin sana rezervasyon yapabilmesi için eğitmen başvurunun onaylanması gerekir.").font(.caption)}
        }.navigationTitle("Destek teklifi").navigationBarTitleDisplayMode(.inline).safeAreaInset(edge:.bottom){BottomActionBar{if let error=store.actionError{Text(error).font(.caption).foregroundStyle(.red)};PrimaryButton(title:store.isBusy ? "Kaydediliyor…":"Teklifimi kaydet",icon:"checkmark",isLoading:store.isBusy){Task{if await store.addOffer(SupportOffer(subject:subject,topic:topic,detail:detail)){dismiss()}}}.disabled(store.isBusy || topic.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)}}
    }
}
