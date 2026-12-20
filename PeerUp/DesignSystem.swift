import SwiftUI

// Content styling follows the supplied reference; native controls retain iOS semantics.
enum Theme {
    // A single blue, dark enough for white button labels at normal text sizes.
    static let accent = Color(red:0,green:0.38,blue:0.82)
    static let accentSurface = Color(red:0.94,green:0.96,blue:0.99)
    static let lime = accent
    static let black = Color(uiColor:.label)
    static let blue = accent
    static let amber = Color(uiColor:.systemOrange)
    static let canvas = Color(red:0.965,green:0.965,blue:0.972)
    static let ink = Color.primary
    static let secondaryText = Color(red:0.39,green:0.40,blue:0.44)
    static let purple = black
    static let butter = amber
    static let lilac = Color(red:0.96,green:0.96,blue:0.96)
    static let sage = Color(uiColor:.systemGray4)
    static let soft = Color(uiColor: .secondarySystemGroupedBackground)
    static func pastel(_ index: Int) -> Color { [accentSurface, lilac, canvas][index % 3] }
}

enum PeerMotion {
    static let feedback=Animation.easeOut(duration:0.14)
    static let transition=Animation.easeInOut(duration:0.24)
}

struct PrimaryButton: View {
    @Environment(\.isEnabled)private var enabled
    let title:String
    var icon:String?=nil
    var isLoading=false
    var action:()->Void
    var body:some View {Button(action:action){HStack(spacing:10){if isLoading{AppProgress().tint(.white)};Text(title).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true);if let icon,!isLoading{Image(systemName:icon)}}.font(.headline).frame(maxWidth:.infinity,minHeight:24).padding(.horizontal,16).padding(.vertical,15).foregroundStyle(enabled ? Color.white:Color(uiColor:.secondaryLabel)).background(enabled ? Theme.accent:Color(uiColor:.systemGray5),in:RoundedRectangle(cornerRadius:18))}.buttonStyle(PressButtonStyle()).disabled(isLoading)}
}

struct BottomActionBar<Content:View>:View {
    @Environment(\.accessibilityReduceTransparency)private var opaque
    @ViewBuilder var content:Content
    var body:some View {
        VStack(spacing:10){content}
            .padding(.horizontal,20).padding(.vertical,12)
            .frame(maxWidth:.infinity)
            .background{if opaque{Theme.soft.ignoresSafeArea(edges:.bottom)}else{Rectangle().fill(.regularMaterial).ignoresSafeArea(edges:.bottom)}}
            .overlay(alignment:.top){Rectangle().fill(Color.primary.opacity(0.06)).frame(height:0.5)}
    }
}

struct OutlinePanel<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 30))
            .overlay(RoundedRectangle(cornerRadius: 30).stroke(Color.primary.opacity(0.1), lineWidth: 1))
    }
}

struct Avatar: View {
    var emoji = "P"
    var size: CGFloat = 34
    var body: some View {
        Text(emoji.count == 1 && emoji.first?.isLetter == true ? emoji : "•").font(.system(size: size * 0.45, weight: .medium)).frame(width: size, height: size)
            .background(Theme.lilac.opacity(0.3), in: Circle()).accessibilityHidden(true)
    }
}

struct AvatarStack: View {
    var body: some View {
        HStack(spacing: -7) {
            ForEach(["👩🏻‍🎓", "🧑🏻‍🎓", "👩🏽‍🎓"], id: \.self) { emoji in
                Avatar(emoji: emoji, size: 25).overlay(Circle().stroke(.white, lineWidth: 1.5))
            }
            Text("+2").font(.system(size: 9)).frame(width: 25, height: 25).background(.white, in: Circle())
        }.accessibilityLabel("Örnek öğrenme topluluğu")
    }
}

