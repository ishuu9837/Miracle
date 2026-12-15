import SwiftUI
import PDFKit
import UniformTypeIdentifiers

struct PageDesk:View {
    let tool:ToolEntry
    @ObservedObject var model:AppModel
    @Binding var files:[URL]
    @State var plan:PagePlan
    @State private var focused:URL?
    @State private var document:PDFDocument?
    @State private var anchor:Int?
    @State private var error=""
    @State private var target=false
    @State private var dragged:URL?
    @State private var draggedPage:Int?
    private var active:URL? {if let focused,files.contains(focused){return focused};return files.first}
    private var field:Binding<String> {
        Binding(get:{active.flatMap{plan.ranges[$0]} ?? (tool.id==114 ? "odd":"")},set:{value in if let active {plan.ranges[active]=value}})
    }
    private func add(_ urls:[URL]) {
        for url in urls where url.pathExtension.lowercased()=="pdf" && !files.contains(url) {
            files.append(url)
            if tool.id==114 {plan.ranges[url]="odd"}
        }
    }
    private func move(_ url:URL,_ delta:Int) {
        guard let i=files.firstIndex(of:url),files.indices.contains(i+delta) else {return}
        files.swapAt(i,i+delta)
    }
    private func select(_ index:Int,_ list:[Int]) {
        var next=Set(list)
        if NSEvent.modifierFlags.contains(.shift),let anchor {
            next.formUnion(min(anchor,index)...max(anchor,index))
        } else if next.count==document?.pageCount && field.wrappedValue.isEmpty {
            next=[index]
        } else if !next.insert(index).inserted {next.remove(index)}
        anchor=index
        field.wrappedValue=next.isEmpty ? "none":next.sorted().map(String.init).joined(separator:",")
    }
    private var inputs:some View {
        VStack(alignment:.leading,spacing:8) {
            Button("Add PDFs…"){
                let dialog=NSOpenPanel();dialog.allowsMultipleSelection=true;dialog.allowedContentTypes=[.pdf]
                if dialog.runModal() == .OK {add(dialog.urls)}
            }.buttonStyle(.bordered)
            ScrollView {
                ForEach(files,id:\.self) { url in
                    HStack {
                        Button {focused=url} label:{Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())}
                        Button {move(url,-1)} label:{Image(systemName:"chevron.up")}.disabled(url==files.first)
                        Button {move(url,1)} label:{Image(systemName:"chevron.down")}.disabled(url==files.last)
                        Button {files.removeAll{$0==url};plan.ranges[url]=nil} label:{Image(systemName:"xmark")}
                    }.padding(9).panel(9,active==url ? MiracleTheme.selected:.tile)
                    .onDrag {dragged=url;return NSItemProvider(object:url.lastPathComponent as NSString)}
                    .onDrop(of:[.plainText],isTargeted:nil){_ in
                        guard let dragged,let i=files.firstIndex(of:dragged),let j=files.firstIndex(of:url) else {return false}
                        files.insert(files.remove(at:i),at:j);self.dragged=nil;return true
                    }
                }
            }
        }.padding(12).frame(width:230).panel()
    }
    private func grid(_ doc:PDFDocument)->some View {
        let values=(try? PagePlan.pages(field.wrappedValue,count:doc.pageCount)) ?? []
        let selected=Set(values)
        let pages=plan.mode=="Arrange" ? values:Array(1...doc.pageCount)
        return ScrollView {
            LazyVGrid(columns:[GridItem(.adaptive(minimum:98))]) {
                ForEach(pages.indices,id:\.self) { i in
                    let page=pages[i]
                    let marked=selected.contains(page)
                    Button {select(page,values)} label:{
                        VStack {
                            if let pdf=doc.page(at:page-1) {
                                Image(nsImage:pdf.thumbnail(of:CGSize(width:120,height:140),for:.cropBox)).resizable().scaledToFit()
                                    .rotationEffect(.degrees(marked && plan.mode=="Rotate" ? Double(plan.angle):0))
                                    .frame(width:80,height:98)
                            }
                            Text("Page \(page)").font(.caption)
                        }.padding(7).panel(10,marked ? MiracleTheme.selected:.tile)
                    }.onDrag {draggedPage=i;return NSItemProvider(object:String(page) as NSString)}
                    .onDrop(of:[.plainText],isTargeted:nil){_ in
                        guard plan.mode=="Arrange",let from=draggedPage,pages.indices.contains(from) else{return false}
                        var sorted=pages
                        sorted.insert(sorted.remove(at:from),at:i)
                        field.wrappedValue=sorted.map(String.init).joined(separator:",")
                        draggedPage=nil
                        return true
                    }
                }
            }
        }
    }
    var body:some View {
        VStack {
            HStack {
                Picker("Mode",selection:$plan.mode){
                    ForEach(["Merge","Pick","Remove","Ranges","Each","Every N","Arrange","Duplicate","Reverse","Rotate"],id:\.self){Text($0).tag($0)}
                }.frame(width:165)
                if plan.mode=="Every N" {Stepper("\(plan.size) pages",value:$plan.size,in:1...20000)}
                if plan.mode=="Rotate" {
                    Picker("Rotation",selection:$plan.angle){ForEach([90,180,270],id:\.self){Text("\($0)°").tag($0)}}.frame(width:145)
                    Button("↺"){plan.angle=plan.angle==90 ? 270:plan.angle-90}.keyboardShortcut("r",modifiers:.shift)
                    Button("↻"){plan.angle=plan.angle==270 ? 90:plan.angle+90}.keyboardShortcut("r",modifiers:[])
                }
                Spacer()
                if plan.mode != "Merge" {Toggle("ZIP multiple outputs",isOn:$plan.archive)}
                Button("Export"){
                    model.selected=files
                    model.run(FileOption(id:"pages",title:plan.mode+" PDF",symbol:"doc",kind:.pdfSplit),parameters:JobParameters(pagePlan:plan))
                }.buttonStyle(.borderedProminent).disabled(files.isEmpty || model.running)
            }
            HStack {
                inputs
                VStack(alignment:.leading) {
                    if let document {
                        Text(active?.lastPathComponent ?? "").bold()
                        TextField("Pages for this file, e.g. 1-3, 5, 8-",text:field).textFieldStyle(.roundedBorder)
                        HStack {
                            ForEach(["All","None","Odd","Even"],id:\.self){name in Button(name){field.wrappedValue=name.lowercased()}.buttonStyle(.bordered)}
                            Spacer()
                            Text("\(document.pageCount) pages").foregroundStyle(.secondary)
                        }
                        Text(plan.mode=="Arrange" ? "Drag thumbnails to reorder pages. Repeat a page number to duplicate it." : "Click to select pages. Shift-click to extend the selection. Blank includes all pages.").font(.caption).foregroundStyle(.secondary)
                        grid(document)
                    } else {Text(error.isEmpty ? "Drop PDFs here":error).frame(maxWidth:.infinity,maxHeight:.infinity)}
                }.padding(12)
            }
        }.onDrop(of:[.fileURL],isTargeted:$target){providers in receiveFiles(providers,completion:add);return true}
        .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(target ? MiracleTheme.selected:.clear).allowsHitTesting(false))
        .onChange(of:files){urls in if tool.id==114 {for url in urls where plan.ranges[url]==nil {plan.ranges[url]="odd"}}}
        .task(id:active) {
            document=nil;anchor=nil;error=""
            guard let active else {return}
            do {document=try PDFEngine.open(active)}catch {self.error=error.localizedDescription}
        }
    }
}
