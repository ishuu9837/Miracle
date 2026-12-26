import PDFKit
import SwiftUI

struct SourceDesk:View {
    let tex:Bool
    @State private var project:[String:String] = [:]
    @State private var path = ""
    static func loadProject(_ url:URL)throws->[String:String] {
        try sources(in: ArchiveEngine.readEntries(url))
    }
    static func sources(in entries:[String:Data]) throws -> [String:String] {
        var sources=[String:String]()
        for (key,data) in entries where key.lowercased().hasSuffix(".tex") && !key.hasPrefix("__MACOSX/") {
            guard data.count <= 200000,let value=String(data:data,encoding:.utf8) else {throw AppError.input("Use UTF-8 TeX files up to 200 KB each.")}
            sources[key]=value
        }
        guard !sources.isEmpty else {throw AppError.input("No TeX files found in this ZIP.")}
        return sources
    }
    @State private var pdf:PDFDocument?
    @State private var bytes:Data?
    @State private var xe = false
    @State private var busy = false
    @State private var assets:[String:Data] = [:]
    @State private var main = ""

    private func invalidate() { pdf=nil; bytes=nil; error="" }
    private func compile() {
        invalidate()
        if !path.isEmpty {project[path]=source}
        let text = project[main] ?? source
        let prefix = main.lastIndex(of:"/").map { String(main[...$0]) } ?? ""
        var inputs = assets
        for (key,value) in project {inputs[key]=Data(value.utf8)}
        var local = [String:Data]()
        for (key,value) in inputs where key != main && !key.hasPrefix("__MACOSX/") {
            if !main.contains("/") {local[key]=value}
            else if key.hasPrefix(prefix) {local[String(key.dropFirst(prefix.count))]=value}
        }
        busy=true
        Task {
            defer { busy=false }
            do {
                let data=try await OfflineTeX.shared.compile(source:text,files:local,xe:xe)
                guard let document=PDFDocument(data:data),document.pageCount>0 else {throw AppError.engine("No readable pages.")}
                bytes=data; pdf=document
            } catch {self.error=error.localizedDescription}
        }
    }
    @State private var source=""
    @State private var markup="<h1>Miracle</h1><p>Design in real time.</p>"
    @State private var error=""
    private var preview:String {
            return markup.replacingOccurrences(of:"(?i)<(?:br/?|/h[1-6]|/p|/div)>",with:"\n",options:.regularExpression)
                .replacingOccurrences(of:"<[^>]{1,256}>",with:"",options:.regularExpression)
    }
    private var styles:[String:String] {
        var result=[String:String]()
        for part in source.split(whereSeparator:{"{};".contains($0)}) {
            let pair=part.split(separator:":",maxSplits:1)
            if pair.count==2 {result[pair[0].trimmingCharacters(in:.whitespacesAndNewlines)]=pair[1].trimmingCharacters(in:.whitespacesAndNewlines)}
        }
        return result
    }
    var body:some View {
        VStack(alignment:.leading) {
            Text(tex ? "Compile on your Mac with bundled TeX packages. ZIP projects use main.tex when present." : "Live single-block preview. All selectors share one style. Supports six-digit hex colors, font size, padding, weight and radius in pixels.").foregroundStyle(.secondary)
            if tex {
                HStack {
                    Picker("Engine",selection:$xe) { Text("pdfLaTeX").tag(false);Text("XeLaTeX").tag(true) }
                        .pickerStyle(.segmented).frame(width:225)
                    if !project.isEmpty {
                        Picker("Root",selection:$main) { ForEach(project.keys.sorted(),id:\.self){Text($0).tag($0)} }.frame(maxWidth:200)
                    }
                    Spacer()
                    Button(busy ? "Compiling…" : "Compile PDF"){compile()}.buttonStyle(.borderedProminent).disabled(source.isEmpty)
                    Button("Copy PDF"){
                        if let bytes {NSPasteboard.general.clearContents();NSPasteboard.general.setData(bytes,forType:.pdf)}
                    }.disabled(bytes == nil)
                    Button("Export PDF…"){save(true)}.disabled(bytes == nil)
                }
            }
            HStack {
                VStack {
                    if tex {
                        HStack {
                            ForEach(["section","subsection","textbf","emph"],id:\.self) { name in
                                Button(name) {source=source.replacingOccurrences(of:"\\end{document}",with:"")+"\n\\\(name){}\n\\end{document}"}
                            }
                        }
                    } else {Text("HTML");editor($markup);Text("CSS")}
                    if tex {TeXEditor(text:$source).clipShape(RoundedRectangle(cornerRadius:12,style:.continuous))}
                    else {editor($source)}
                }
                if tex {
                    if let pdf {PDFPane(document:pdf,presentation:false).clipShape(RoundedRectangle(cornerRadius:12,style:.continuous))}
                    else {
                        VStack(spacing:12) {
                            if busy {ProgressView()} else {Image(systemName:"doc.richtext").font(.largeTitle)}
                            Text(busy ? "Typesetting…" : "Compile to preview your PDF").foregroundStyle(.secondary)
                        }.frame(maxWidth:.infinity,maxHeight:.infinity).background(.black.opacity(0.3),in:RoundedRectangle(cornerRadius:12,style:.continuous))
                    }
                } else {
                    ScrollView {sample(styles).padding()}.frame(maxWidth:.infinity,maxHeight:.infinity).background(.white,in:RoundedRectangle(cornerRadius:18,style:.continuous))
                }
            }
            HStack {
                if !project.isEmpty {
                    Picker("File",selection:Binding(get:{path},set:{ next in
                        project[path]=source;path=next;source=project[next] ?? ""
                    })) {ForEach(project.keys.sorted(),id:\.self){Text($0).tag($0)}}.labelsHidden().frame(maxWidth:160)
                }
                Button(tex ? "Open .tex or ZIP…":"Load CSS…") {
                    let panel=NSOpenPanel()
                    if panel.runModal() == .OK,let url=panel.url {
                        do {
                            error = ""
                            if tex && url.pathExtension.lowercased()=="zip" {
                                let entries = try ArchiveEngine.readEntries(url)
                                let files = try Self.sources(in: entries)
                                assets = entries
                                invalidate()
                                let names = files.keys.sorted()
                                path = names.first { ($0 as NSString).lastPathComponent.lowercased()=="main.tex" } ?? names[0]
                                main = path;project = files; source = files[path] ?? ""
                                return
                            }
                            let data=try NativeTools.bounded(url)
                            guard data.count<=200_000 else {throw AppError.input("Use source up to 200 KB.")}
                            invalidate();assets=[:];main="";project = [:];path = "";source=String(decoding:data,as:UTF8.self)
                        } catch {self.error=error.localizedDescription}
                    }
                }
                Button(tex ? "Save .tex…":"Save CSS…") {save(false)}
                Button("Clear"){invalidate();project=[:];assets=[:];path="";main="";source="";markup="";error=""}
            }.buttonStyle(.bordered)
            if !error.isEmpty {ScrollView {Text(error).font(.system(.caption,design:.monospaced)).textSelection(.enabled)}.frame(maxHeight:100)
            }
        }.disabled(busy)
        .onChange(of:source){ _ in invalidate() }
        .onChange(of:xe){ _ in invalidate() }
        .onChange(of:main){ _ in invalidate() }
        .onAppear {
            guard source.isEmpty && project.isEmpty else {return}
            source=tex ? "\\documentclass{article}\n\\begin{document}\n\\section{Hello}\nMiracle\n\\end{document}" : "body {\n  background: #101010;\n  color: #C51E3A;\n  font-size: 26px;\n  font-weight: bold;\n  padding: 32px;\n  border-radius: 20px;\n}"
        }
    }
    func editor(_ value:Binding<String>)->some View {
        TextEditor(text:value).font(.system(.body,design:.monospaced)).scrollContentBackground(.hidden).padding(12).background(.black.opacity(0.3),in:RoundedRectangle(cornerRadius:16,style:.continuous))
    }
    func sample(_ css:[String:String])->some View {
        func px(_ key:String,_ fallback:CGFloat)->CGFloat {
            guard let raw=css[key],let n=Double(raw.replacingOccurrences(of:"px",with:"")),n.isFinite else {return fallback}
            return min(160,max(0,n))
        }
        func color(_ key:String,_ fallback:Color)->Color {
            guard let raw=css[key],raw.count==7,raw.first=="#",let n=Int(raw.dropFirst(),radix:16) else {return fallback}
            return Color(red:Double((n>>16)&255)/255,green:Double((n>>8)&255)/255,blue:Double(n&255)/255)
        }
        return Text(preview).font(.system(size:max(1,px("font-size",16)),weight:css["font-weight"]=="bold" ? .bold:.regular))
            .foregroundStyle(color("color",.black)).padding(px("padding",0))
            .background(color("background",color("background-color",.white)),in:RoundedRectangle(cornerRadius:px("border-radius",0),style:.continuous))
    }
    func save(_ pdf:Bool) {
        let panel=NSSavePanel()
        panel.nameFieldStringValue=pdf ? "Document.pdf":tex ? "Document.tex":"Style.css"
        guard panel.runModal() == .OK,let url=panel.url else {return}
        do {
            if pdf {
                guard let bytes else {return}
                try bytes.write(to:url,options:.atomic)
            } else {try source.write(to:url,atomically:true,encoding:.utf8)}
            error=""
        } catch {self.error=error.localizedDescription}
    }
}
