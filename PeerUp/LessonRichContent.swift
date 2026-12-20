import SwiftUI
import SwiftMath
import SafariServices
import AVFoundation

struct LessonTextPart:Equatable {
    enum Kind:Equatable {case prose,equation,code}
    var kind:Kind;var text:String;var inline=false
}
/// Only notation is interpreted. AI text cannot create HTML, executable code or URLs.
enum LessonNotation {
    private static let legacyFormulaRegex:NSRegularExpression?={
        let atom=#"[-−]?(?:[A-Za-z]\([-−0-9A-Za-z.,]{1,12}\)|[0-9A-Za-z₀₁₂₃₄₅₆₇₈₉]{1,12}(?:[.,][0-9]{1,12})?)(?:[²³]|\^[0-9]{1,3})?"#
        let expression=atom+#"(?:\s*[+−×*/÷-]\s*"#+atom+#"){0,8}"#
        return try? NSRegularExpression(pattern:#"(?<![\p{L}\d])"#+expression+#"\s*=\s*"#+expression+#"(?:\s*=\s*"#+expression+#"){0,3}(?![\p{L}\d])"#)
    }()
    static func parts(_ input:String)->[LessonTextPart]{
        let input=String(input.prefix(16000)),ns=input as NSString
        let pattern=#"(?s)```[^\n]*\n(.*?)```|\$\$(.*?)\$\$|\\\[(.*?)\\\]|\\\((.*?)\\\)|(?<!\\)\$(?!\$)([^\n$]+)\$"#
        guard let regex=try? NSRegularExpression(pattern:pattern) else{return [.init(kind:.prose,text:input)]}
        var output:[LessonTextPart]=[];var offset=0
        for match in regex.matches(in:input,range:NSRange(location:0,length:ns.length)).prefix(80){
            if match.range.location>offset{appendProse(ns.substring(with:NSRange(location:offset,length:match.range.location-offset)),to:&output)}
            if match.range(at:1).location != NSNotFound{output.append(.init(kind:.code,text:ns.substring(with:match.range(at:1))))}
            else{let group=(2...5).first{match.range(at:$0).location != NSNotFound}!
                let value=ns.substring(with:match.range(at:group))
                if group==5,value.range(of:#"^\d+[.,]?\d*\s+\p{L}{2,}"#,options:.regularExpression) != nil{appendProse(ns.substring(with:match.range),to:&output)}
                else{output.append(.init(kind:.equation,text:normalize(value),inline:group>=4))}
            }
            offset=match.range.location+match.range.length
        }
        if offset<ns.length{appendProse(ns.substring(from:offset),to:&output)}
        return output.isEmpty ? [.init(kind:.prose,text:input)]:output
    }
    private static func appendProse(_ value:String,to parts:inout [LessonTextPart]){
        let value=value.trimmingCharacters(in:.whitespacesAndNewlines);guard !value.isEmpty else{return}
        // Recognize compact equations in older saved lessons, without guessing at prose.
        let ns=value as NSString;let matches=legacyFormulaRegex?.matches(in:value,range:NSRange(location:0,length:ns.length)) ?? []
        var offset=0
        for match in matches{
            if match.range.location>offset{let text=ns.substring(with:NSRange(location:offset,length:match.range.location-offset)).trimmingCharacters(in:.whitespacesAndNewlines);if !text.isEmpty{parts.append(.init(kind:.prose,text:text))}}
            parts.append(.init(kind:.equation,text:normalize(ns.substring(with:match.range)),inline:true));offset=NSMaxRange(match.range)
        }
        if offset<ns.length{let text=ns.substring(from:offset).trimmingCharacters(in:.whitespacesAndNewlines);if !text.isEmpty{parts.append(.init(kind:.prose,text:text))}}
    }
    static func normalize(_ value:String)->String{
        var text=String(value.prefix(2000)).trimmingCharacters(in:.whitespacesAndNewlines)
        for (source,target) in [("²","^{2}"),("³","^{3}"),("×",#"\times "#),("÷",#"\div "#),("−","-"),("≤",#"\leq "#),("≥",#"\geq "#),("π",#"\pi "#),("∞",#"\infty "#)]{text=text.replacingOccurrences(of:source,with:target)}
        for (i,ch) in Array("₀₁₂₃₄₅₆₇₈₉").enumerated(){text=text.replacingOccurrences(of:String(ch),with:"_{\(i)}")}
        return text
    }
    static func isSafeEquation(_ value:String)->Bool{var depth=0;guard value.count<=2000 else{return false};for ch in value{if ch=="{"{depth+=1;if depth>32{return false}}else if ch=="}"{depth-=1;if depth<0{return false}}};return depth==0}
    static func equations(_ content:String)->[String]{var result:[String]=[];for part in parts(content) where part.kind == .equation{if !result.contains(part.text){result.append(part.text)}};return Array(result.prefix(8))}
}

struct LessonRichText:View {
    let content:String
    @ScaledMetric(relativeTo:.body)private var inlineSize:CGFloat=19
    init(_ content:String){self.content=content}
    private var blocks:[[LessonTextPart]]{
        var blocks:[[LessonTextPart]]=[],paragraph:[LessonTextPart]=[]
        for part in LessonNotation.parts(content){
            if part.kind == .code || (part.kind == .equation && !part.inline){if !paragraph.isEmpty{blocks.append(paragraph);paragraph=[]};blocks.append([part])}else{paragraph.append(part)}
        }
        if !paragraph.isEmpty{blocks.append(paragraph)};return blocks
    }
    var body:some View{
        VStack(alignment:.leading,spacing:12){ForEach(Array(blocks.enumerated()),id:\.offset){_,parts in
            if parts.first?.kind == .code{ScrollView(.horizontal){Text(parts[0].text).font(.system(.body,design:.monospaced)).textSelection(.enabled).padding(16)}.background(Theme.canvas,in:RoundedRectangle(cornerRadius:12))}
            else if parts.count==1,parts[0].kind == .equation,!parts[0].inline{LessonEquation(parts[0].text)}
            else{paragraph(parts).lineSpacing(5).textSelection(.enabled).fixedSize(horizontal:false,vertical:true).accessibilityLabel(parts.map(\.text).joined(separator:" "))}
        }}.frame(maxWidth:.infinity,alignment:.leading)
    }
    private func paragraph(_ parts:[LessonTextPart])->Text{
        var result=Text("")
        for (index,part) in parts.enumerated(){
            if index>0,part.text.first.map({!".,;:!?)]}".contains($0)}) ?? false,parts[index-1].text.last.map({!"([{".contains($0)}) ?? true{result=result+Text(" ")}
            if part.kind == .equation,let equation=InlineEquationCache.image(part.text,size:min(48,inlineSize)){result=result+Text(Image(uiImage:equation.image)).baselineOffset(-equation.descent)}
            else if let attributed=try? AttributedString(markdown:part.text,options:.init(interpretedSyntax:.inlineOnlyPreservingWhitespace)){result=result+Text(attributed)}
            else{result=result+Text(part.text)}
        };return result
    }
}
struct LessonRichLabel:View {
    let content:String;let systemImage:String
    init(_ content:String,systemImage:String){self.content=content;self.systemImage=systemImage}
    var body:some View{HStack(alignment:.top,spacing:10){Image(systemName:systemImage).padding(.top,3).accessibilityHidden(true);LessonRichText(content)}.accessibilityElement(children:.combine)}
}
@MainActor private enum InlineEquationCache {
    final class Rendered {let image:UIImage;let descent:CGFloat;init(_ image:UIImage,_ descent:CGFloat){self.image=image;self.descent=descent}}
    static let images:NSCache<NSString,Rendered>={let cache=NSCache<NSString,Rendered>();cache.totalCostLimit=2_000_000;cache.countLimit=80;return cache}()
    static func image(_ latex:String,size:CGFloat)->Rendered?{
        guard LessonNotation.isSafeEquation(latex) else{return nil}
        let key=(latex+"@"+String(format:"%.1f",size)) as NSString;if let image=images.object(forKey:key){return image}
        let label=MTMathUILabel();label.displayErrorInline=false;label.fontSize=size;label.textColor = .black;label.latex=latex
        guard label.error==nil else{return nil};let bounds=label.intrinsicContentSize
        guard bounds.width>0,bounds.height>0,bounds.width<1500,bounds.height<500 else{return nil}
        // MathImage supplies the CoreText coordinate transform and real descent.
        // Rendering a detached UILabel layer flips its glyphs on iOS.
        var renderer=MathImage(latex:latex,fontSize:size,textColor:.black,labelMode:.text,textAlignment:.left)
        let (error,image,layout)=renderer.asImage();guard error==nil,let image,let layout else{return nil}
        let rendered=Rendered(image,layout.descent)
        images.setObject(rendered,forKey:key,cost:Int(image.size.width*image.size.height*image.scale*image.scale*4));return rendered
    }
}

struct LessonEquation:View {
    let latex:String
    @ScaledMetric(relativeTo:.body)private var size:CGFloat=23
    init(_ latex:String){self.latex=latex}
    var body:some View{ScrollView(.horizontal,showsIndicators:true){NativeLessonEquation(latex:LessonNotation.normalize(latex),fontSize:min(48,size)).fixedSize().padding(.horizontal,4).padding(.vertical,8)}.accessibilityElement(children:.ignore).accessibilityLabel("Denklem").accessibilityValue(latex)}
}
private struct NativeLessonEquation:UIViewRepresentable {
    let latex:String;let fontSize:CGFloat
    func makeUIView(context:Context)->EquationHost{EquationHost()}
    func updateUIView(_ view:EquationHost,context:Context){view.update(latex:latex,size:fontSize)}
    func sizeThatFits(_ proposal:ProposedViewSize,uiView:EquationHost,context:Context)->CGSize?{uiView.naturalSize}
}
private final class EquationHost:UIView {
    let math=MTMathUILabel();let fallback=UILabel()
    override init(frame:CGRect){super.init(frame:frame);math.displayErrorInline=false;math.textAlignment = .left;addSubview(math);addSubview(fallback)}
    required init?(coder:NSCoder){fatalError("init(coder:) has not been implemented")}
    func update(latex:String,size:CGFloat){
        let safe=LessonNotation.isSafeEquation(latex)
        if math.fontSize != size{math.fontSize=size}
        if safe,math.latex != latex{math.latex=latex}
        math.textColor = .label;fallback.text=latex;fallback.font = .systemFont(ofSize:size);fallback.textColor = .label
        fallback.isHidden=safe && math.error==nil;math.isHidden = !safe || math.error != nil;invalidateIntrinsicContentSize();setNeedsLayout()
    }
    var naturalSize:CGSize{let s=fallback.isHidden ? math.intrinsicContentSize:fallback.intrinsicContentSize;return CGSize(width:max(1,s.width),height:max(28,s.height+4))}
    override var intrinsicContentSize:CGSize{naturalSize}
    override func layoutSubviews(){super.layoutSubviews();math.frame=bounds;fallback.frame=bounds}
}

enum LessonToolKind:String,CaseIterable,Identifiable {
    case graph,units,elements,pronunciation,notes
    var id:String{rawValue}
    static func forSubject(_ subject:String)->Self{switch subject{case "Matematik":return .graph;case "Fizik":return .units;case "Kimya":return .elements;case "İngilizce","Fransızca","Türkçe":return .pronunciation;default:return .notes}}
    var title:String{switch self{case .graph:return "Grafikle keşfet";case .units:return "Birimleri dönüştür";case .elements:return "Elementleri keşfet";case .pronunciation:return "Dinle ve tekrar et";case .notes:return "Düşünceni not al"}}
    var icon:String{switch self{case .graph:return "function";case .units:return "ruler";case .elements:return "atom";case .pronunciation:return "speaker.wave.2";case .notes:return "square.and.pencil"}}
    var detail:String{switch self{case .graph:return "Denklemi gör, değiştir, anlamını keşfet";case .units:return "Bir değerin farklı birimlerdeki karşılığını bul";case .elements:return "Sembolleri, sayıları ve molekülleri tanı";case .pronunciation:return "Bir cümleyi dinle, kendi hızında tekrar et";case .notes:return "Öğrendiklerini kendi cümlelerinle hatırla"}}
}

struct LessonToolsEntry:View {
    let subject:String;let topic:String;let content:String
    var recallCards:[LessonRecallCard]=[]
    @State private var open=false
    var body:some View{Button{open=true}label:{
        HStack(spacing:12){
            Image(systemName:LessonToolKind.forSubject(subject).icon).font(.system(size:20,weight:.medium)).foregroundStyle(Theme.blue).frame(width:44,height:44).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:14))
            VStack(alignment:.leading,spacing:4){Text("Birlikte deneyelim").font(.subheadline.weight(.semibold));Text(LessonToolKind.forSubject(subject) == .notes ? "Kısa tekrar kartları · Ders notların":LessonToolKind.forSubject(subject).title+" · Kartlar · Notlar").font(.caption).foregroundStyle(Theme.secondaryText).fixedSize(horizontal:false,vertical:true)}
            Spacer(minLength:0);Image(systemName:"chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.secondaryText)
        }.padding(16).frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(.primary).background(.white,in:RoundedRectangle(cornerRadius:20)).overlay(RoundedRectangle(cornerRadius:20).strokeBorder(Color.primary.opacity(0.05)))
    }.buttonStyle(PressButtonStyle()).accessibilityIdentifier("lesson.tools").sheet(isPresented:$open){LessonToolSheet(subject:subject,topic:topic,content:content,recallCards:recallCards)}}
}
private enum LessonToolPage:String,CaseIterable {case explore="Keşfet",cards="Hatırla",notes="Notlar"}
struct LessonToolSheet:View {
    let subject:String;let topic:String;let content:String
    let recallCards:[LessonRecallCard]
    @Environment(AppStore.self)private var store
    @Environment(\.dismiss)private var dismiss
    @Environment(\.peerReduceMotion)private var reduced
    @State private var page:LessonToolPage
    @State private var noteDraft=""
    @State private var noteSaved=false;@State private var noteBusy=false;@State private var confirmClose=false
    @State private var noteError:String?
    @State private var recallIndex=0;@State private var recallRevealed=false
    init(subject:String,topic:String,content:String,recallCards:[LessonRecallCard]=[]){
        self.subject=subject;self.topic=topic;self.content=content
        self.recallCards=recallCards
        var initial:LessonToolPage=LessonToolKind.forSubject(subject) == .notes ? .cards:.explore
        #if DEBUG
        if GalleryFixture.page=="lesson-tools-cards"{initial = .cards}
        if GalleryFixture.page=="lesson-tools-notes"{initial = .notes}
        #endif
        _page=State(initialValue:initial)
    }
    private var pages:[LessonToolPage]{LessonToolKind.forSubject(subject) == .notes ? [.cards,.notes]:LessonToolPage.allCases}
    var body:some View{NavigationStack{
        ScrollView{VStack(alignment:.leading,spacing:24){
            header
            HStack(spacing:4){ForEach(pages,id:\.self){item in Button{page=item}label:{Text(item.rawValue).font(.subheadline.weight(.semibold)).padding(.vertical,12).frame(maxWidth:.infinity).foregroundStyle(page==item ? Color.primary:Theme.secondaryText).background(page==item ? Color.white:Color.clear,in:RoundedRectangle(cornerRadius:13))}.buttonStyle(PressButtonStyle()).accessibilityAddTraits(page==item ? .isSelected:[]).accessibilityIdentifier("lesson.tool-tab."+String(describing:item))}}.padding(4).background(Color.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:17))
            Group{switch page{case .explore:exploration;case .cards:recallDeck;case .notes:LessonNotebook(subject:subject,topic:topic,text:$noteDraft,saved:$noteSaved,error:$noteError)}}.id(page).transition(.opacity)
            Text("Hazır olduğunda dersine kaldığın yerden devam edebilirsin.").font(.caption).foregroundStyle(Theme.secondaryText).fixedSize(horizontal:false,vertical:true).layoutAuditID("last.lesson-tool")
        }.padding(20)}.scrollDismissesKeyboard(.interactively).background(Theme.canvas)
        .navigationTitle("Ders araçları").navigationBarTitleDisplayMode(.inline)
        .toolbar{ToolbarItem(placement:.confirmationAction){Button{close()}label:{Image(systemName:"xmark").font(.system(size:13,weight:.semibold)).foregroundStyle(Theme.secondaryText).frame(width:32,height:32).background(Color.primary.opacity(0.05),in:Circle()).padding(6)}.buttonStyle(.plain).accessibilityLabel("Araçları kapat").disabled(noteBusy)};ToolbarItemGroup(placement:.keyboard){Spacer();Button("Klavyeyi kapat"){UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)}}}
        .safeAreaInset(edge:.bottom){BottomActionBar{if page == .notes{if let noteError{Text(noteError).font(.caption).foregroundStyle(.red).fixedSize(horizontal:false,vertical:true)};PrimaryButton(title:noteSaved ? "Kitaplığına kaydedildi":"Notumu kaydet",icon:noteSaved ? "checkmark":"bookmark",isLoading:noteBusy){Task{await saveNote()}}.disabled(noteDraft.trimmingCharacters(in:.whitespacesAndNewlines).count<10 || noteBusy || noteSaved).accessibilityIdentifier("lesson.note-save").layoutAuditID("action.lesson-tool")};Button{close()}label:{HStack{Image(systemName:"arrow.turn.up.left");Text("Derse dön").fontWeight(.semibold);Spacer();Text("Kaldığın yerden").font(.caption).foregroundStyle(Theme.secondaryText)}.font(.subheadline).foregroundStyle(Theme.blue).frame(maxWidth:.infinity,minHeight:44).contentShape(Rectangle())}.buttonStyle(PressButtonStyle()).accessibilityIdentifier("lesson.tool-done").disabled(noteBusy).layoutAuditID(page == .notes ? "return.lesson-tool":"action.lesson-tool")}}
        .interactiveDismissDisabled(noteBusy || hasDraft)
        .sheet(isPresented:$confirmClose){VStack(alignment:.leading,spacing:20){Text("Notun henüz kaydedilmedi").font(.title2.weight(.semibold));Text("Yazdıklarını kaydetmek için notlarına dönebilirsin.").font(.body).foregroundStyle(Theme.secondaryText);PrimaryButton(title:"Notuma dön",icon:"square.and.pencil"){confirmClose=false};Button("Kaydetmeden çık"){confirmClose=false;dismiss()}.font(.subheadline.weight(.semibold)).frame(maxWidth:.infinity,minHeight:48).foregroundStyle(Theme.secondaryText)}.padding(24).presentationDetents([.medium]).presentationDragIndicator(.visible)}
        .animation(reduced ? nil:PeerMotion.feedback,value:page)
        #if DEBUG
        .modifier(LayoutAuditProbe())
        #endif
    }}
    private var hasDraft:Bool{!noteSaved && !noteDraft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}
    private func saveNote() async{guard !noteBusy,!noteSaved else{return};noteBusy=true;noteError=nil;defer{noteBusy=false};if store.isScreenshotPreview{noteSaved=true;return};do{let _:LearningSummary=try await store.socialRequest("POST","/learning/notes",body:APIClient.encoder.encode(["title":String(topic.prefix(120)),"topic":String(topic.prefix(120)),"subject":subject,"text":noteDraft]));noteSaved=true}catch is CancellationError{}catch{noteError=error.localizedDescription}}
    private func close(){guard !noteBusy else{return};UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil);if hasDraft{confirmClose=true}else{dismiss()}}
    private var header:some View{HStack(alignment:.center,spacing:12){PipImage(size:48,pose:page == .notes ? .writing:LessonToolKind.forSubject(subject) == .pronunciation ? .music:.reading).background(Theme.canvas).compositingGroup().accessibilityHidden(true);VStack(alignment:.leading,spacing:4){Text(subject+" · Küçük bir keşif").font(.caption.weight(.medium)).foregroundStyle(Theme.secondaryText);Text(topic).font(.headline).fixedSize(horizontal:false,vertical:true)}}.frame(maxWidth:.infinity,alignment:.leading)}
    private var recallDeck:some View{LessonRecallDeck(cards:recallCards.isEmpty ? LessonRecallCard.cards(for:subject,topic:topic):recallCards,index:$recallIndex,revealed:$recallRevealed)}
    @ViewBuilder private var exploration:some View{switch LessonToolKind.forSubject(subject){case .graph:LessonGraphLab(content:content);case .units:LessonUnitLab();case .elements:LessonElementLab();case .pronunciation:LessonPronunciationLab(subject:subject);case .notes:recallDeck}}
}
private struct LessonToolPanel<Content:View>:View {
    @ViewBuilder var content:Content
    var body:some View{content.padding(20).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:22,style:.continuous)).overlay(RoundedRectangle(cornerRadius:22).strokeBorder(Color.primary.opacity(0.045)))}
}

