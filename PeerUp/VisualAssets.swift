import SwiftUI

/// Loads the original pixels from the app's self-contained SVG data assets.
/// Keeping their native dimensions also keeps the authored atlas frames valid.
enum BundledArtwork {
    private static let pngMarker = Data("data:image/png;base64,".utf8)
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 8
        cache.totalCostLimit = 16 * 1024 * 1024
        return cache
    }()

    static func image(_ name: String) -> UIImage? {
        let key = name as NSString
        if let image = cache.object(forKey: key) { return image }
        guard let svg = NSDataAsset(name: name)?.data,
              let start = svg.range(of: pngMarker)?.upperBound,
              let end = svg[start...].firstIndex(of: 0x22),
              let png = Data(base64Encoded: svg[start..<end]),
              let image = UIImage(data: png), let pixels = image.cgImage else { return nil }
        cache.setObject(image, forKey: key, cost: pixels.width * pixels.height * 4)
        return image
    }
}

struct BundledArtworkImage: View {
    let name: String
    let fallback: String

    var body: some View {
        if let image = BundledArtwork.image(name) {
            Image(uiImage: image).resizable().scaledToFit()
        } else {
            Image(systemName: fallback).resizable().scaledToFit()
        }
    }
}

/// Original user artwork remains intact in the supplied atlases. Only presentation frames
/// are extracted; embedded sample labels never become app text or controls.
enum VisualAssetCache {
    struct Frame:Decodable {let id:String;let category:String;let atlas:String;let rect:[Int];let path:[[Double]]?;let anchor:[Int]?}
    private struct Catalog:Decodable {let schemaVersion:Int;let frames:[Frame]}
    static let frames:[String:Frame]={
        guard let data=NSDataAsset(name:"VisualAssetCatalog")?.data,let catalog=try? JSONDecoder().decode(Catalog.self,from:data),catalog.schemaVersion==1 else{return [:]}
        return Dictionary(catalog.frames.map{($0.id,$0)},uniquingKeysWith:{$1})
    }()
    private static let images:NSCache<NSString,UIImage>={let cache=NSCache<NSString,UIImage>();cache.countLimit=80;cache.totalCostLimit=8*1024*1024;return cache}()
    static func image(_ id:String)->UIImage? {
        if let cached=images.object(forKey:id as NSString){return cached}
        guard let frame=frames[id],frame.rect.count==4,let source=BundledArtwork.image(frame.atlas)?.cgImage else{return nil}
        let r=frame.rect,rect=CGRect(x:r[0],y:r[1],width:r[2],height:r[3])
        guard rect.minX>=0,rect.minY>=0,rect.maxX<=CGFloat(source.width),rect.maxY<=CGFloat(source.height),let crop=source.cropping(to:rect) else{return nil}
        let image=UIImage(cgImage:frame.category=="checkpoint" ? CheckpointCompositing.image(crop,discardEdgeFragments:frame.id=="checkpoint-active-book",discardTopFragments:frame.id=="checkpoint-target"):crop)
        images.setObject(image,forKey:id as NSString,cost:crop.width*crop.height*4)
        return image
    }
}

/// Presentation-only alpha for the opaque atlas. Flooding *only the exterior*
/// keeps the white book/check artwork intact. The supplied source never changes.
/// Runs once per cached frame, rather than per draw or animation frame.
enum CheckpointCompositing {
    static func image(_ source:CGImage,discardEdgeFragments:Bool=false,discardTopFragments:Bool=false)->CGImage {
        let width=source.width,height=source.height,count=width*height
        var rgba=[UInt8](repeating:0,count:count*4)
        let drawn=rgba.withUnsafeMutableBytes{bytes -> Bool in
            guard let context=CGContext(data:bytes.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return false}
            context.draw(source,in:CGRect(x:0,y:0,width:width,height:height));return true
        }
        guard drawn else{return source}
        var outside=[Bool](repeating:false,count:count),queue=[Int]();queue.reserveCapacity(count/2)
        func visit(_ pixel:Int){
            guard !outside[pixel] else{return};let p=pixel*4
            let low=min(rgba[p],rgba[p+1],rgba[p+2]),high=max(rgba[p],rgba[p+1],rgba[p+2])
            guard low>=215,Int(high)-Int(low)<25 else{return}
            outside[pixel]=true;queue.append(pixel)
        }
        for x in 0..<width{visit(x);visit((height-1)*width+x)}
        for y in 0..<height{visit(y*width);visit(y*width+width-1)}
        var index=0
        while index<queue.count{let pixel=queue[index],x=pixel%width,y=pixel/width;index+=1
            if x>0{visit(pixel-1)};if x<width-1{visit(pixel+1)};if y>0{visit(pixel-width)};if y<height-1{visit(pixel+width)}
        }
        for pixel in queue{let p=pixel*4;rgba[p]=0;rgba[p+1]=0;rgba[p+2]=0;rgba[p+3]=0}
        // The active icon's full halo sits close to the next atlas row. Discard
        // only disconnected fragments cut by its frame edge, preserving the
        // complete halo and rays instead of flattening their bottom edge.
        if discardEdgeFragments || discardTopFragments {
            var seen=outside
            for pixel in 0..<count where !seen[pixel]{
                queue.removeAll(keepingCapacity:true);queue.append(pixel);seen[pixel]=true;index=0;var touchesEdge=false
                while index<queue.count{let p=queue[index],x=p%width,y=p/width;index+=1
                    touchesEdge = touchesEdge || y==0 || (discardEdgeFragments && (x==0 || x==width-1 || y==height-1))
                    for next in [x>0 ? p-1:-1,x<width-1 ? p+1:-1,y>0 ? p-width:-1,y<height-1 ? p+width:-1] where next>=0 && !seen[next]{seen[next]=true;queue.append(next)}
                }
                if touchesEdge{for p in queue{let byte=p*4;rgba[byte]=0;rgba[byte+1]=0;rgba[byte+2]=0;rgba[byte+3]=0}}
            }
        }
        guard let provider=CGDataProvider(data:Data(rgba) as CFData),let image=CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent) else{return source}
        return image
    }
}

