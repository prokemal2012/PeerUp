import SwiftUI

// PeerUp owns its visual controls; native text input, accessibility and presentation
// remain available underneath, without inheriting the system Settings appearance.
struct AppForm<Content:View>:View {
    @ViewBuilder var content:Content
    var body:some View {ScrollView{LazyVStack(alignment:.leading,spacing:20){content}.padding(20).frame(maxWidth:760).frame(maxWidth:.infinity)}.background(Theme.canvas).scrollDismissesKeyboard(.interactively).textFieldStyle(AppInputStyle()).buttonStyle(PressButtonStyle())}
}
typealias AppList<Content:View> = AppForm<Content>
struct AppInputStyle:TextFieldStyle {
    func _body(configuration:TextField<Self._Label>)->some View {configuration.font(.body).padding(15).frame(minHeight:50).background(Theme.canvas,in:RoundedRectangle(cornerRadius:15,style:.continuous)).overlay{RoundedRectangle(cornerRadius:15).strokeBorder(Color.primary.opacity(0.06),lineWidth:1)}}
}
struct AppSection<Content:View,Header:View,Footer:View>:View {
    let content:Content;let header:Header;let footer:Footer
    init(@ViewBuilder content:()->Content,@ViewBuilder header:()->Header,@ViewBuilder footer:()->Footer){self.content=content();self.header=header();self.footer=footer()}
    var body:some View {VStack(alignment:.leading,spacing:10){header.font(.caption.weight(.semibold)).foregroundStyle(.secondary).textCase(nil).padding(.horizontal,4);VStack(alignment:.leading,spacing:16){content}.frame(maxWidth:.infinity,alignment:.leading).padding(18).background(Theme.soft,in:RoundedRectangle(cornerRadius:23,style:.continuous));footer.font(.caption).foregroundStyle(.secondary).padding(.horizontal,4)}.frame(maxWidth:.infinity,alignment:.leading)}
}
extension AppSection where Header==EmptyView,Footer==EmptyView {init(@ViewBuilder content:()->Content){self.init(content:content,header:{EmptyView()},footer:{EmptyView()})}}
extension AppSection where Header==Text,Footer==EmptyView {init(_ title:String,@ViewBuilder content:()->Content){self.init(content:content,header:{Text(title)},footer:{EmptyView()})}}
extension AppSection where Header==EmptyView {init(@ViewBuilder content:()->Content,@ViewBuilder footer:()->Footer){self.init(content:content,header:{EmptyView()},footer:footer)}}
extension AppSection where Footer==EmptyView {init(@ViewBuilder content:()->Content,@ViewBuilder header:()->Header){self.init(content:content,header:header,footer:{EmptyView()})}}