enum LessonGraphAnalysis {
    static func roots(a:Double,b:Double,c:Double)->[Double]{
        guard a.isFinite,b.isFinite,c.isFinite else{return []}
        if a==0{return b==0 ? []:[-c/b]}
        let delta=b*b-4*a*c;guard delta>=0 else{return []}
        if delta==0{return [-b/(2*a)]}
        return [(-b-sqrt(delta))/(2*a),(-b+sqrt(delta))/(2*a)].sorted()
    }
    static func equation(a:Int,b:Int,c:Int)->String{
        var terms:[String]=[]
        for (value,suffix) in [(a,"x^{2}"),(b,"x"),(c,"")] where value != 0{
            let number=abs(value)==1 && !suffix.isEmpty ? "":String(abs(value))
            terms.append((value<0 ? "-":terms.isEmpty ? "":"+")+number+suffix)
        }
        return "y="+(terms.isEmpty ? "0":terms.joined())
    }
}
struct LessonGraphLab:View {
    let content:String
    @State private var desmos=false;@State private var copied:String?
    @State private var a=1;@State private var b=0;@State private var c=0
    private var roots:[Double]{LessonGraphAnalysis.roots(a:Double(a),b:Double(b),c:Double(c))}
    private func number(_ value:Double)->String{(abs(value)<1e-9 ? 0:value).formatted(.number.precision(.fractionLength(0...2)))}
    var body:some View{VStack(alignment:.leading,spacing:20){
        LessonToolPanel{VStack(alignment:.leading,spacing:16){
            HStack{Text("Bir değişiklik. Yeni bir eğri.").font(.headline);Spacer();Image(systemName:"chart.xyaxis.line").foregroundStyle(Theme.blue)}
            Text("Bir örnek seç veya katsayılarla oyna. Mavi noktalar grafiğin x eksenini kestiği yerleri gösterir.").font(.subheadline).foregroundStyle(Theme.secondaryText)
            presets
            LessonEquation(LessonGraphAnalysis.equation(a:a,b:b,c:c))
            QuadraticPlot(a:Double(a),b:Double(b),c:Double(c)).frame(height:212).accessibilityLabel("Fonksiyon grafiği").accessibilityValue("a \(a), b \(b), c \(c)")
            HStack(alignment:.top,spacing:10){Image(systemName:"lightbulb").foregroundStyle(Theme.blue);Text(insight).accessibilityIdentifier("lesson.graph-insight").font(.subheadline).fixedSize(horizontal:false,vertical:true)}.padding(12).frame(maxWidth:.infinity,alignment:.leading).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:12))
        }}
        LessonToolPanel{VStack(alignment:.leading,spacing:8){Text("Bir katsayıyı değiştir").font(.headline).padding(.bottom,4);coefficient("a","Eğrinin yönü ve açıklığı",value:$a);Divider();coefficient("b","Yatay konum ve eğim etkisi",value:$b);Divider();coefficient("c","Y eksenini kestiği değer",value:$c)}}
        if !LessonNotation.equations(content).isEmpty{AppDisclosure("Dersteki denklemler"){VStack(spacing:16){ForEach(LessonNotation.equations(content),id:\.self){equation in VStack(alignment:.leading,spacing:8){LessonEquation(equation);Button{UIPasteboard.general.string=equation;copied=equation}label:{Label(copied==equation ? "Kopyalandı":"Denklemi kopyala",systemImage:copied==equation ? "checkmark":"doc.on.doc").font(.subheadline.weight(.medium)).frame(minHeight:44)}.buttonStyle(.plain)}.frame(maxWidth:.infinity,alignment:.leading)}}}}
        Button{desmos=true}label:{HStack(spacing:12){Image(systemName:"function").font(.title3).foregroundStyle(Theme.blue);VStack(alignment:.leading,spacing:4){Text("Desmos’ta devam et").font(.subheadline.weight(.semibold));Text("Başka denklemleri çiz · İnternet gerekir").font(.caption).foregroundStyle(Theme.secondaryText)};Spacer();Image(systemName:"arrow.up.right").font(.subheadline)}.padding(18).foregroundStyle(.primary).background(.white,in:RoundedRectangle(cornerRadius:18))}.buttonStyle(PressButtonStyle()).accessibilityIdentifier("lesson.desmos")
        Text("İstersen bir denklemi kopyalayıp Desmos’a yapıştır. Hesap ve ders verilerin otomatik gönderilmez.").font(.caption).foregroundStyle(Theme.secondaryText)
    }.sheet(isPresented:$desmos){LessonDesmosBrowser().ignoresSafeArea(edges:.bottom)}.sensoryFeedback(.success,trigger:copied)}
    private var presets:some View{ScrollView(.horizontal,showsIndicators:false){HStack(spacing:8){preset("Parabol",1,0,0);preset("İki kök",1,-1,-2);preset("Doğru",0,1,0)}}}
    private func preset(_ title:String,_ x:Int,_ y:Int,_ z:Int)->some View{let selected=a==x && b==y && c==z;return Button{a=x;b=y;c=z}label:{Text(title).font(.subheadline.weight(.medium)).padding(.horizontal,14).frame(minHeight:40).foregroundStyle(selected ? Theme.blue:Color.primary).background(selected ? Theme.accentSurface:Theme.canvas,in:RoundedRectangle(cornerRadius:12))}.buttonStyle(PressButtonStyle()).accessibilityAddTraits(selected ? .isSelected:[]).accessibilityIdentifier("lesson.graph-preset."+title)}
    private func coefficient(_ title:String,_ detail:String,value:Binding<Int>)->some View{HStack(spacing:12){VStack(alignment:.leading,spacing:3){Text(title).font(.headline);Text(detail).font(.caption).foregroundStyle(Theme.secondaryText)};Spacer(minLength:4);HStack(spacing:4){Button{value.wrappedValue-=1}label:{Image(systemName:"minus").frame(width:44,height:44)}.disabled(value.wrappedValue<=(-5)).accessibilityLabel(title+" azalt");Text("\(value.wrappedValue)").font(.headline).monospacedDigit().frame(minWidth:26);Button{value.wrappedValue+=1}label:{Image(systemName:"plus").frame(width:44,height:44)}.disabled(value.wrappedValue>=5).accessibilityLabel(title+" artır")}.buttonStyle(PressButtonStyle()).background(Theme.canvas,in:RoundedRectangle(cornerRadius:13))}.padding(.vertical,4)}
    private var insight:String{
        if a==0,b==0{return c==0 ? "Bu grafik x ekseninin üzerindedir. Her x değeri için y = 0 olur.":"Sabit fonksiyon. x değişse de y aynı kalır."}
        if a==0{return "Bu bir doğru. x eksenini x = "+number(roots[0])+" noktasında keser."}
        if roots.isEmpty{return "Bu eğri x eksenini kesmiyor. Denklemin gerçek kökü yok."}
        if roots.count==1{return "Eğri x eksenine x = "+number(roots[0])+" noktasında dokunur. Bu bir çift köktür."}
        return "İki gerçek kök var: "+roots.map(number).joined(separator:" ve ")+". c değerini değiştirince ne oluyor?"
    }
}
private struct QuadraticPlot:View {
    let a:Double;let b:Double;let c:Double
    var body:some View{Canvas{context,size in
        let margin:CGFloat=24,w=size.width-2*margin,h=size.height-2*margin
        func point(_ x:Double,_ y:Double)->CGPoint{CGPoint(x:margin+(x+5)/10*w,y:margin+(15-y)/30*h)}
        var grid=Path();for x in -5...5{grid.move(to:point(Double(x),-15));grid.addLine(to:point(Double(x),15))};for y in stride(from:-15,through:15,by:5){grid.move(to:point(-5,Double(y)));grid.addLine(to:point(5,Double(y)))}
        context.stroke(grid,with:.color(.gray.opacity(0.12)),lineWidth:1)
        var axes=Path();axes.move(to:point(-5,0));axes.addLine(to:point(5,0));axes.move(to:point(0,-15));axes.addLine(to:point(0,15));context.stroke(axes,with:.color(.secondary.opacity(0.6)),lineWidth:1)
        for x in [-4,0,4]{context.draw(Text("\(x)").font(.system(size:10,design:.monospaced)).foregroundColor(.secondary),at:CGPoint(x:point(Double(x),0).x,y:size.height-10))}
        var plot=context;plot.clip(to:Path(CGRect(x:margin,y:margin,width:w,height:h)))
        var curve=Path();for i in 0...250{let x=Double(i)/25-5,p=point(x,a*x*x+b*x+c);if i==0{curve.move(to:p)}else{curve.addLine(to:p)}}
        plot.stroke(curve,with:.color(Theme.blue),style:StrokeStyle(lineWidth:2.5,lineCap:.round,lineJoin:.round))
        for root in LessonGraphAnalysis.roots(a:a,b:b,c:c) where (-5...5).contains(root){let p=point(root,0),circle=Path(ellipseIn:CGRect(x:p.x-4,y:p.y-4,width:8,height:8));context.fill(circle,with:.color(.white));context.stroke(circle,with:.color(Theme.blue),lineWidth:2)}
    }.background(Theme.canvas.opacity(0.6),in:RoundedRectangle(cornerRadius:14))}}