struct BlurredArtwork: View {
    var variant = 0
    var body: some View {
        ZStack {
            Capsule().fill(LinearGradient(colors: variant == 1 ? [Theme.accent, .gray, .black] : [Theme.accent, .gray, .black], startPoint: .top, endPoint: .bottom))
                .frame(width: 69, height: 143).rotationEffect(.degrees(variant == 1 ? -27 : -8)).offset(x: -45, y: -5)
            RoundedRectangle(cornerRadius: 35).fill(LinearGradient(colors: variant == 1 ? [Theme.accent, .gray, .black] : [Theme.accent, .gray, .black], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 85, height: 86).rotationEffect(.degrees(-20)).offset(x: 37, y: 25)
            RoundedRectangle(cornerRadius: 24).fill(LinearGradient(colors: [Theme.accent, .gray, .black], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 95, height: 80).rotationEffect(.degrees(12)).offset(x: 65, y: 67)
        }.frame(width: 205, height: 175).blur(radius: 12).accessibilityHidden(true)
    }
}

struct CatalogCard: View {
    var title: String
    var subtitle: String
    var colorIndex = 0
    var buttonTitle = "Detayları gör"
    var action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title.weight(.semibold)).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            Text(subtitle).font(.body)
            Label("Birlikte öğrenme", systemImage: "person.2").font(.caption).padding(.top, 1)
            Spacer(minLength: 28)
            Button(action: action) {
                Text(buttonTitle).font(.body).frame(maxWidth: .infinity).padding(.vertical, 15)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().stroke(.white.opacity(0.7), lineWidth: 1))
            }.buttonStyle(.plain)
        }
        .foregroundStyle(Color.black.opacity(0.88))
        .padding(21)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: typeSize.isAccessibilitySize ? 270 : 210)

        .background(Theme.pastel(colorIndex))
        .clipShape(RoundedRectangle(cornerRadius: 28))
    }
}

struct SubjectChips: View {
    let values: [String]
    @Binding var selection: String
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 9) {
                ForEach(values, id: \.self) { value in
                    Button { selection = value } label: {
                        Text(value).font(.subheadline).padding(.horizontal, 19).frame(minHeight: 44)
                            .foregroundStyle(selection == value ? Color(uiColor: .systemBackground) : Color.primary)
                            .background(selection == value ? Color.primary : Color.clear, in: Capsule())
                            .overlay(Capsule().stroke(Color.primary.opacity(selection == value ? 0 : 0.15), lineWidth: 1))
                    }.buttonStyle(.plain).accessibilityAddTraits(selection == value ? .isSelected : [])
                }
            }
        }
    }
}

struct LessonRow: View {
    var icon: String
    var title: String
    var subtitle: String
    var minutes: Int
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title2.weight(.light)).foregroundStyle(.white)
                .frame(width: 43, height: 43).background(LinearGradient(colors: [Theme.purple, Theme.lilac], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.body)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 3)
            Label("\(minutes) dk", systemImage: "clock").font(.caption2).foregroundStyle(.secondary)
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
    }
}

struct DemoNote: View {
    var text = "PeerUp · Öğren, paylaş, birlikte ilerle"
    var body: some View { Text(text).font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity).multilineTextAlignment(.center).padding(.vertical, 16) }
}

struct EmptyState: View {
    var icon: String
    var title: String
    var subtitle: String
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: icon).font(.system(size: 37)).foregroundStyle(Theme.purple).padding(23).background(Theme.lilac.opacity(0.3), in: Circle())
            Text(title).font(.title2.weight(.semibold)).multilineTextAlignment(.center)
            Text(subtitle).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity).padding(.vertical, 40)
    }
}

// Editorial card system inspired by the user's lime / ink / sculpted-surface reference.
struct SculptedCard: Shape {
    func path(in rect:CGRect)->Path {
        var p=Path();let w=rect.width,h=rect.height,r=min(36,w*0.1)
        p.move(to:CGPoint(x:r,y:3));p.addCurve(to:CGPoint(x:w-r,y:3),control1:CGPoint(x:w*0.35,y:13),control2:CGPoint(x:w*0.65,y:-7))
        p.addQuadCurve(to:CGPoint(x:w,y:r),control:CGPoint(x:w,y:0));p.addLine(to:CGPoint(x:w,y:h-r))
        p.addQuadCurve(to:CGPoint(x:w-r,y:h-4),control:CGPoint(x:w,y:h));p.addCurve(to:CGPoint(x:r,y:h-4),control1:CGPoint(x:w*0.6,y:h-17),control2:CGPoint(x:w*0.35,y:h+7))
        p.addQuadCurve(to:CGPoint(x:0,y:h-r),control:CGPoint(x:0,y:h));p.addLine(to:CGPoint(x:0,y:r));p.addQuadCurve(to:CGPoint(x:r,y:3),control:CGPoint(x:0,y:0));p.closeSubpath();return p
    }
}
struct GoalRing:View {
    var progress:Double
    var size:CGFloat=91
    var dark=false
    var body:some View {
        ZStack {
            Circle().stroke(dark ? Color.white.opacity(0.35):Color.black.opacity(0.65),style:StrokeStyle(lineWidth:1,dash:[3,4]))
            Circle().inset(by:8).stroke(dark ? Color.white.opacity(0.1):Color.black.opacity(0.04),lineWidth:12)
            Circle().inset(by:8).trim(from:0,to:min(1,max(0,progress))).stroke(dark ? Theme.lime:Theme.black,style:StrokeStyle(lineWidth:12,lineCap:.round)).rotationEffect(.degrees(-90))
            Text("\(Int(min(1,max(0,progress))*100))%").font(.system(.title3,design:.rounded).weight(.semibold)).foregroundStyle(dark ? .white:Theme.black).monospacedDigit()
        }.frame(width:size,height:size).accessibilityElement(children:.ignore).accessibilityLabel("İlerleme yüzde \(Int(min(1,max(0,progress))*100))")
    }
}
enum RootTab: Int, CaseIterable {
    case home, tutors, sessions, activity, profile