struct AppToggle<Label:View>:View {
    @Binding var isOn:Bool
    let label:Label
    @Environment(\.isEnabled)private var enabled
    @Environment(\.peerReduceMotion)private var reduced
    init(isOn:Binding<Bool>,@ViewBuilder label:()->Label){_isOn=isOn;self.label=label()}
    var body:some View{Button{isOn.toggle()}label:{HStack(alignment:.center,spacing:16){label.frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(.primary).fixedSize(horizontal:false,vertical:true);ZStack(alignment:isOn ? .trailing:.leading){Capsule().fill(isOn ? Theme.blue:Color(uiColor:.systemGray4));Circle().fill(.white).padding(3).shadow(color:.black.opacity(0.07),radius:2,y:1)}.frame(width:46,height:28)}.frame(minHeight:44).contentShape(Rectangle())}.buttonStyle(.plain).opacity(enabled ? 1:0.4).animation(reduced ? nil:.easeOut(duration:0.15),value:isOn).accessibilityElement(children:.combine).accessibilityValue(isOn ? "Açık":"Kapalı").accessibilityAddTraits(isOn ? [.isButton,.isSelected]:.isButton).accessibilityRepresentation{SwiftUI.Toggle(isOn:$isOn){label}}}
}
extension AppToggle where Label==Text {init(_ title:String,isOn:Binding<Bool>){self.init(isOn:isOn){Text(title)}}}
struct AppStepper:View {
    let title:String;@Binding var value:Int;let range:ClosedRange<Int>
    init(_ title:String,value:Binding<Int>,in range:ClosedRange<Int>){self.title=title;_value=value;self.range=range}
    var body:some View{HStack(spacing:12){Text(title).frame(maxWidth:.infinity,alignment:.leading);HStack(spacing:12){step("minus",enabled:value>range.lowerBound){value-=1};Text("\(value)").font(.headline).monospacedDigit().frame(minWidth:24);step("plus",enabled:value<range.upperBound){value+=1}}}.accessibilityElement(children:.contain).accessibilityAdjustableAction{direction in switch direction{case .increment:value=min(range.upperBound,value+1);case .decrement:value=max(range.lowerBound,value-1);default:break}}}
    private func step(_ icon:String,enabled:Bool,action:@escaping()->Void)->some View{Button(action:action){Image(systemName:icon).font(.system(size:15,weight:.semibold)).frame(width:42,height:42).background(Theme.canvas,in:RoundedRectangle(cornerRadius:13))}.disabled(!enabled).accessibilityLabel(icon=="plus" ? "Artır":"Azalt")}
}
struct AppChoice<Value:Hashable>:Identifiable {let value:Value;let title:String;var id:Value{value}}
struct AppChoiceField<Value:Hashable>:View {
    let title:String;@Binding var selection:Value;let choices:[AppChoice<Value>]
    var segments=false
    @State private var open=false
    @State private var query=""
    @Environment(\.peerReduceMotion)private var reduced
    @Environment(\.dismiss)private var dismiss
    init(_ title:String,selection:Binding<Value>,options:[Value],segments:Bool=false,label:(Value)->String){self.title=title;_selection=selection;choices=options.map{AppChoice(value:$0,title:label($0))};self.segments=segments}
    init(_ title:String,selection:Binding<Value>,choices:[AppChoice<Value>],segments:Bool=false){self.title=title;_selection=selection;self.choices=choices;self.segments=segments}
    var body:some View {
        Group{if segments{
            ScrollView(.horizontal,showsIndicators:false){HStack(spacing:6){ForEach(choices){choice in Button{selection=choice.value}label:{Text(choice.title).font(.subheadline.weight(.semibold)).padding(.horizontal,16).padding(.vertical,12).foregroundStyle(selection==choice.value ? .white:.primary).background(selection==choice.value ? Theme.black:Theme.canvas,in:Capsule())}.accessibilityAddTraits(selection==choice.value ? .isSelected:[])}}}.accessibilityLabel(title).sensoryFeedback(.selection,trigger:selection).animation(reduced ? nil:.easeInOut(duration:0.18),value:selection)
        }else{Button{open=true}label:{HStack(alignment:.firstTextBaseline,spacing:12){VStack(alignment:.leading,spacing:6){Text(title).font(.caption).foregroundStyle(.secondary);Text(choices.first{$0.value==selection}?.title ?? "Seç").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)};Spacer(minLength:8);Image(systemName:"chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.secondary)}.padding(14).frame(maxWidth:.infinity,alignment:.leading).background(Theme.canvas,in:RoundedRectangle(cornerRadius:16))}.buttonStyle(PressButtonStyle())}}
        .sheet(isPresented:$open){VStack(spacing:0){HStack{Text(title).font(.title2.bold());Spacer();Button{open=false}label:{Image(systemName:"xmark").font(.subheadline.weight(.semibold)).frame(width:42,height:42).background(Theme.canvas,in:Circle())}.accessibilityLabel("Kapat")}.padding(20);if choices.count>8{AppSearchField(placeholder:"Ara",text:$query).padding(.horizontal,20)};ScrollView{LazyVStack(spacing:8){ForEach(choices.filter{query.isEmpty || $0.title.localizedCaseInsensitiveContains(query)}){choice in Button{selection=choice.value;open=false}label:{HStack{Text(choice.title).font(.body.weight(.medium));Spacer();if choice.value==selection{Image(systemName:"checkmark.circle.fill").foregroundStyle(Theme.blue)}}.padding(17).frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(.primary).background(choice.value==selection ? Theme.accentSurface:Theme.canvas,in:RoundedRectangle(cornerRadius:17))}.buttonStyle(PressButtonStyle())}}.padding(20)}}.background(Theme.soft).presentationDetents([.medium,.large]).presentationDragIndicator(.hidden)}
    }
}
extension AppChoiceField where Value==String {init(_ title:String,selection:Binding<String>,options:[String],segments:Bool=false){self.init(title,selection:selection,options:options,segments:segments,label:{$0})}}
struct AppSearchField:View {
    let placeholder:String;@Binding var text:String
    var body:some View{HStack(spacing:10){Image(systemName:"magnifyingglass").foregroundStyle(.secondary);TextField(placeholder,text:$text).textFieldStyle(.plain).autocorrectionDisabled();if !text.isEmpty{Button{text=""}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary)}.accessibilityLabel("Aramayı temizle")}}.padding(15).background(Theme.soft,in:RoundedRectangle(cornerRadius:17)).overlay{RoundedRectangle(cornerRadius:17).strokeBorder(Color.black.opacity(0.055),lineWidth:1)}}
}
struct AppProgress:View {
    var title:String?;var value:Double?
    @Environment(\.peerReduceMotion)private var reduced
    @Environment(\.scenePhase)private var scene
    @Environment(\.isRootTabActive)private var tabActive
    @State private var turn=false
    init(){title=nil;value=nil}
    init(_ title:String){self.title=title;value=nil}
    init(value:Double,total:Double=1){title=nil;self.value=min(1,max(0,value/max(1,total)))}
    var body:some View {
        Group{if let value{
            GeometryReader{g in ZStack(alignment:.leading){Capsule().fill(Color.primary.opacity(0.065));Capsule().fill(.tint).frame(width:g.size.width*value)}}.frame(height:6)
                .animation(reduced ? nil:.easeOut(duration:0.25),value:value).accessibilityLabel("İlerleme").accessibilityValue("Yüzde \(Int(value*100))")
        }else{
            HStack(spacing:11){ZStack{Circle().stroke(.tint.opacity(0.12),lineWidth:2.2);Circle().trim(from:0.06,to:0.76).stroke(.tint,style:StrokeStyle(lineWidth:2.2,lineCap:.round)).rotationEffect(.degrees(turn ? 360:0))}.frame(width:19,height:19).accessibilityHidden(true)
                if let title{Text(title).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
            }.accessibilityElement(children:.ignore).accessibilityLabel(title ?? "Yükleniyor")
            .task(id:scene == .active && tabActive && !reduced){var transaction=Transaction();transaction.disablesAnimations=true;withTransaction(transaction){turn=false};guard scene == .active,tabActive,!reduced else{return};await Task.yield();guard !Task.isCancelled else{return};withAnimation(.linear(duration:0.85).repeatForever(autoreverses:false)){turn=true}}
        }}
    }
}

struct SettingsRow:View {
    var icon:String;var title:String;var detail:String?=nil;var destructive=false
    var body:some View{HStack(spacing:14){Image(systemName:icon).font(.system(size:18,weight:.medium)).foregroundStyle(destructive ? .red:Theme.blue).frame(width:42,height:42).background(destructive ? Color.red.opacity(0.06):Theme.accentSurface,in:RoundedRectangle(cornerRadius:13));VStack(alignment:.leading,spacing:4){Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(destructive ? .red:.primary);if let detail{Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}};Spacer(minLength:8);Image(systemName:"chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)}.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,4).contentShape(Rectangle())}
}
struct AppDateField:View {
    @Environment(\.timeZone)private var zone
    let title:String;@Binding var selection:Date
    var lower:Date?;var components:DatePickerComponents
    @State private var open=false
    init(_ title:String,selection:Binding<Date>,displayedComponents:DatePickerComponents=[.date,.hourAndMinute]){self.title=title;_selection=selection;components=displayedComponents}
    init(_ title:String,selection:Binding<Date>,in range:PartialRangeFrom<Date>){self.title=title;_selection=selection;lower=range.lowerBound;components=[.date,.hourAndMinute]}
    var body:some View{Button{open=true}label:{HStack{Image(systemName:components.contains(.date) ? "calendar":"clock").foregroundStyle(Theme.blue);VStack(alignment:.leading,spacing:4){Text(title).font(.caption).foregroundStyle(.secondary);Text(displayDate).font(.subheadline.weight(.semibold))};Spacer();Image(systemName:"chevron.down").font(.caption).foregroundStyle(.secondary)}.foregroundStyle(.primary).padding(15).background(Theme.canvas,in:RoundedRectangle(cornerRadius:16))}.buttonStyle(PressButtonStyle()).sheet(isPresented:$open){AppCalendarSheet(title:title,value:$selection,lower:lower,showDays:components.contains(.date),zone:zone)}}
    private var displayDate:String{let formatter=DateFormatter();formatter.locale=Locale.current;formatter.timeZone=zone;formatter.dateStyle=components.contains(.date) ? .medium:.none;formatter.timeStyle=components.contains(.hourAndMinute) ? .short:.none;return formatter.string(from:selection)}
}
private struct AppCalendarSheet:View {
    let title:String;@Binding var value:Date;let lower:Date?;let showDays:Bool;let zone:TimeZone
    @Environment(\.dismiss)private var dismiss
    @State private var draft=Date();@State private var month=Date()
    private var calendar:Calendar{var c=Calendar.current;c.timeZone=zone;return c}
    private var days:[Date?]{guard let range=calendar.range(of:.day,in:.month,for:month),let first=calendar.date(from:calendar.dateComponents([.year,.month],from:month)) else{return []};let offset=(calendar.component(.weekday,from:first)+5)%7;return Array(repeating:nil,count:offset)+range.compactMap{calendar.date(byAdding:.day,value:$0-1,to:first)}}
    var body:some View{VStack(spacing:0){HStack{Text(title).font(.title2.bold());Spacer();Button{dismiss()}label:{Image(systemName:"xmark").frame(width:42,height:42).background(Theme.canvas,in:Circle())}.accessibilityLabel("Kapat")}.padding(20);ScrollView{VStack(spacing:20){if showDays{HStack{Button{move(-1)}label:{Image(systemName:"chevron.left").frame(width:44,height:44)};Spacer();Text(month.formatted(.dateTime.month(.wide).year())).font(.headline);Spacer();Button{move(1)}label:{Image(systemName:"chevron.right").frame(width:44,height:44)}};LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:7),spacing:8){ForEach(["Pt","Sa","Ça","Pe","Cu","Ct","Pa"],id:\.self){Text($0).font(.caption).foregroundStyle(.secondary)};ForEach(days.indices,id:\.self){index in if let day=days[index]{Button{choose(day)}label:{Text("\(calendar.component(.day,from:day))").font(.subheadline.weight(.semibold)).frame(maxWidth:.infinity,minHeight:40).background(calendar.isDate(day,inSameDayAs:draft) ? Theme.blue:Theme.canvas,in:Circle()).foregroundStyle(calendar.isDate(day,inSameDayAs:draft) ? .white:.primary)}.disabled(lower.map{calendar.startOfDay(for:day)<calendar.startOfDay(for:$0)} ?? false)}else{Color.clear.frame(height:40)}}}}
        HStack(spacing:12){AppChoiceField("Saat",selection:Binding(get:{calendar.component(.hour,from:draft)},set:{setTime(hour:$0)}),options:Array(0...23),label:{String(format:"%02d",$0)});AppChoiceField("Dakika",selection:Binding(get:{calendar.component(.minute,from:draft)},set:{setTime(minute:$0)}),options:Array(0...59),label:{String(format:"%02d",$0)})}
        }.padding(20)}}.safeAreaInset(edge:.bottom){BottomActionBar{if let lower,draft<lower{Text("Gelecekteki bir saat seç.").font(.caption).foregroundStyle(.secondary)};PrimaryButton(title:"Tarihi kullan",icon:"checkmark"){value=draft;dismiss()}.disabled(lower.map{draft<$0} ?? false)}}.background(Theme.soft).onAppear{draft=value;month=value}.presentationDetents([.large]).presentationDragIndicator(.hidden)}
    private func move(_ amount:Int){month=calendar.date(byAdding:.month,value:amount,to:month) ?? month}
    private func choose(_ day:Date){let time=calendar.dateComponents([.hour,.minute],from:draft);draft=calendar.date(bySettingHour:time.hour ?? 0,minute:time.minute ?? 0,second:0,of:day) ?? day}
    private func setTime(hour:Int?=nil,minute:Int?=nil){draft=calendar.date(bySettingHour:hour ?? calendar.component(.hour,from:draft),minute:minute ?? calendar.component(.minute,from:draft),second:0,of:draft) ?? draft}
}

extension View {
    func peerRefreshable(action:@escaping @Sendable () async ->Void)->some View {
        refreshable{await ReadCachePolicy.$forceFresh.withValue(true){await action()}}
    }
}

struct AppActionStyle:ButtonStyle {
    var prominent=false
    @Environment(\.isEnabled)private var enabled
    @Environment(\.peerReduceMotion)private var reduced
    func makeBody(configuration:Configuration)->some View {
        configuration.label.font(.subheadline.weight(.semibold)).padding(.horizontal,18).padding(.vertical,12).frame(minHeight:44).foregroundStyle(prominent ? Color.white:Theme.blue).background(prominent ? Theme.blue:Theme.accentSurface,in:RoundedRectangle(cornerRadius:15,style:.continuous)).opacity(enabled ? (configuration.isPressed ? 0.72:1):0.4).scaleEffect(configuration.isPressed && !reduced ? 0.98:1).animation(reduced ? nil:.easeOut(duration:0.15),value:configuration.isPressed)
    }
}
struct AppTextEditor:View {
    @Binding var text:String
    var body:some View {TextEditor(text:$text).font(.body).scrollContentBackground(.hidden).padding(10).background(Theme.canvas,in:RoundedRectangle(cornerRadius:16)).overlay{RoundedRectangle(cornerRadius:16).strokeBorder(Color.primary.opacity(0.06),lineWidth:1)}}
}

private struct PeerReduceMotionKey:EnvironmentKey {static let defaultValue=false}
extension EnvironmentValues {var peerReduceMotion:Bool {get{self[PeerReduceMotionKey.self]}set{self[PeerReduceMotionKey.self]=newValue}}}
struct AppDisclosure<Content:View>:View {
    let title:String;@ViewBuilder var content:Content
    @State private var expanded=false
    @Environment(\.peerReduceMotion)private var reduced
    init(_ title:String,initiallyExpanded:Bool=false,@ViewBuilder content:()->Content){self.title=title;self.content=content();_expanded=State(initialValue:initiallyExpanded)}
    var body:some View {VStack(alignment:.leading,spacing:12){Button{withAnimation(reduced ? nil:PeerMotion.transition){expanded.toggle()}}label:{HStack{Text(title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true);Spacer(minLength:8);Image(systemName:"chevron.down").font(.caption.weight(.semibold)).rotationEffect(.degrees(expanded ? 180:0))}.foregroundStyle(Theme.blue).frame(minHeight:44)}.accessibilityValue(expanded ? "Açık":"Kapalı");if expanded{content.transition(.opacity)}}}
}
struct AppValueRow:View {
    let title:String;let value:String
    init(_ title:String,value:String){self.title=title;self.value=value}
    var body:some View{HStack(alignment:.firstTextBaseline){Text(title).font(.subheadline);Spacer();Text(value).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)}.padding(.vertical,5)}
}

private struct SkeletonPulseKey:EnvironmentKey {static let defaultValue=false}
extension EnvironmentValues {var skeletonPulse:Bool{get{self[SkeletonPulseKey.self]}set{self[SkeletonPulseKey.self]=newValue}}}
struct SkeletonPulse:ViewModifier {
    @Environment(\.peerReduceMotion)private var reduced
    @Environment(\.scenePhase)private var scene
    @Environment(\.isRootTabActive)private var tabActive
    @State private var pulse=false
    func body(content:Content)->some View{content.environment(\.skeletonPulse,pulse).task(id:scene == .active && tabActive && !reduced){var t=Transaction();t.disablesAnimations=true;withTransaction(t){pulse=false};guard scene == .active,tabActive,!reduced else{return};await Task.yield();guard !Task.isCancelled else{return};withAnimation(.easeInOut(duration:1.05).repeatForever(autoreverses:true)){pulse=true}}}
}
struct SkeletonBlock:View {
    var width:CGFloat?=nil;var height:CGFloat=16;var radius:CGFloat=6
    @Environment(\.skeletonPulse)private var pulse
    var body:some View{RoundedRectangle(cornerRadius:radius,style:.continuous).fill(Color.primary.opacity(0.08)).opacity(pulse ? 0.5:1).frame(width:width,height:height).frame(maxWidth:width==nil ? .infinity:nil,alignment:.leading).accessibilityHidden(true)}
}
struct AccountSkeletonView:View {
    var preview:CachedLaunchPreview?=nil
    var body:some View{VStack(spacing:0){ScrollView{VStack(alignment:.leading,spacing:24){
        HStack(spacing:12){PipIllustration(size:44);VStack(alignment:.leading,spacing:7){if let preview,!preview.displayName.isEmpty{Text("Merhaba, \(preview.displayName)").font(.headline).lineLimit(2)}else{SkeletonBlock(width:154,height:19)};Text("Learn together, Rise together").font(.caption).foregroundStyle(.secondary)};Spacer(minLength:0);SkeletonBlock(width:42,height:42,radius:15)}
        HStack(spacing:12){previewStat(preview?.completedPractices.map(String.init),caption:"Tamamlanan pratik");previewStat(preview?.accuracy.map{"\($0)%"},caption:"Doğruluk")}
        VStack(alignment:.leading,spacing:18){HStack(alignment:.top){VStack(alignment:.leading,spacing:13){SkeletonBlock(width:148,height:10);SkeletonBlock(width:178,height:30);SkeletonBlock(width:142,height:30)};Spacer();SkeletonBlock(width:65,height:78,radius:24)};SkeletonBlock(height:13);SkeletonBlock(width:220,height:13);SkeletonBlock(height:54,radius:18)}.padding(22).background(Theme.accentSurface.opacity(0.65),in:RoundedRectangle(cornerRadius:28))
        HStack(spacing:12){smallCard;smallCard}
        if let preview{HStack{VStack(alignment:.leading,spacing:5){Text("Haftalık hedefin").font(.subheadline.weight(.semibold));Text("Son kaydedilen ilerlemen").font(.caption).foregroundStyle(.secondary)};Spacer();Text("\(preview.completedSessions) / \(preview.weeklyGoal)").font(.title3.weight(.semibold)).monospacedDigit()}.padding(20).background(Theme.soft,in:RoundedRectangle(cornerRadius:22))}
        SkeletonBlock(width:164,height:21)
        ForEach(0..<2){_ in HStack(spacing:14){SkeletonBlock(width:48,height:48,radius:15);VStack(alignment:.leading,spacing:10){SkeletonBlock(width:140,height:15);SkeletonBlock(height:12)}}.padding(17).background(Theme.soft,in:RoundedRectangle(cornerRadius:22))}
    }.padding(20)}.scrollIndicators(.hidden)
        PremiumTabBar(selected:.constant(.home)).disabled(true).accessibilityHidden(true)
    }.background(Theme.canvas).modifier(SkeletonPulse()).accessibilityElement(children:.ignore).accessibilityLabel(preview==nil ? "Öğrenme alanın yükleniyor":"Kaydedilen önizlemen gösteriliyor. Güncel öğrenme alanın yükleniyor.")}
    private func previewStat(_ value:String?,caption:String)->some View{VStack(alignment:.leading,spacing:10){if let value{Text(value).font(.title3.bold()).monospacedDigit()}else{SkeletonBlock(width:40,height:23)};Text(caption).font(.caption2).foregroundStyle(.secondary)}.frame(maxWidth:.infinity,alignment:.leading).padding(17).background(Theme.soft,in:RoundedRectangle(cornerRadius:20))}
    private var smallCard:some View{VStack(alignment:.leading,spacing:15){SkeletonBlock(width:26,height:26,radius:8);SkeletonBlock(width:94,height:16);SkeletonBlock(height:12)}.frame(maxWidth:.infinity,alignment:.leading).padding(18).background(Theme.soft,in:RoundedRectangle(cornerRadius:22))}
}
struct InboxSkeleton:View {
    var body:some View{VStack(spacing:0){ForEach(0..<5){_ in HStack(spacing:14){SkeletonBlock(width:52,height:52,radius:26);VStack(alignment:.leading,spacing:11){SkeletonBlock(width:125,height:15);SkeletonBlock(height:12)};SkeletonBlock(width:28,height:10)}.padding(.vertical,20);Divider().padding(.leading,66)}}.modifier(SkeletonPulse()).accessibilityElement(children:.ignore).accessibilityLabel("Sohbetlerin yükleniyor")}
}
struct ChatSkeleton:View {
    var body:some View{VStack(spacing:19){SkeletonBlock(width:84,height:12).padding(.vertical,16);HStack{SkeletonBlock(width:210,height:62,radius:20);Spacer(minLength:36)};HStack{Spacer(minLength:36);SkeletonBlock(width:172,height:44,radius:20)};HStack{SkeletonBlock(width:188,height:89,radius:20);Spacer(minLength:36)};HStack{Spacer(minLength:36);SkeletonBlock(width:216,height:65,radius:20)}}.modifier(SkeletonPulse()).accessibilityElement(children:.ignore).accessibilityLabel("Mesajların yükleniyor")}
}
struct CardListSkeleton:View {
    var body:some View{VStack(spacing:14){ForEach(0..<3){_ in VStack(alignment:.leading,spacing:16){SkeletonBlock(width:90,height:11);SkeletonBlock(width:190,height:23);SkeletonBlock(height:13);SkeletonBlock(width:150,height:13)}.padding(22).frame(maxWidth:.infinity,alignment:.leading).background(Theme.soft,in:RoundedRectangle(cornerRadius:24))}}.modifier(SkeletonPulse()).accessibilityElement(children:.ignore).accessibilityLabel("İçerikler yükleniyor")}
}