private struct LessonDesmosBrowser:UIViewControllerRepresentable {
    func makeUIViewController(context:Context)->SFSafariViewController{SFSafariViewController(url:URL(string:"https://www.desmos.com/calculator")!)}
    func updateUIViewController(_ controller:SFSafariViewController,context:Context){}
}

enum LessonUnits {
    struct Unit:Identifiable {let id:String;let label:String;let factor:Double;var offset:Double=0}
    static let categories=["Uzunluk","Zaman","Kütle","Hız","Sıcaklık"]
    static func units(_ category:String)->[Unit]{switch category{
    case "Zaman":return [.init(id:"s",label:"Saniye",factor:1),.init(id:"min",label:"Dakika",factor:60),.init(id:"h",label:"Saat",factor:3600)]
    case "Kütle":return [.init(id:"kg",label:"Kilogram",factor:1),.init(id:"g",label:"Gram",factor:0.001),.init(id:"mg",label:"Miligram",factor:0.000001)]
    case "Hız":return [.init(id:"m/s",label:"Metre / saniye",factor:1),.init(id:"km/h",label:"Kilometre / saat",factor:1/3.6)]
    case "Sıcaklık":return [.init(id:"K",label:"Kelvin",factor:1),.init(id:"°C",label:"Celsius",factor:1,offset:273.15),.init(id:"°F",label:"Fahrenheit",factor:5/9,offset:255.3722222222)]
    default:return [.init(id:"m",label:"Metre",factor:1),.init(id:"cm",label:"Santimetre",factor:0.01),.init(id:"mm",label:"Milimetre",factor:0.001),.init(id:"km",label:"Kilometre",factor:1000)]}}
    static func convert(_ value:Double,from:Unit,to:Unit)->Double?{let base=value*from.factor+from.offset;guard value.isFinite,base.isFinite else{return nil};let result=(base-to.offset)/to.factor;return result.isFinite ? result:nil}
}
struct LessonUnitLab:View {
    @State private var category="Uzunluk";@State private var input="100";@State private var source="cm";@State private var target="m";@State private var copied=false
    private var units:[LessonUnits.Unit]{LessonUnits.units(category)}
    private var result:Double?{guard let value=Double(input.replacingOccurrences(of:",",with:".")),let from=units.first(where:{$0.id==source}),let to=units.first(where:{$0.id==target}) else{return nil};if category=="Sıcaklık",value*from.factor+from.offset < -0.000001{return nil};return LessonUnits.convert(value,from:from,to:to)}
    private var resultText:String{guard let result else{return "— "+target};let number=(abs(result)>=1e9 || (result != 0 && abs(result)<1e-6)) ? result.formatted(.number.notation(.scientific).precision(.significantDigits(1...8))):result.formatted(.number.precision(.significantDigits(1...8)));return number+" "+target}
    var body:some View{VStack(alignment:.leading,spacing:20){
        LessonToolPanel{VStack(alignment:.leading,spacing:12){
            Text("Değerini yaz").font(.caption).foregroundStyle(Theme.secondaryText)
            HStack(spacing:12){TextField("Bir sayı yaz",text:$input).keyboardType(.numbersAndPunctuation).font(.title2.weight(.medium)).monospacedDigit().accessibilityLabel("Dönüştürülecek değer").accessibilityIdentifier("lesson.unit-value");Text(source).font(.subheadline.weight(.medium)).foregroundStyle(Theme.secondaryText)}.padding(16).background(Theme.canvas,in:RoundedRectangle(cornerRadius:16))
            Divider()
            HStack{Text("Sonuç").font(.subheadline).foregroundStyle(Theme.secondaryText);Spacer();if result != nil{Button{UIPasteboard.general.string=resultText;copied=true}label:{Image(systemName:copied ? "checkmark":"doc.on.doc").frame(width:44,height:44)}.accessibilityLabel(copied ? "Sonuç kopyalandı":"Sonucu kopyala")}}
            Text(resultText).font(.largeTitle.weight(.semibold)).monospacedDigit().accessibilityIdentifier("lesson.unit-result")
            if result != nil{Text(input+" "+source+" = "+resultText).font(.subheadline).foregroundStyle(Theme.secondaryText)}
            else{Label(validationMessage,systemImage:"info.circle").font(.subheadline).foregroundStyle(Theme.secondaryText)}
        }}
        LessonToolPanel{VStack(alignment:.leading,spacing:16){
            Text("Birimi seç").font(.headline)
            AppChoiceField("Neyi dönüştürelim?",selection:$category,options:LessonUnits.categories)

            AppChoiceField("Bu birimden",selection:$source,options:units.map(\.id),label:{unitName($0)})
            HStack{Rectangle().fill(Color.primary.opacity(0.07)).frame(height:1);Button{let value=result,old=source;source=target;target=old;if let value{input=String(value)};copied=false}label:{Label("Yer değiştir",systemImage:"arrow.up.arrow.down").font(.caption.weight(.semibold)).frame(minHeight:44).contentShape(Rectangle())}.buttonStyle(PressButtonStyle()).accessibilityIdentifier("lesson.unit-swap");Rectangle().fill(Color.primary.opacity(0.07)).frame(height:1)}
            AppChoiceField("Bu birime",selection:$target,options:units.map(\.id),label:{unitName($0)})
        }}
        AppDisclosure("Dönüşümün arkasındaki fikir"){VStack(alignment:.leading,spacing:12){LessonEquation(reference);Text(category=="Sıcaklık" ? "Sıcaklık ölçekleri farklı başlangıç noktaları kullanır. Bu yüzden sadece çarpmak her zaman yeterli olmaz.":"Birimi değiştirdiğinde miktar değişmez. Daha küçük birimlerle saydığında daha büyük bir sayı elde edersin.").font(.subheadline).foregroundStyle(Theme.secondaryText)}}
    }.onChange(of:category){_,_ in let values=units;source=values[0].id;target=values[1].id;copied=false}.onChange(of:input){_,v in if v.count>40{input=String(v.prefix(40))};copied=false}.onChange(of:target){_,_ in copied=false}.onChange(of:source){_,_ in copied=false}}
    private var validationMessage:String{guard let value=Double(input.replacingOccurrences(of:",",with:".")) else{return "Bir sayı yaz. Ondalıklar için virgül veya nokta kullanabilirsin."};if !value.isFinite{return "Bu sayı çok büyük. Daha küçük bir değerle dene."};return category=="Sıcaklık" ? "Mutlak sıfırın altında bir sıcaklık olamaz. Değerini kontrol et.":"Bu dönüşümün sonucu çok büyük. Daha küçük bir değerle dene."}
    private func unitName(_ id:String)->String{id+" · "+(units.first{$0.id==id}?.label ?? id)}
    private var reference:String{category=="Hız" ? #"v=\frac{\Delta x}{\Delta t}"#:category=="Sıcaklık" ? #"T_{K}=T_{C}+273.15"#:category=="Zaman" ? #"1\,\mathrm{h}=3600\,\mathrm{s}"#:category=="Kütle" ? #"1\,\mathrm{kg}=1000\,\mathrm{g}"#:#"1\,\mathrm{m}=100\,\mathrm{cm}"#}
}

struct LessonChemicalElement:Identifiable {
    let id:Int;let symbol:String;let name:String
    static let all:[Self]=[("H","Hidrojen"),("He","Helyum"),("Li","Lityum"),("Be","Berilyum"),("B","Bor"),("C","Karbon"),("N","Azot"),("O","Oksijen"),("F","Flor"),("Ne","Neon"),("Na","Sodyum"),("Mg","Magnezyum"),("Al","Alüminyum"),("Si","Silisyum"),("P","Fosfor"),("S","Kükürt"),("Cl","Klor"),("Ar","Argon"),("K","Potasyum"),("Ca","Kalsiyum")].enumerated().map{Self(id:$0.offset+1,symbol:$0.element.0,name:$0.element.1)}
    static func matching(_ query:String)->[Self]{all.filter{query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.symbol.localizedCaseInsensitiveContains(query) || String($0.id)==query}}
}
struct LessonElementLab:View {
    @State private var selected=1;@State private var query=""
    private var element:LessonChemicalElement{LessonChemicalElement.all[selected-1]}
    var body:some View{VStack(alignment:.leading,spacing:20){
        LessonToolPanel{VStack(alignment:.leading,spacing:16){Text("Küçük semboller, büyük anlamlar.").font(.headline);Text("İlk 20 elementten birini seç. Adıyla, sembolüyle veya atom numarasıyla arayabilirsin.").font(.subheadline).foregroundStyle(Theme.secondaryText);AppSearchField(placeholder:"Element ara",text:$query).accessibilityIdentifier("lesson.element-search")
            if LessonChemicalElement.matching(query).isEmpty{VStack(spacing:12){Image(systemName:"magnifyingglass").font(.title2).foregroundStyle(Theme.secondaryText);Text("Bu aramada bir element yok").font(.subheadline.weight(.medium));Button("Aramayı temizle"){query=""}.frame(minHeight:44)}.frame(maxWidth:.infinity).padding(.vertical,16)}
            else{LazyVGrid(columns:[GridItem(.adaptive(minimum:64))],spacing:8){ForEach(LessonChemicalElement.matching(query)){item in Button{selected=item.id}label:{VStack(spacing:4){Text("\(item.id)").font(.caption2);Text(item.symbol).font(.title3.weight(.semibold))}.frame(maxWidth:.infinity,minHeight:64).foregroundStyle(selected==item.id ? .white:.primary).background(selected==item.id ? Theme.blue:Theme.canvas,in:RoundedRectangle(cornerRadius:13))}.buttonStyle(PressButtonStyle()).accessibilityLabel(item.name+", atom numarası \(item.id)").accessibilityIdentifier("lesson.element."+item.symbol).accessibilityAddTraits(selected==item.id ? .isSelected:[])}}}
        }}
        LessonToolPanel{HStack(alignment:.center,spacing:20){Text(element.symbol).font(.system(size:40,weight:.medium)).foregroundStyle(Theme.blue).frame(minWidth:64);VStack(alignment:.leading,spacing:6){Text(element.name).font(.title3.weight(.semibold));Text("Atom numarası \(element.id)").font(.subheadline).foregroundStyle(Theme.secondaryText);Text("Nötr atom: \(element.id) proton, \(element.id) elektron").font(.caption).foregroundStyle(Theme.secondaryText).fixedSize(horizontal:false,vertical:true)}}}
        AppDisclosure("Katsayı ile alt indis farklıdır"){VStack(alignment:.leading,spacing:12){LessonEquation(#"2\mathrm{H}_{2}+\mathrm{O}_{2}\rightarrow2\mathrm{H}_{2}\mathrm{O}"#);Text("H₂O içindeki 2, bir molekülde iki hidrojen atomu olduğunu söyler. Baştaki 2 ise iki su molekülü demektir. Bu ayrım denklemi denkleştirirken çok işine yarar.").font(.subheadline).foregroundStyle(Theme.secondaryText)}}
    }.sensoryFeedback(.selection,trigger:selected)}
}

@MainActor private final class LessonSpeech:NSObject,ObservableObject,AVSpeechSynthesizerDelegate {
    @Published private(set)var speaking=false
    private let synthesizer=AVSpeechSynthesizer()
    override init(){super.init();synthesizer.delegate=self}
    func speak(_ text:String,language:String,slow:Bool){synthesizer.stopSpeaking(at:.immediate);let phrase=AVSpeechUtterance(string:String(text.prefix(600)));phrase.voice=AVSpeechSynthesisVoice(language:language);phrase.rate=slow ? 0.32:AVSpeechUtteranceDefaultSpeechRate;speaking=true;synthesizer.speak(phrase)}
    func stop(){synthesizer.stopSpeaking(at:.immediate);speaking=false}
    nonisolated func speechSynthesizer(_ synthesizer:AVSpeechSynthesizer,didFinish utterance:AVSpeechUtterance){Task{@MainActor [weak self] in self?.speaking=false}}
}
struct LessonPronunciationLab:View {
    let subject:String
    @State private var phrase="";@State private var slow=false
    @StateObject private var speech=LessonSpeech()
    private var language:String{subject=="Fransızca" ? "fr-FR":subject=="Türkçe" ? "tr-TR":"en-US"}
    private var examples:[String]{subject=="Fransızca" ? ["Bonjour, comment allez-vous ?","Pourriez-vous répéter, s’il vous plaît ?"]:subject=="Türkçe" ? ["Bir örnek daha anlatabilir misin?","Birlikte çalışınca daha iyi anlıyorum."]:["Could you explain that again, please?","I learn better when we practise together."]}
    var body:some View{VStack(alignment:.leading,spacing:20){
        LessonToolPanel{VStack(alignment:.leading,spacing:16){Text("Önce dinle. Sonra sen söyle.").font(.headline);Text("Bir cümle seç veya kendi cümleni yaz. Acele etmeden tekrar et.").font(.subheadline).foregroundStyle(Theme.secondaryText);ForEach(examples,id:\.self){example in Button{speech.stop();phrase=example}label:{HStack(alignment:.top,spacing:10){Image(systemName:"text.quote").foregroundStyle(Theme.blue);Text(example).multilineTextAlignment(.leading);Spacer(minLength:0)}.font(.subheadline).padding(12).frame(maxWidth:.infinity,alignment:.leading).background(Theme.canvas,in:RoundedRectangle(cornerRadius:13))}.buttonStyle(PressButtonStyle())}}}
        LessonToolPanel{VStack(alignment:.leading,spacing:16){AppTextEditor(text:$phrase).frame(minHeight:124).accessibilityLabel("Telaffuz edilecek cümle");AppChoiceField("Dinleme hızı",selection:$slow,options:[false,true],segments:true,label:{$0 ? "Yavaş":"Normal"});Button{if speech.speaking{speech.stop()}else{speech.speak(phrase,language:language,slow:slow)}}label:{HStack(spacing:12){Image(systemName:speech.speaking ? "stop.fill":"play.fill").font(.title3);Text(speech.speaking ? "Durdur":"Cümleyi dinle").font(.headline)}.frame(maxWidth:.infinity,minHeight:52).foregroundStyle(Theme.blue).background(Theme.accentSurface,in:RoundedRectangle(cornerRadius:16))}.buttonStyle(PressButtonStyle()).disabled(phrase.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty).accessibilityIdentifier("lesson.listen")}}
        Label("Cihazındaki sesler kullanılır. Mikrofonun açılmaz; sesin kaydedilmez.",systemImage:"speaker.wave.2").font(.caption).foregroundStyle(Theme.secondaryText)
    }.onAppear{if phrase.isEmpty{phrase=examples[0]}}.onChange(of:phrase){_,v in if v.count>600{phrase=String(v.prefix(600))}}.onDisappear{speech.stop()}}
}

struct LessonRecallCard {
    let question:String;let answer:String
    static func cards(for subject:String,topic:String="")->[Self]{
        if subject=="Matematik",!["ikinci derece","parabol","diskriminant"].contains(where:{topic.localizedCaseInsensitiveContains($0)}){
            if topic.localizedCaseInsensitiveContains("fonksiyon"){return [.init(question:"f(3) ifadesi f ile 3 sayısının çarpımı mıdır?",answer:"Hayır. Parantezdeki 3 girdidir. Kuralın içindeki x yerine 3 yazarsın."),.init(question:"Bir fonksiyonda neden aynı girdinin tek bir çıktısı olmalıdır?",answer:"Fonksiyonun kuralı her girdiye tek bir çıktı atar. Aynı girdi için iki farklı çıktı varsa bu ilişki fonksiyon değildir."),.init(question:"f(x)=2x+1 için f(3) değerini hangi sırayla hesaplarsın?",answer:#"Önce yerine koy, sonra işlem sırasını uygula: $$f(3)=2\times3+1=7$$"#)]}
            return cards(for:"Genel")
        }
        switch subject{
        case "Matematik":return [.init(question:"Bir parabol x eksenini iki farklı noktada kesiyorsa diskriminantın işareti nedir?",answer:#"İki farklı gerçek kök için $\Delta=b^{2}-4ac>0$ olur."#),.init(question:"y = ax² + bx + c içinde c neyi gösterir?",answer:#"$x=0$ yazınca $y=c$ bulursun. Grafik y eksenini $(0,c)$ noktasında keser."#),.init(question:"Bir kesri bölerken kesrin paydasının neden sıfır olmaması gerekir?",answer:"Bölme, çarpmanın tersidir. Sıfırla çarparak sıfırdan farklı bir sayıya ulaşamazsın; bu yüzden sıfıra bölme tanımlı değildir.")]
        case "Fizik":return [.init(question:"72 km/h hızını m/s’ye çevirirken ne yaparsın?",answer:#"Kilometreyi metreye, saati saniyeye dönüştür: $$72\times\frac{1000}{3600}=20\,\mathrm{m/s}$$"#),.init(question:"0 °C neden 0 K değildir?",answer:#"Ölçeklerin başlangıç noktaları farklıdır: $$T_{K}=T_{C}+273.15$$ Bu yüzden 0 °C, 273.15 K olur."#),.init(question:"Bir cismin hızı sabitse, aynı sürede aldığı yol nasıl değişir?",answer:#"Eşit zaman aralıklarında eşit yol alır: $$\Delta x=v\,\Delta t$$"#)]
        case "Kimya":return [.init(question:"H₂O içindeki küçük 2 neyi sayar?",answer:"Tek bir su molekülündeki hidrojen atomlarını sayar. Oksijenin alt indisi yazılmamışsa 1 kabul edilir."),.init(question:"2H₂O ifadesinde toplam kaç atom vardır?",answer:"İki molekülün her birinde 2 hidrojen ve 1 oksijen vardır. Toplam 4 hidrojen + 2 oksijen = 6 atom."),.init(question:"Nötr bir atomun atom numarası 8 ise kaç elektronu vardır?",answer:"Atom numarası proton sayısıdır. Nötr atomda elektron ve proton sayıları eşit olduğu için 8 elektronu vardır.")]
        case "İngilizce":return [.init(question:"Birinden söylediğini nazikçe tekrar etmesini nasıl istersin?",answer:"Could you repeat that, please? Daha yavaş konuşmasını istemek için: Could you speak more slowly, please?"),.init(question:"I learn ile I am learning arasındaki fark nedir?",answer:"I learn genel bir alışkanlığı anlatır. I am learning şimdi devam eden bir öğrenme sürecini anlatır."),.init(question:"Yeni öğrendiğin bir sözcüğü nasıl daha iyi hatırlarsın?",answer:"Sözcüğü tek başına tekrar etmek yerine senin için anlamlı bir cümlede kullan. Ertesi gün cümleyi bakmadan yeniden kur.")]
        default:return [.init(question:"Az önce öğrendiğin fikri bir arkadaşına tek cümleyle nasıl açıklarsın?",answer:"Önce ana fikri söyle, sonra küçük bir örnek ver. Açıklarken takıldığın yer, tekrar bakman gereken noktayı gösterir."),.init(question:"Bu bilgiyi hangi yeni durumda kullanabilirsin?",answer:"Dersteki örnekten bir ayrıntıyı değiştir. Aynı yaklaşım hâlâ çalışıyor mu? Nedenini kendi cümlelerinle açıkla."),.init(question:"Bir sonraki çalışmanda ilk neyi hatırlamak istersin?",answer:"En önemli bağlantıyı ve hâlâ merak ettiğin bir soruyu not al. Sonraki çalışmaya bu soruyu cevaplayarak başla.")]
        }
    }
}
private struct LessonRecallDeck:View {
    let cards:[LessonRecallCard]
    @Binding var index:Int;@Binding var revealed:Bool
    @Environment(\.peerReduceMotion)private var reduced
    var body:some View{VStack(alignment:.leading,spacing:20){
        HStack{VStack(alignment:.leading,spacing:4){Text("Bir dakika, kendini yokla.").font(.headline);Text("Önce düşün. Sonra açıklamayı aç.").font(.subheadline).foregroundStyle(Theme.secondaryText)};Spacer();Text("\(index+1)/\(cards.count)").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.blue)}
        AppProgress(value:Double(index+1),total:Double(cards.count)).tint(Theme.blue)
        LessonToolPanel{VStack(alignment:.leading,spacing:20){Image(systemName:revealed ? "lightbulb":"rectangle.on.rectangle").font(.title2).foregroundStyle(Theme.blue).accessibilityHidden(true);LessonRichText(cards[index].question).font(.title3.weight(.medium));if revealed{Divider();LessonRichText(cards[index].answer).font(.body).accessibilityIdentifier("lesson.card-answer").transition(.opacity)}else{Text("Cevabı sesli söyle veya zihninde bir örnek kur.").font(.subheadline).foregroundStyle(Theme.secondaryText)};Button(revealed ? (index==cards.count-1 ? "Baştan hatırla":"Sonraki kart"):"Açıklamayı gör"){if revealed{index=(index+1)%cards.count;revealed=false}else{revealed=true}}.buttonStyle(AppActionStyle(prominent:true)).accessibilityIdentifier("lesson.card-reveal")}.frame(minHeight:220,alignment:.topLeading)}
        Text("Bu kartlar kısa bir hatırlama alanıdır. Dersin kontrol sorularını ayrıca tamamlayabilirsin.").font(.caption).foregroundStyle(Theme.secondaryText)
    }.animation(reduced ? nil:PeerMotion.feedback,value:revealed).sensoryFeedback(.selection,trigger:index)}
}

struct LessonNotebook:View {
    let subject:String;let topic:String
    @Binding var text:String
    @Binding var saved:Bool;@Binding var error:String?
    var body:some View{LessonToolPanel{VStack(alignment:.leading,spacing:16){
        HStack(spacing:12){Image(systemName:"square.and.pencil").foregroundStyle(Theme.blue);Text("Kendi cümlelerin daha kalıcı.").font(.headline)}
        Text("Bir bağlantı, küçük bir örnek veya hâlâ merak ettiğin bir soruyu yaz.").font(.subheadline).foregroundStyle(Theme.secondaryText)
        if text.isEmpty{Button("Bir başlangıç cümlesi ekle"){text="Bugün şunu anladım: \n\nKendi örneğim: \n\nMerak ettiğim soru: "}.font(.subheadline.weight(.medium)).frame(minHeight:44)}
        AppTextEditor(text:$text).frame(minHeight:220).accessibilityLabel("Ders notun").accessibilityIdentifier("lesson.note-text")
        HStack{Text("Yalnızca sana ait").font(.caption).foregroundStyle(Theme.secondaryText);Spacer();Text("\(text.count)/6000").font(.caption).monospacedDigit().foregroundStyle(Theme.secondaryText)}
        if saved{Label("Notunu kitaplığında tekrar açabilirsin.",systemImage:"checkmark.circle").font(.subheadline).foregroundStyle(Theme.blue).accessibilityIdentifier("lesson.note-saved")}
    }}.onChange(of:text){_,v in if v.count>6000{text=String(v.prefix(6000))};saved=false;error=nil}}
}
