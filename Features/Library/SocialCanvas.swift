import SwiftUI
import UniformTypeIdentifiers

struct SocialCanvas:View {
    struct Format: Identifiable {
        let id:Int
        let title:String
        let width:CGFloat
        let height:CGFloat
        init(_ id:Int,_ title:String,_ w:CGFloat,_ h:CGFloat) {self.id=id;self.title=title;width=w;height=h}
    }
    static let formats = [
        Format(497,"Instagram post",1080,1080),Format(1,"Instagram portrait",1080,1350),
        Format(498,"Instagram story",1080,1920),Format(508,"X post",1600,900),Format(507,"X header",1500,500),
        Format(501,"LinkedIn post",1200,627),Format(500,"LinkedIn banner",1584,396),
        Format(510,"YouTube thumbnail",1280,720),Format(509,"YouTube banner",2560,1440),
        Format(2,"Facebook cover",820,312),Format(3,"Open Graph",1200,630),
        Format(4,"Pinterest pin",1000,1500),Format(502,"Profile picture",800,800)]
    static let ids=Set([497,498,500,501,502,504,505,507,508,509,510])
    static let backgrounds=["Solid","Linear","Radial","Angular","Horizontal","Vertical","Sunset","Dusk","Forest","Plum","Sand","Slate","Paper","Transparent"]
    @State var selected:Int
    @State var round:Bool
    @State private var photo:NSImage?
    @State private var cover=true
    @State private var guides=false
    @State private var inset=0.14
    @State private var quality=0.94
    @State private var zoom=1.0
    @State private var x=0.0
    @State private var y=0.0
    @State private var dark=0.0
    @State private var size=0.075
    @State private var heading=""
    @State private var subtitle=""
    @State private var message=""
    @State private var center=true
    @State private var panel="None"
    @State private var style="Linear"
    @State private var colors=[MiracleTheme.glass,MiracleTheme.selected,MiracleTheme.text,MiracleTheme.canvas]
    let initial:URL?
    private var format:Format {Self.formats.first{$0.id==selected} ?? Self.formats[0]}
    private var fill:AnyShapeStyle {
        let pair=[colors[0],colors[1]]
        switch style {
        case "Transparent":return AnyShapeStyle(Color.clear)
        case "Solid":return AnyShapeStyle(colors[0])
        case "Angular":return AnyShapeStyle(AngularGradient(colors:pair+[colors[0]],center:.center))
        case "Radial":return AnyShapeStyle(RadialGradient(colors:pair,center:.center,startRadius:0,endRadius:format.width*0.6))
        default:
            let presets:[String:[Int]]=["Sunset":[0x641737,0xffb458],"Dusk":[0x181323,0x9167ac],"Forest":[0x092626,0x95c38a],"Plum":[0x411735,0xd76d90],"Sand":[0x886040,0xfce6bf],"Slate":[0x101010,0x74747a],"Paper":[0xede7d7,0xffffff]]
            return AnyShapeStyle(LinearGradient(colors:presets[style]?.map{Color(rgb:$0)} ?? pair,startPoint:style=="Horizontal" ? .leading:style=="Vertical" ? .top:.topLeading,endPoint:style=="Horizontal" ? .trailing:style=="Vertical" ? .bottom:.bottomTrailing))
        }
    }
    var artwork:some View {
        let w=format.width,h=format.height
        let fontSize=min(w,h*1.7)*size
        return ZStack {
            Rectangle().fill(fill)
            if let photo {
                Image(nsImage:photo).resizable().aspectRatio(contentMode:cover ? .fill:.fit)
                    .frame(width:w,height:h).scaleEffect(zoom).offset(x:x*w,y:y*h)
            }
            Color.black.opacity(dark)
            if !heading.isEmpty || !subtitle.isEmpty {
                VStack(alignment:center ? .center:.leading,spacing:fontSize*0.2) {
                    if !heading.isEmpty {Text(heading).font(.system(size:fontSize,weight:.bold)).lineLimit(3)}
                    if !subtitle.isEmpty {Text(subtitle).font(.system(size:fontSize*0.5)).lineLimit(4)}
                }.foregroundStyle(colors[2]).multilineTextAlignment(center ? .center:.leading)
                    .minimumScaleFactor(0.4).padding(fontSize*0.45)
                    .frame(maxWidth:w*0.84,alignment:center ? .center:.leading)
                    .background(colors[3].opacity(panel=="None" ? 0:panel=="Card" ? 0.64:0.92),in:RoundedRectangle(cornerRadius:fontSize*0.35))
            }
        }.frame(width:w,height:h).clipped().mask { if round {Circle()} else {Rectangle()} }
    }
    var body:some View {
        HStack(spacing:24) {
            VStack {
                GeometryReader { g in
                    artwork.overlay {
                        if guides {
                            Rectangle().strokeBorder(.white,style:StrokeStyle(lineWidth:3,dash:[12,7]))
                                .padding(.vertical,format.height*inset).padding(.horizontal,format.width*0.06)
                        }
                    }.scaleEffect(min(g.size.width/format.width,g.size.height/format.height))
                        .position(x:g.size.width/2,y:g.size.height/2)
                }.padding(14).clipped().background(MiracleTheme.glass,in:RoundedRectangle(cornerRadius:18))
                .onDrop(of:[.fileURL],isTargeted:nil) { providers in receiveFiles(providers){ if let url=$0.first {load(url)} };return true }
                Text("\(Int(format.width)) × \(Int(format.height)) px").font(.caption.monospacedDigit())
                HStack {
                    Button("Export JPG"){save("jpg")}
                    Button("Export PNG"){save("png")}.buttonStyle(.borderedProminent)
                }
                if !message.isEmpty {Text(message).font(.caption).lineLimit(2)}
            }
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    Picker("Format",selection:$selected){ForEach(Self.formats){Text($0.title).tag($0.id)}}
                    Toggle("Circle crop",isOn:$round)
                    Toggle("Safe area guides · preview only",isOn:$guides)
                    if guides {slider("Inset",$inset,0.02...0.4)}
                    slider("JPEG \(Int(quality*100))%",$quality,0.1...1)
                    HStack {
                        Button(photo==nil ? "Add photo…":"Replace…") {
                            let picker=NSOpenPanel();picker.allowedContentTypes=[.image]
                            if picker.runModal() == .OK,let url=picker.url {load(url)}
                        }
                        Button("Remove"){photo=nil}.disabled(photo==nil)
                    }
                    Picker("Photo",selection:$cover){Text("Fill").tag(true);Text("Fit").tag(false)}.pickerStyle(.segmented)
                    slider("Zoom",$zoom,0.5...3)
                    slider("Horizontal",$x,-1...1)
                    slider("Vertical",$y,-1...1)
                    slider("Darken",$dark,0...1)
                    Divider()
                    Picker("Background",selection:$style){ForEach(Self.backgrounds,id:\.self){Text($0)}}
                    HStack {
                        ForEach(0..<4,id:\.self){ i in
                            ColorPicker(["Start","End","Text","Panel"][i],selection:$colors[i],supportsOpacity:false).labelsHidden().help(["Start","End","Text","Panel"][i])
                        }
                    }
                    TextField("Headline",text:$heading)
                    TextField("Subtitle",text:$subtitle)
                    Picker("Align",selection:$center){Text("Left").tag(false);Text("Center").tag(true)}.pickerStyle(.segmented)
                    Picker("Panel",selection:$panel){ForEach(["None","Card","Dark"],id:\.self){Text($0)}}
                    slider("Type size",$size,0.03...0.18)
                    Button("Reset artwork"){photo=nil;guides=false;quality=0.94;inset=0.14;heading="";subtitle="";zoom=1;x=0;y=0;dark=0;size=0.075;round=false;cover=true;center=true;panel="None";style="Linear";colors=[MiracleTheme.glass,MiracleTheme.selected,MiracleTheme.text,MiracleTheme.canvas];message=""}
                }.padding(16)
            }.frame(width:278).background(MiracleTheme.glass,in:RoundedRectangle(cornerRadius:18))
        }.buttonStyle(.bordered).textFieldStyle(.roundedBorder)
            .onAppear {if let initial {load(initial)}}
    }
    func slider(_ title:String,_ value:Binding<Double>,_ range:ClosedRange<Double>)->some View {
        HStack {Text(title).font(.callout).frame(width:68,alignment:.leading);Slider(value:value,in:range)}
    }
    func load(_ url:URL) {
        do {photo=NSImage(cgImage:try ImageEngine.load(url,maxDimension:4096),size:.zero);message=""}
        catch {message=error.localizedDescription}
    }
    func save(_ ext:String) {
        let picker=NSSavePanel()
        picker.nameFieldStringValue=format.title+"."+ext
        picker.allowedContentTypes=ext=="png" ? [.png]:[.jpeg]
        guard picker.runModal() == .OK,let url=picker.url else {return}
        let renderer=ImageRenderer(content:artwork.background(ext=="jpg" ? Color.black:Color.clear))
        guard let output=renderer.cgImage else {message="Rendering failed.";return}
        let tmp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+"."+ext)
        defer {try? FileManager.default.removeItem(at:tmp)}
        do {
            try ImageEngine.write(output,to:tmp,format:ext=="jpg" ? "jpeg":"png",quality:quality)
            try Data(contentsOf:tmp).write(to:url,options:.atomic)
            message="Saved "+url.lastPathComponent
        } catch {message=error.localizedDescription}
    }
}