    var title: String { ["Öğren", "Eğitmenler", "Takvim", "İlerleme", "Profil"][rawValue] }
    var icon: String { ["house", "person.2", "calendar", "chart.bar", "person"][rawValue] }
    var selectedIcon: String { ["house.fill", "person.2.fill", "calendar", "chart.bar.fill", "person.fill"][rawValue] }
}
struct PremiumTabBar: View {
    @Binding var selected: RootTab
    @Environment(\.peerReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(spacing: 0) {
            ForEach(RootTab.allCases, id: \.rawValue) { tab in
                Button { selected = tab } label: {
                    VStack(spacing:3){
                        Image(systemName: selected == tab ? tab.selectedIcon : tab.icon)
                            .font(.system(size:20,weight:selected == tab ? .semibold:.regular))
                            .symbolRenderingMode(.monochrome)
                            .contentTransition(.opacity)
                            .frame(width:48,height:29)
                            .background(selected == tab ? Theme.accentSurface:Color.clear,in:RoundedRectangle(cornerRadius:11,style:.continuous))
                        Text(tab.title).font(.system(size:11,weight:selected == tab ? .semibold:.medium))
                            .lineLimit(1)
                    }
                        .foregroundStyle(selected == tab ? Theme.blue:Theme.secondaryText)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .contentShape(Rectangle())
                }
                .buttonStyle(TabPressStyle())
                .accessibilityLabel(tab.title)
                .accessibilityIdentifier("tab.\(tab.rawValue)")
                .accessibilityHint("Bu bölümü açar")
                .accessibilityAddTraits(selected == tab ? .isSelected : [])
                .accessibilityShowsLargeContentViewer {
                    Label(tab.title, systemImage: tab.selectedIcon)
                }
            }
        }
        .frame(maxWidth:560)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth:.infinity)
        .background {
            Group {
                if reduceTransparency {
                    Color(uiColor: .systemBackground)
                } else {
                    Rectangle().fill(.ultraThinMaterial)
                        .overlay(Color.white.opacity(0.65))
                }
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .overlay(alignment: .top) {
            Rectangle().fill(Color.black.opacity(0.055)).frame(height: 0.5)
        }
        .animation(reduceMotion ? nil : PeerMotion.feedback, value: selected)
        .sensoryFeedback(.selection, trigger: selected)
        .layoutAuditID("dock")
    }
}

private struct TabPressStyle:ButtonStyle {
    @Environment(\.peerReduceMotion) private var reduceMotion
    func makeBody(configuration:Configuration)->some View{
        configuration.label
            .opacity(configuration.isPressed ? 0.6:1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96:1)
            .animation(reduceMotion ? nil:.easeOut(duration:0.14),value:configuration.isPressed)
    }
}

private struct RootTabActiveKey:EnvironmentKey {static let defaultValue=true}
extension EnvironmentValues {
    var isRootTabActive:Bool {get{self[RootTabActiveKey.self]}set{self[RootTabActiveKey.self]=newValue}}
}

extension View {
    @ViewBuilder func layoutAuditID(_ id:String)->some View {
        #if DEBUG
        background(GeometryReader{g in Color.clear.preference(key:LayoutAuditFrames.self,value:[id:g.frame(in:.global)])})
        #else
        self
        #endif
    }
}
