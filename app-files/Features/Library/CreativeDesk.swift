import SwiftUI
import PDFKit
import CoreImage

struct CreativeDesk:View {
    let tool:ToolEntry
    #if DEBUG
    var onMounted:((CreativeDesk)->Void)?
    var renderedImage:NSImage? { image }
    func setColor(_ color:Color) {fill=color}
    func setSource(_ value:String) {text=value}
    func setPDF(_ document:PDFDocument) {pdf=document}
    func setPictures(_ first:NSImage,second:NSImage?) {left=first;image=second}
    #endif
    nonisolated static let ids:Set<Int> = [7,42,58,65,68,69,71,78,134,145,211,212,260,333,336,367,378,398,404,411,435,463,470,504]
    @State private var text=""
    @State private var image:NSImage?
    @State private var left:NSImage?
    @State private var pdf:PDFDocument?
    @State private var fill=MiracleTheme.selected
    @State private var accent=Color(rgb:0x3E2485)
    @State private var scale=36.0
    @State private var face="Helvetica"
    @State private var error=""
    private var n:Int {tool.id}
    private var size:CGSize {
        if n==65 {return CGSize(width:256,height:256)}
        if n==260 {return CGSize(width:1200,height:630)}
        if n==504 {return CGSize(width:1080,height:1080)}
        return CGSize(width:960,height:600)
    }
    var body:some View {
        VStack {
            if [134,145].contains(n) {
                PDFPane(document:pdf,presentation:n==134)
                Button("Open PDF…") {
                    let p=NSOpenPanel();p.allowedContentTypes=[.pdf]
                    if p.runModal() == .OK,let url=p.url {pdf=PDFDocument(url:url)}
                }
            } else if n==58 || n==42 {
                HStack {
                    viewer($left)
                    if n==42 {viewer($image)}
                }
            } else {
                HStack(spacing:18) {
                    VStack(alignment:.leading,spacing:12) {
                        if [398,404,411,435,463,470].contains(n) {
                            Text(n==470 ? "Network name on line 1, WPA password on line 2" : n==404 ? "Name, phone and email on separate lines" : "Enter the code content")
                        }
                        if n==378 {Text("Paste self-contained SVG source.")}
                        TextEditor(text:$text).scrollContentBackground(.hidden).padding(10).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:14,style:.continuous))
                        if n==367 {
                            Picker("Typeface",selection:$face) {
                                ForEach(NSFontManager.shared.availableFontFamilies.sorted(),id:\.self) { Text($0).tag($0) }
                            }
                        }
                        if ![333,336,378,398,404,411,435,463,470].contains(n) {
                            ColorPicker("Primary",selection:$fill,supportsOpacity:false)
                            ColorPicker("Secondary",selection:$accent,supportsOpacity:false)
                            Text(String(format:"#%06X",fill.rgb)).textSelection(.enabled)
                            Slider(value:$scale,in:12...160) { Text("Size") }
                        }
                        if ![333,336].contains(n) {
                            HStack {
                                Button("Render") {render()}.buttonStyle(.borderedProminent)
                                Button("Save PNG…") {
                                    guard let data=image?.tiffRepresentation,let png=NSBitmapImageRep(data:data)?.representation(using:.png,properties:[:]) else {return}
                                    let save=NSSavePanel();save.allowedContentTypes=[.png];save.nameFieldStringValue="Miracle.png"
                                    if save.runModal() == .OK,let url=save.url {do {try png.write(to:url,options:.atomic)} catch {self.error=error.localizedDescription}}
                                }.disabled(image==nil)
                            }
                        }
                    }.frame(width:290)
                    if [333,336].contains(n) {
                        ScrollView {
                            VStack(alignment:.leading,spacing:9) {
                                ForEach(Array(text.components(separatedBy:"\n").enumerated()),id:\.offset) { _,line in
                                    let heading=line.prefix{$0=="#"}.count
                                    Text(Self.markdown(line)).font(heading==0 ? .body : .title2.bold())
                                }
                            }.frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)
                        }
                        if n==333 {Button("Save…") {
                            let panel=NSSavePanel();panel.nameFieldStringValue="Document.md"
                            if panel.runModal() == .OK,let url=panel.url {do {try saveMarkdown(url)} catch {self.error=error.localizedDescription}}
                        }}
                    } else {
                        preview(image)
                    }
                }
            }
            if !error.isEmpty {Text(error).foregroundStyle(MiracleTheme.selected)}
        }.frame(maxWidth:.infinity,maxHeight:.infinity).buttonStyle(.bordered)
        #if DEBUG
        .onAppear {onMounted?(self)}
        #endif
        .onChange(of:text){_ in image=nil}
        .onChange(of:fill){_ in image=nil}
        .onChange(of:accent){_ in image=nil}
        .onChange(of:scale){_ in image=nil}
        .onChange(of:face){_ in image=nil}
    }
    func viewer(_ item:Binding<NSImage?>)->some View {
        VStack {
            preview(item.wrappedValue)
            Button("Choose image…") {
                let p=NSOpenPanel();p.allowedContentTypes=[.image]
                if p.runModal() == .OK,let url=p.url {item.wrappedValue=NSImage(contentsOf:url)}
            }
        }
    }
    func preview(_ image:NSImage?)->some View {
        ZStack {
            RoundedRectangle(cornerRadius:20,style:.continuous).fill(.black.opacity(0.25))
            if let image {Image(nsImage:image).resizable().interpolation(.none).scaledToFit().padding(16)}
            else {Image(systemName:tool.icon).font(.largeTitle).foregroundStyle(.secondary)}
        }
    }
    @ViewBuilder var artwork:some View {
        ZStack {
            if n==68 {RadialGradient(colors:[fill,accent,.black,fill],center:.topLeading,startRadius:10,endRadius:1180)}
            else {LinearGradient(colors:[fill,accent],startPoint:.topLeading,endPoint:.bottomTrailing)}
            if n==71 {
                Canvas {ctx,sz in
                    for y in stride(from:0.0,to:sz.height,by:scale) {
                        for x in stride(from:0.0,to:sz.width,by:scale) {
                            ctx.fill(Path(ellipseIn:CGRect(x:x,y:y,width:scale/3,height:scale/3)),with:.color(.white.opacity(0.45)))
                        }
                    }
                }
            }
            Text(text.isEmpty ? (n==78 ? "960 × 600" : n==65 ? "M" : "") : text)
                .font(n==367 ? .custom(face,size:scale) : .system(size:scale,weight:.semibold,design:n==211 ? .monospaced:.rounded))
                .foregroundStyle(.white).padding(18)
        }.frame(width:size.width,height:size.height)
    }
    func generatedImage(_ text:String) throws -> CGImage {
        let lines=text.components(separatedBy:"\n")
        var message=text
        if n==404 {
            guard lines.count>=3 else {throw AppError.input("Use three lines.")}
            message="BEGIN:VCARD\nVERSION:3.0\nFN:\(lines[0])\nTEL:\(lines[1])\nEMAIL:\(lines[2])\nEND:VCARD"
        }
        if n==470 {
            guard lines.count>=2 else {throw AppError.input("Use two lines.")}
            func escape(_ s:String)->String {s.map {"\\;,:\"".contains($0) ? "\\"+String($0) : String($0)}.joined()}
            message="WIFI:T:WPA;S:\(escape(lines[0]));P:\(escape(lines[1]));;"
        }
        let code=n==398 ? "CICode128BarcodeGenerator":"CIQRCodeGenerator"
        let generator=CIFilter(name:n==69 ? "CIRandomGenerator":code)
        if n != 69 {
            guard !message.isEmpty,message.utf8.count<1600 else {throw AppError.input("Enter a shorter nonempty value.")}
            generator?.setValue(Data(message.utf8),forKey:"inputMessage")
        }
        guard let source=generator?.outputImage else {throw AppError.input("Cannot encode this value.")}
        let output:CIImage
        if n==69 {output=source.cropped(to:CGRect(origin:.zero,size:size))}
        else {
            let box=source.extent.insetBy(dx:-4,dy:-4)
            let factor=max(1,min(12,floor(1600/box.width)))
            output=source.composited(over:CIImage(color:.white).cropped(to:box)).transformed(by:CGAffineTransform(scaleX:factor,y:factor))
        }
        guard let cg=CIContext().createCGImage(output,from:output.extent) else {
            throw AppError.input("Could not render the image.")
        }
        return cg
    }
    static func markdown(_ line:String)->AttributedString {
        let content=String(line.drop(while:{$0=="#"}))
        return (try? AttributedString(markdown:content)) ?? AttributedString(content)
    }
    func saveMarkdown(_ url:URL)throws {try text.write(to:url,atomically:true,encoding:.utf8)}
    func render() {
        error="";image=nil
        if n==411 || n==463 {
            do {let (cg,label)=try RetailCode.render(text,upc:n==463);image=NSImage(cgImage:cg,size:.zero);error=label} catch {self.error=error.localizedDescription};return
        }
        if n==378 {
            let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".svg")
            defer {try? FileManager.default.removeItem(at:url)}
            do {try text.write(to:url,atomically:true,encoding:.utf8);image=NSImage(cgImage:try ImageEngine.load(url),size:.zero)} catch {self.error=error.localizedDescription}
        } else if [398,404,411,435,463,470,69].contains(n) {
            do { image=NSImage(cgImage:try generatedImage(text),size:.zero) }
            catch {self.error=error.localizedDescription}
        } else {image=ImageRenderer(content:artwork).nsImage}
    }
}

struct PDFPane:NSViewRepresentable {
    let document:PDFDocument?
    let presentation:Bool
    func makeNSView(context:Context)->PDFView {
        let view=PDFView()
        view.autoScales=true;view.displayMode=presentation ? .singlePage : .singlePageContinuous
        return view
    }
    func updateNSView(_ view:PDFView,context:Context) {if view.document !== document {view.document=document}}
}
