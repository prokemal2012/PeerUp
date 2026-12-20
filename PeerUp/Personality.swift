import SwiftUI
import ImageIO

struct PipIllustration:View {
    var size:CGFloat=120
    var pose:PipPose = .hello
    var body:some View {PipImage(size:size,pose:pose)}
}
struct BadgeDefinition:Identifiable {
    var id:String;var title:String;var detail:String;var color:Color;var glyph:Int
    var artwork:String{switch id{case "spark":return "flame";case "bridge":return "bridge";case "constellation":return "star";case "beacon":return "graduation";case "mentor":return "team";case "explorer":return "rocket";case "rhythm":return "calendar";case "hello":return "shield";case "first-flight":return "book";default:return "target"}}
    static let all:[BadgeDefinition]=[
        .init(id:"spark",title:"İlk Kıvılcım",detail:"İlk çalışma adımını tamamla.",color:Theme.amber,glyph:0),
        .init(id:"bridge",title:"İlk Köprü",detail:"İlk onaylı oturumunu tamamla.",color:Theme.blue,glyph:1),
        .init(id:"constellation",title:"Takımyıldız",detail:"Beş oturumu tamamla.",color:Theme.sage,glyph:2),
        .init(id:"beacon",title:"Yol Gösterici",detail:"Eğitmen başvurun onaylansın.",color:Theme.amber,glyph:3),
        .init(id:"mentor",title:"Kanat Veren",detail:"Eğitmen olarak ilk oturumunu tamamla.",color:Theme.blue,glyph:4),
        .init(id:"explorer",title:"Kaşif",detail:"Üç farklı derste oturum tamamla.",color:Theme.sage,glyph:5),
        .init(id:"rhythm",title:"Ritmini Bul",detail:"Bir haftada kişisel oturum hedefine ulaş.",color:Theme.amber,glyph:6),
        .init(id:"hello",title:"İşte Ben",detail:"Profiline bir fotoğraf ve biyografi ekle.",color:Theme.blue,glyph:7),
        .init(id:"first-flight",title:"İlk Uçuş",detail:"Öğrenme yolunda ilk dersi başarıyla tamamla.",color:Color(red:0.73,green:0.44,blue:0.20),glyph:8),
        .init(id:"pathfinder",title:"Yolunu Çiz",detail:"Öğrenme yolundaki bir bölümü tamamla.",color:Color(red:0.88,green:0.64,blue:0.10),glyph:9)]
}
// Atlas frames are decoded and cropped once; scrolling does not crop image data.
enum LearningArtCache {
    static let badges=frames("AchievementBadges",columns:5,rows:2)
    static let roads=frames("RoadWorlds",columns:3,rows:2)
    static let banners=frames("ProfileBanners",columns:2,rows:5)
    private static func frames(_ name:String,columns:Int,rows:Int)->[UIImage] {
        guard let cg=BundledArtwork.image(name)?.cgImage else{return []}
        return (0..<(columns*rows)).compactMap { i in
            let x=cg.width*(i%columns)/columns,y=cg.height*(i/columns)/rows
            let nextX=cg.width*((i%columns)+1)/columns,nextY=cg.height*((i/columns)+1)/rows
            return cg.cropping(to:CGRect(x:x,y:y,width:nextX-x,height:nextY-y)).map{UIImage(cgImage:$0)}
        }
    }
}
struct BadgeMark:View {
    let definition:BadgeDefinition;var size:CGFloat=64;var earned=true
    var body:some View {
        Group {if let image=VisualAssetCache.image("badge-"+definition.artwork){
            Image(uiImage:image).resizable().interpolation(.high).scaledToFit().blendMode(.multiply)
        }else if LearningArtCache.badges.indices.contains(definition.glyph) {
            Image(uiImage:LearningArtCache.badges[definition.glyph]).resizable().scaledToFit()
        }else{Image(systemName:"seal.fill").resizable().scaledToFit().foregroundStyle(Theme.blue)}}
        .saturation(earned ? 1:0).opacity(earned ? 1:0.35).frame(width:size,height:size)
        .accessibilityLabel(definition.title+(earned ? ", kazanıldı":", kilitli"))
    }
}
struct MemberPhoto:View {
    @Environment(AppStore.self)private var store
    var id:String?
    var name:String="P"
    var size:CGFloat=52
    var circle=true
    @Environment(\.displayScale)private var displayScale
    @State private var image:UIImage?
    var body:some View {Group{if let image{Image(uiImage:image).resizable().scaledToFill()}else{Text(String(name.prefix(1))).font(.system(size:size*0.4,weight:.semibold)).frame(maxWidth:.infinity,maxHeight:.infinity).background(Color(uiColor:.tertiarySystemFill))}}.frame(width:size,height:size).clipShape(RoundedRectangle(cornerRadius:circle ? size/2:size*0.3)).task(id:"\(id ?? "")-\(size)-\(displayScale)"){image=nil;if let id{let value=await store.social.image(id,pixels:max(64,Int(ceil(size*displayScale))));if !Task.isCancelled{image=value}}}.accessibilityHidden(true)}
}
enum MediaTools {
    static func thumbnail(_ data:Data,maxPixels:Int=1024)->UIImage?{guard let source=CGImageSourceCreateWithData(data as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),let cg=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:max(1,min(2048,maxPixels)),kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceShouldCacheImmediately:true] as CFDictionary)else{return nil};return UIImage(cgImage:cg)}
    static func jpeg(_ data:Data)->Data?{guard let image=thumbnail(data) else{return nil};let format=UIGraphicsImageRendererFormat();format.opaque=true;format.scale=1;let renderer=UIGraphicsImageRenderer(size:image.size,format:format);return renderer.image{ctx in UIColor.white.setFill();ctx.fill(CGRect(origin:.zero,size:image.size));image.draw(at:.zero)}.jpegData(compressionQuality:0.7)}
}