struct VisualArt:View {
    let id:String
    var body:some View {Group{if let image=VisualAssetCache.image(id){Image(uiImage:image).resizable().interpolation(.high).scaledToFit()}else{Color.clear}}.accessibilityHidden(true).allowsHitTesting(false)}
}

enum EmptyArtwork:String,CaseIterable {
    case lessons,friends,dailyGoal="daily-goal",connection,search,calendar
    var asset:String{"empty-"+rawValue}
}

enum DecorativeArtwork:String {case clouds,flowers,grove,bridge,paperPlane="paper-plane",sun,leaves,lantern,confetti,books,trophy,gift,cherryTree="cherry-tree",pine}
struct DecorativeArt:View {
    let kind:DecorativeArtwork
    var body:some View {VisualArt(id:"decor-"+kind.rawValue).blendMode(.multiply)}
}

/// The supplied covers are panoramic. Preserve their aspect on iPad as well as iPhone.
struct BannerAspect:ViewModifier {
    let wide:Bool
    let fallbackHeight:CGFloat
    @ViewBuilder func body(content:Content)->some View{if wide{content.aspectRatio(4,contentMode:.fit)}else{content.frame(height:fallbackHeight)}}
}

struct LearningCampaign:Identifiable {
    let id:String;let eyebrow:String;let title:String;let detail:String;let banner:ProfileBanner;let icon:String;let route:Route
    static var featured:[Self] {
        var calendar=Calendar(identifier:.gregorian);calendar.timeZone=TimeZone(identifier:"Europe/Istanbul")!
        let month=calendar.component(.month,from:Date())
        let season:(String,ProfileBanner)
        switch month{case 3...5:season=("İlkbaharda yeni bir başlangıç",.pipSpring);case 6...8:season=("Yazına bir merak ekle",.pipHoliday);case 9...11:season=("Sonbaharda bir merak daha",.pipAutumn);default:season=("Kışın da birlikte öğren",.pipWinter)}
        return [
            .init(id:"new-path",eyebrow:"YENİ BİR BAŞLANGIÇ",title:season.0,detail:"Bir konu anlat; sana özel derslerle ilk adımı at.",banner:season.1,icon:"books",route:.courseBuilder),
            .init(id:"together",eyebrow:"BİRLİKTE DAHA KOLAY",title:"Bir arkadaşla düşün",detail:"Takıldığın konuyu bir eğitmenle birlikte keşfet.",banner:.pipGarden,icon:"target",route:.finder),
            .init(id:"review",eyebrow:"BİLDİKLERİNİ PEKİŞTİR",title:"Küçük bir tekrar molası",detail:"Notlarına, quizlerine ve derslerine geri dön.",banner:.pipStudy,icon:"calendar",route:.library),
            .init(id:"badges",eyebrow:"EMEĞİN GÖRÜNÜR OLSUN",title:"Bir sonraki rozetin",detail:"Attığın adımları ve sıradaki hedefini gör.",banner:.pipVictory,icon:"shield",route:.achievements)
        ]
    }
}

struct LearningCampaignStrip:View {
    @Environment(\.dynamicTypeSize)private var textSize
    private let campaigns=LearningCampaign.featured
    var body:some View {
        VStack(alignment:.leading,spacing:14){
            HStack{Text("Merakına küçük bir ilham").font(.subheadline.weight(.bold));Spacer(minLength:0);DecorativeArt(kind:.paperPlane).frame(width:70,height:29)}
            if textSize.isAccessibilitySize{VStack(spacing:16){ForEach(campaigns){CampaignCard(campaign:$0)}}}
            else{ScrollView(.horizontal){LazyHStack(alignment:.top,spacing:14){ForEach(campaigns){CampaignCard(campaign:$0).frame(width:280)}}.scrollTargetLayout()}.scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden)}
        }
    }
}

private struct CampaignCard:View {
    let campaign:LearningCampaign
    var body:some View {
        NavigationLink(value:campaign.route){
            VStack(alignment:.leading,spacing:0){
                ProfileBannerArt(banner:campaign.banner).aspectRatio(4,contentMode:.fit)
                VStack(alignment:.leading,spacing:10){
                    Text(campaign.eyebrow).font(.caption2.weight(.semibold)).tracking(0.8).foregroundStyle(Theme.blue)
                    Text(campaign.title).font(.title3.weight(.semibold)).fixedSize(horizontal:false,vertical:true)
                    Text(campaign.detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    HStack{VisualArt(id:"campaign-"+campaign.icon).frame(width:34,height:34).blendMode(.multiply);Spacer();Text("Keşfet").font(.subheadline.weight(.semibold));Image(systemName:"arrow.right").font(.subheadline.weight(.semibold))}.foregroundStyle(Theme.blue).frame(minHeight:44)
                }.padding(18)
            }.frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:22)).clipShape(RoundedRectangle(cornerRadius:22)).overlay(RoundedRectangle(cornerRadius:22).strokeBorder(Color.primary.opacity(0.045)))
        }.buttonStyle(PressButtonStyle()).foregroundStyle(.primary).accessibilityIdentifier("campaign."+campaign.id)
    }
}
