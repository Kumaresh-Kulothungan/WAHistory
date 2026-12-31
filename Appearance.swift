import SwiftUI

// Rosé Pine Dawn / Moon. See ARTWORK.md for attribution and usage.
private func tone(_ day:Int,_ night:Int)->Color {
    Color(nsColor:NSColor(name:nil){ appearance in
        let rgb=appearance.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua ? night:day
        return NSColor(srgbRed:CGFloat(rgb >> 16)/255,green:CGFloat((rgb >> 8)&255)/255,blue:CGFloat(rgb&255)/255,alpha:1)
    })
}
struct ChatStyle:Codable,Equatable {
    enum Theme:String,Codable,CaseIterable {case rose="Rosé Pine",iris="Iris",teal="Teal"}
    enum Pattern:String,Codable,CaseIterable {
        case food="Doodles",autumn="Autumn",map="Topography",none="Plain"
        var file:String { switch self {case .food:"i-like-food"; case .autumn:"autumn";case .map:"topography";case .none:""} }
    }
    enum Bubble:String,Codable,CaseIterable {case glass="Glass",tinted="Tinted",solid="Solid",flat="Minimal"}
    var theme=Theme.rose
    var pattern=Pattern.food
    var bubble=Bubble.tinted
    var size=14.0
    var radius=18.0
    var transparency=18.0
    var strength=12.0
    var accent:Color {
        switch theme {
        case .rose:tone(0xb4637a,0xea9a97)
        case .iris:tone(0x907aa9,0xc4a7e7)
        case .teal:.teal
        }
    }
    var paper:Color {
        switch theme {
        case .rose:tone(0xfaf4ed,0x232136)
        case .iris:tone(0xf4ede8,0x2a273f)
        case .teal:Color(nsColor:.windowBackgroundColor)
        }
    }
    var ink:Color {theme == .teal ? .primary:tone(0x575279,0xe0def4)}
    var surface:Color {theme == .teal ? Color(nsColor:.controlBackgroundColor):tone(0xfffaf3,0x393552)}
    static func load()->Self {
        guard let raw=UserDefaults.standard.data(forKey:"chatStyle"),let value=try? JSONDecoder().decode(Self.self,from:raw),
              (12...22).contains(value.size),(0...26).contains(value.radius),(0...70).contains(value.transparency),(0...32).contains(value.strength) else{return Self()}
        return value
    }
    func save(){UserDefaults.standard.set(try? JSONEncoder().encode(self),forKey:"chatStyle")}
}
private struct StyleKey:EnvironmentKey {static let defaultValue=ChatStyle()}
extension EnvironmentValues {
    var chatStyle:ChatStyle {
        get {self[StyleKey.self]}
        set {self[StyleKey.self]=newValue}
    }
}
struct Wallpaper:View {
    @Environment(\.chatStyle) private var style
    @Environment(\.accessibilityReduceTransparency) private var reduce
    static let tiles:[String:NSImage]=Dictionary(uniqueKeysWithValues:ChatStyle.Pattern.allCases.compactMap { p -> (String,NSImage)? in
        guard p != .none,let url=Bundle.main.url(forResource:p.file,withExtension:"svg"),let image=NSImage(contentsOf:url) else{return nil}
        return (p.file,image)
    })
    var body:some View {
        if !reduce,let tile=Self.tiles[style.pattern.file] {
            Image(nsImage:tile).renderingMode(.template).resizable(resizingMode:.tile)
                .foregroundStyle(style.accent).opacity(style.strength/100)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}
struct Paper:View {
    @Environment(\.chatStyle) private var style
    @Environment(\.accessibilityReduceTransparency) private var reduce
    var body:some View {
        ZStack {
            if !reduce {Backdrop(material:.underWindowBackground)}
            style.paper.opacity(reduce ? 1:1-style.transparency/100)
            LinearGradient(colors:[style.accent.opacity(0.09),.clear,style.accent.opacity(0.05)],startPoint:.topLeading,endPoint:.bottomTrailing)
        }
    }
}
struct BubbleSurface:View {
    @Environment(\.chatStyle) private var style
    @Environment(\.accessibilityReduceTransparency) private var reduce
    let warning:Bool
    var body:some View {
        let shape=RoundedRectangle(cornerRadius:style.radius,style:.continuous)
        let tint:Color=warning ? .orange:style.accent
        let flat=style.bubble == .flat && !warning
        ZStack {
            if !flat {
                if style.bubble == .glass && !reduce {shape.fill(.regularMaterial)}
                shape.fill(style.surface.opacity(reduce || style.bubble == .solid ? 1 : (style.bubble == .glass ? 0.38:1)-style.transparency/200))
                shape.fill(tint.opacity(warning ? 0.16:style.bubble == .tinted ? 0.11:0))
                shape.strokeBorder(tint.opacity(warning ? 0.7:0.21))
            } else {
                Rectangle().fill(tint).frame(width:3).frame(maxWidth:.infinity,alignment:.leading)
            }
        }
    }
}
struct AppearancePane:View {
    @Binding var draft:ChatStyle
    @Environment(\.accessibilityReduceTransparency) private var reduce
    @State private var sample=Preview(1,Date().timeIntervalSince1970,Payload(sender:"Mira",body:"Meet at the café around four?",channel:"WhatsApp"))
    var body:some View {
        VStack(spacing:10) {
            MessageBubble(message:sample).padding(.horizontal,24).frame(height:109)
                .background { Wallpaper() }.archiveBackground().clipShape(RoundedRectangle(cornerRadius:20))
                .environment(\.chatStyle,draft).padding(.horizontal,20)
            Form {
                Picker("Palette",selection:$draft.theme){ForEach(ChatStyle.Theme.allCases,id:\.self){Text($0.rawValue)}}.pickerStyle(.segmented)
                Picker("Chat wallpaper",selection:$draft.pattern){ForEach(ChatStyle.Pattern.allCases,id:\.self){Text($0.rawValue)}}
                Slider(value:$draft.strength,in:0...32,step:1){Text("Pattern strength")} minimumValueLabel:{Text("").monospacedDigit().frame(width:0)} maximumValueLabel:{Text("\(Int(draft.strength))%").monospacedDigit().frame(width:40)}.disabled(reduce || draft.pattern == .none)
                Picker("Bubbles",selection:$draft.bubble){ForEach(ChatStyle.Bubble.allCases,id:\.self){Text($0.rawValue)}}.pickerStyle(.segmented)
                Slider(value:$draft.radius,in:0...26,step:1){Text("Corner radius")} minimumValueLabel:{Text("").monospacedDigit().frame(width:0)} maximumValueLabel:{Text("\(Int(draft.radius)) pt").monospacedDigit().frame(width:40)}.disabled(draft.bubble == .flat)
                Slider(value:$draft.transparency,in:0...70,step:1){Text("Transparency")} minimumValueLabel:{Text("").monospacedDigit().frame(width:0)} maximumValueLabel:{Text("\(Int(draft.transparency))%").monospacedDigit().frame(width:40)}.disabled(reduce)
                Stepper("Text size  \(Int(draft.size)) pt",value:$draft.size,in:12...22,step:1)
                if reduce {Text("Reduce Transparency is on in macOS. Wallpaper and transparency are off.").font(.caption)}
                Button("Reset appearance"){draft=ChatStyle()}
            }.formStyle(.grouped)
        }.tint(draft.accent)
    }
}
