import SwiftUI

/// Still artwork from the user's supplied sheet. No rig, timer or image sequence.
enum PipPose:Int,CaseIterable,Identifiable {
    case hello,reading,writing,graduate,laptop,thinking
    case celebrate,running,cheer,study,sleepy,surprised
    case backpack,music,book,proud,dreaming,heart
    var id:Int{rawValue}
    var title:String {
        ["Merhaba","Okuma","Yazma","Mezuniyet","Çalışma","Düşünme",
         "Kutlama","Yola çıkış","Cesaret","Tekrar","Dinlenme","Keşif",
         "Yeni yol","Dinleme","Kitap","Başarı","Hayal","Dayanışma"][rawValue]
    }
    static func onboarding(_ step:Int)->Self {
        [.hello,.backpack,.hello,.book,.thinking,.writing,.cheer][min(6,max(0,step))]
    }
}

enum PipArtCache {
    // Bounds follow the supplied artwork's actual spacing, rather than cutting
    // it into equal tiles and clipping hats, books or celebratory confetti.
    private static let bounds:[CGRect]=[
        CGRect(x:16,y:74,width:277,height:287),CGRect(x:304,y:99,width:247,height:261),
        CGRect(x:562,y:99,width:265,height:261),CGRect(x:831,y:88,width:270,height:273),
        CGRect(x:1113,y:96,width:292,height:265),CGRect(x:1411,y:84,width:261,height:277),
        CGRect(x:12,y:374,width:286,height:264),CGRect(x:303,y:397,width:249,height:241),
        CGRect(x:560,y:374,width:263,height:264),CGRect(x:823,y:411,width:302,height:227),
        CGRect(x:1129,y:398,width:279,height:240),CGRect(x:1412,y:386,width:260,height:252),
        CGRect(x:27,y:644,width:251,height:277),CGRect(x:291,y:643,width:259,height:278),
        CGRect(x:563,y:659,width:264,height:262),CGRect(x:833,y:648,width:286,height:273),
        CGRect(x:1128,y:652,width:280,height:269),CGRect(x:1423,y:645,width:249,height:276)
    ]
    static let images:[UIImage]=makeImages()
    private static func makeImages()->[UIImage] {
        guard let source=BundledArtwork.image("PipScenarios")?.cgImage else{return []}
        let scaleX=CGFloat(source.width)/1672,scaleY=CGFloat(source.height)/941
        return bounds.compactMap { box in
            let rect=CGRect(x:box.minX*scaleX,y:box.minY*scaleY,width:box.width*scaleX,height:box.height*scaleY).integral
            return source.cropping(to:rect).map{UIImage(cgImage:$0,scale:1,orientation:.up)}
        }
    }
}

struct PipImage:View {
    var size:CGFloat=120
    var pose:PipPose = .hello
    var body:some View {
        Group {
            if PipArtCache.images.indices.contains(pose.rawValue){
                Image(uiImage:PipArtCache.images[pose.rawValue]).resizable().scaledToFit()
            } else if let greeting = PipArtCache.images.first {
                Image(uiImage: greeting).resizable().scaledToFit()
            } else {
                Image(systemName: "graduationcap")
                    .font(.system(size: size * 0.44, weight: .medium))
                    .foregroundStyle(Theme.blue)
            }
        }
        .frame(width:size,height:size)
        // The sheet is preserved byte-for-byte. White paper blends into the
        // app's light surfaces without generating or redrawing the character.
        .blendMode(.multiply)
        .transaction{$0.animation=nil}
        .accessibilityHidden(true)
    }
}