// One bounded executor for expensive decoding and upload preparation. Never decode
// full-resolution camera photos on the main actor or fan out one task per avatar.
actor MediaPreparation {
    static let shared=MediaPreparation()
    func thumbnail(_ data:Data,pixels:Int)->UIImage? {autoreleasepool{MediaTools.thumbnail(data,maxPixels:pixels)}}
    func jpeg(_ data:Data)->Data? {autoreleasepool{MediaTools.jpeg(data)}}
    func decodeBase64(_ text:String)->Data? {Data(base64Encoded:text)}
}


enum OnboardingPalette {
    static let background=Color(uiColor:.systemBackground)
    static let card=Color(uiColor:.secondarySystemGroupedBackground)
}
struct PipSpeech:View {
    var text:String
    var tailTop=false
    var body:some View{Text(text).font(.subheadline.weight(.medium)).lineSpacing(3).foregroundStyle(.primary).fixedSize(horizontal:false,vertical:true).padding(18).frame(maxWidth:.infinity,alignment:.leading).background(OnboardingPalette.card,in:RoundedRectangle(cornerRadius:18)).overlay(RoundedRectangle(cornerRadius:18).stroke(.black.opacity(0.09))).overlay(alignment:tailTop ? .top:.leading){Image(systemName:"triangle.fill").font(.system(size:13)).foregroundStyle(OnboardingPalette.card).rotationEffect(.degrees(tailTop ? 0:-90)).offset(x:tailTop ? 0:-9,y:tailTop ? -8:0).accessibilityHidden(true)}}
}
struct PeerUpWelcomeView:View {
    var onStart:()->Void
    var onLogin:()->Void
    var body:some View {
        VStack(spacing:0){
            ScrollView{VStack(spacing:24){
                Text("PeerUp").font(.title2.weight(.semibold)).padding(.top,24)
                PipImage(size:220,pose:.hello).padding(.vertical,24)
                Text("Birlikte öğren.\nBirlikte yüksel.").font(.largeTitle.weight(.bold)).tracking(-0.7).multilineTextAlignment(.center)
                Text("Sana göre dersler. Birlikte çözülen sorular.\nHer gün atabileceğin küçük bir adım.").font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).lineSpacing(3)
                Text("Learn together, Rise together").font(.caption).foregroundStyle(.secondary)
            }.padding(24).frame(maxWidth:520).frame(maxWidth:.infinity)}.scrollIndicators(.hidden)
        }.safeAreaInset(edge:.bottom,spacing:0){BottomActionBar{
            PrimaryButton(title:"Başla",action:onStart)
            Button(action:onLogin){Text("Zaten hesabım var").font(.subheadline.weight(.semibold)).frame(maxWidth:.infinity,minHeight:48)}.buttonStyle(PressButtonStyle())
        }}.background(OnboardingPalette.background.ignoresSafeArea()).environment(\.colorScheme,.light).toolbar(.hidden,for:.navigationBar)
    }
}
