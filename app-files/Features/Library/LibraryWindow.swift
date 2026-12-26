import SwiftUI

@MainActor final class LibraryWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    init(model: AppModel,settings: @escaping ()->Void,history: @escaping ()->Void) {
        let bounds = NSScreen.main?.visibleFrame.size ?? CGSize(width:1200,height:800)
        super.init(contentRect:CGRect(x:0,y:0,width:min(1200,bounds.width),height:min(732,bounds.height)),styleMask:[.titled,.resizable,.miniaturizable,.closable,.fullSizeContentView],backing:.buffered,defer:false)
        title = "Miracle"
        collectionBehavior = [.fullScreenPrimary]
        titleVisibility = .hidden
        backgroundColor = .black
        titlebarAppearsTransparent = true
        appearance = NSAppearance(named:.darkAqua)
        isReleasedWhenClosed = false; isMovableByWindowBackground = true
        minSize = CGSize(width:780,height:550)
        let view = ToolLibrary(model:model,settings:settings,history:history,close:{ [weak self] in self?.close() },minimize:{ [weak self] in self?.miniaturize(nil) })
        let host = NSHostingView(rootView:view.ignoresSafeArea())
        if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
        contentView = host
        center()
    }
}

struct ToolEntry: Codable, Identifiable, Sendable {
    let id: Int
    let title, category, summary: String
    static let icons = ["Images":"photo","PDF":"doc.richtext","Data":"tablecells","Developer":"chevron.left.forwardslash.chevron.right","Text":"text.alignleft","Design":"paintpalette","Files":"folder","Utilities":"wrench.and.screwdriver","Business":"briefcase","Social":"bubble.left.and.bubble.right","Security":"lock.shield","Media":"play.rectangle"]
    static let all: [ToolEntry] = {
        #if SWIFT_PACKAGE
        let bundle = Bundle.main.url(forResource:"ToolCatalog",withExtension:"json") == nil ? Bundle.module : Bundle.main
        #else
        let bundle = Bundle.main
        #endif
        guard let url = bundle.url(forResource:"ToolCatalog",withExtension:"json"),let data = try? Data(contentsOf:url) else { return [] }
        return (try? JSONDecoder().decode([ToolEntry].self,from:data)) ?? []
    }()
    static let available = all.filter { tool in
        if #unavailable(macOS 13.4) { if tool.id == 109 { return false } }
        if #unavailable(macOS 14) { if tool.id == 607 { return false } }
        if (636...639).contains(tool.id) {return OnDevice.supported(tool.id)}
        return tool.ready
    }
    static let categories = available.reduce(into:[String]()) { if !$0.contains($1.category) { $0.append($1.category) } }
    var icon: String {
        let terms = title.lowercased()
        let symbols = [("compress","arrow.down.right.and.arrow.up.left"),("split","scissors"),
                       ("merge","square.stack"),("rotate","rotate.right"),("crop","crop"),
                       ("resize","arrow.up.left.and.arrow.down.right"),("encrypt","lock"),
                       ("decrypt","lock.open"),("color","eyedropper"),("gradient","circle.lefthalf.filled"),
                       ("qr code","qrcode"),("barcode","barcode"),("password","key"),
                       ("text","textformat"),("image","photo"),("audio","waveform"),
                       ("video","film"),("calculator","plus.forwardslash.minus"),("convert","arrow.triangle.2.circlepath")]
        return symbols.first { terms.contains($0.0) }?.1 ?? Self.icons[category] ?? "square.grid.2x2"
    }
    var ready: Bool { ImageRecipe.ids.contains(id) || PagePlan.modes[id] != nil ||  [118,220].contains(id) || CaptureDesk.ids.contains(id) || LiveDesk.ids.contains(id) || CreativeDesk.ids.contains(id) || FileTools.ids.contains(id) || TextTools.ids.contains(id) }
}

struct LibraryResults {
    static let everything = "All categories"
    let tools: [ToolEntry]
    let counts: [String:Int]

    init(query: String, favorites: Set<Int>?) {
        let terms = query.lowercased().split(whereSeparator: \.isWhitespace)
        let matches = ToolEntry.available.filter { tool in
            guard favorites?.contains(tool.id) ?? true else { return false }
            if terms.isEmpty { return true }
            let text = "\(tool.title) \(tool.homeTitle) \(tool.summary) \(tool.category)".lowercased()
            return terms.allSatisfy { text.contains($0) }
        }
        tools = matches
        var totals = matches.reduce(into:[String:Int]()) { $0[$1.category,default:0] += 1 }
        totals[Self.everything] = matches.count
        counts = totals
    }
    func entries(in category: String) -> [ToolEntry] {
        category == Self.everything ? tools : tools.filter { $0.category == category }
    }
}

private let crimson = MiracleTheme.selected
struct ToolLibrary: View {
    @ObservedObject var model: AppModel
    let settings,history,close,minimize: () -> Void
    @State var tab = "Home"
    @State private var subgroup = ""
    @AppStorage("intro200") private var finishedIntro=false
    @State private var setup=false
    private var batchSession:BatchSession {model.batchSession}
    @State private var batchOpen=false
    @State private var session=UUID()
    @State private var palette = false
    @State private var inputs:[URL] = []
    @AppStorage("library.recents") private var recents = ""
    private func openTool(_ tool:ToolEntry) {
        selected = tool
        let ids = recents.split(separator:",").compactMap { Int($0) }.filter { $0 != tool.id }
        recents = ([tool.id]+ids.prefix(4)).map(String.init).joined(separator:",")
        palette = false
    }
    private func togglePin(_ item:ToolEntry) {
        var values=favorites
        if !values.insert(item.id).inserted {values.remove(item.id)}
        pins=values.sorted().map(String.init).joined(separator:",")
    }
    private func runTool(_ entry:ToolEntry,_ urls:[URL]){
        inputs=urls;model.selected=urls
        session=UUID()
        openTool(entry)
    }
    private func receive(_ urls:[URL]) {
        guard !urls.isEmpty else {return}
        inputs = urls
        model.selected = urls
        selected = nil
        tab = "Home"
    }
    @State private var category = "All categories"
    @State private var query = ""
    @State private var selected: ToolEntry?
    @AppStorage("library.pins") private var pins = ""
    @FocusState private var searching: Bool
    private var favorites: Set<Int> { Set(pins.split(separator:",").compactMap { Int($0) }) }
    @State private var quickMode:WheelMode = .convert
    @AppStorage("library.sortByName") private var alphabetical = true
    private func navigate(_ name:String) {
        switch name {
        case "Replay Intro":model.showIntro=true
        case "Settings":settings()
        case "History":history()
        case "Float Shelf":model.showShelf?()
        case "Pipeline":
            if let tool = ToolEntry.available.first(where:{$0.id == 611}) { openTool(tool) }
        default:
            selected = nil
            subgroup = ""
            category = LibraryResults.everything
            tab = name
            query = ""
        }
    }
    private var header:some View {
        HStack(spacing:12) {
            Image(nsImage: MiracleTheme.logo).resizable().scaledToFit().frame(width:29,height:29)
            Text("Miracle").font(.headline)
            Spacer()
            Button {palette = true} label:{Text("⌘ K").frame(width:74,height:30).panel(16)}.keyboardShortcut("k")
            Button(action:history){Image(systemName:"clock").frame(width:24,height:30)}.help("History")
            Button(action:settings){Image(systemName:"gearshape").frame(width:24,height:30)}.help("Settings")
        }.padding(.leading,84).padding(.trailing,20).frame(height:60)
        .overlay {
            HStack(spacing:2) {
                ForEach(["Home","All Tools","Quick Actions","Presets"],id:\.self) { name in
                    Button {navigate(name)} label:{
                        Text(name).font(.system(size:12,weight:tab == name ? .bold:.medium))
                            .foregroundStyle(MiracleTheme.text.opacity(tab == name ? 1:0.76))
                            .padding(.horizontal,15).frame(height:30)
                            .background(tab == name ? crimson:.clear,in:Capsule()).contentShape(Capsule())
                    }
                }
            }.padding(2).panel(19,.black)
        }.background(Color(rgb:0x0b0c16))
    }
    private var sidebar:some View {
        let names = ["Home","All Tools","Favorites","Quick Actions","Presets","Pipeline","Studios","History","Settings"]
        let icons = ["house","square.grid.2x2","star","bolt","square.3.layers.3d","arrow.triangle.2.circlepath","folder","clock","gearshape"]
        return ScrollView {
            VStack(alignment:.leading,spacing:4) {
                Text("WORKSPACE").font(.system(size:10,weight:.bold)).foregroundStyle(.secondary).padding(9)
                ForEach(names.indices,id:\.self) { i in
                    Button {navigate(names[i])} label:{
                        HStack(spacing:9) {
                            Image(systemName:icons[i]).frame(width:17).opacity(tab == names[i] ? 1:0.7)
                            Text(names[i]).font(.system(size:12,weight:tab == names[i] ? .bold:.medium))
                            Spacer()
                        }.padding(.horizontal,12).frame(height:34)
                            .background(tab == names[i] ? crimson:.clear,in:RoundedRectangle(cornerRadius:9))
                            .contentShape(Rectangle())
                    }
                }
            }.padding(11)
        }.frame(width:204).background(Color(white:0.048))
    }
    var body: some View {
        let recent = recents.split(separator:",").compactMap { id in ToolEntry.available.first { String($0.id) == id } }
        let pinned = ToolEntry.available.filter { favorites.contains($0.id) }
        VStack(spacing:0) {
            if model.showIntro {
                Entrance { finishedIntro=true;model.showIntro=false;tab="Home" }
            } else {
            header
            Divider()
            Group {
                if tab=="Home" && selected==nil {
                HomeDesk(recent:recent,pinned:pinned,files:$inputs,run:runTool,navigate:navigate,pin:togglePin)
                    .background(Button("Search"){palette=true}.keyboardShortcut("k").opacity(0))
                } else if let tool = selected {
                    ToolWorkspace(tool:tool,model:model,back:{selected=nil},initial:inputs,openRelated:openTool).id(tool.id).id(session)
                } else if tab == "Presets" {
                    PresetGallery(preferences:model.settings,customize:settings)
                } else {
                    HStack(spacing:0) {
                        if tab != "All Tools" {sidebar;Divider()}
                        switch tab {
                        case "Quick Actions":
                            GeometryReader { area in ScrollView {WelcomeView(model:model,mode:$quickMode,inputs:$inputs,open:openTool).frame(width:area.size.width)} }
                        default:catalog(recent,pinned)
                        }
                    }
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
            Divider()
            HStack {
                Label("On-device  ·  Local processing",systemImage:"lock.shield")
                Spacer()
                Button("Batch conversions"){
                    if !inputs.isEmpty {batchSession.add(inputs)}
                    batchOpen=true
                }
                Button("Optional downloads"){setup=true}
                Button("Float shelf"){model.showShelf?()}
                Divider().frame(height:11)
                Text("MIRACLE 2.0").font(.custom("Doto",size:12).bold()).foregroundStyle(Color(rgb:0x8fa0ff))
            }.font(.caption).foregroundStyle(.secondary).padding(.horizontal,22).frame(height:35)
            }
        }.buttonStyle(.plain).tint(crimson).foregroundStyle(MiracleTheme.text)
        .background(Color(rgb:0x050610)).environment(\.colorScheme,.dark)
        .onDrop(of:[.fileURL],isTargeted:nil) { providers in receiveFiles(providers,completion:receive); return true }
        .onReceive(model.$incoming) { urls in
            guard !urls.isEmpty else {return}
            receive(urls)
            DispatchQueue.main.async {model.incoming=[]}
        }
        .alert("What’s new in Miracle 2.0",isPresented:$model.showChanges) {
            Button("OK"){}
        } message:{ Text("Choose tools from the new home screen, customize drag shortcuts and install Office only when needed.") }
        .task(id:model.editorRequest?.id) {
            guard let request=model.editorRequest else {return}
            setup=false
            receive(request.files)
            session=request.id
            openTool(request.tool)
            model.editorRequest=nil
        }
        .sheet(isPresented:$batchOpen){BatchDesk(model:model,session:batchSession)}
        .sheet(isPresented:$setup) { OptionalDownloads() }
        .sheet(isPresented:$palette) {
            CommandSearch(recent:recent,pinned:pinned,open:openTool,action:{ name in palette=false;navigate(name) })
        }
    }

    private func catalog(_ recent:[ToolEntry],_ pinned:[ToolEntry])->some View {
        let saved = favorites
        let studio = Set(ToolEntry.available.filter {CreativeDesk.ids.contains($0.id) || CaptureDesk.ids.contains($0.id) || [118,220].contains($0.id)}.map(\.id))
        let results = LibraryResults(query:query,favorites:tab == "Favorites" ? saved : tab == "Studios" ? studio:nil)
        let matches = results.entries(in:category)
        let matching = subgroup.isEmpty ? matches : matches.filter { $0.section == subgroup }
        let groups = Dictionary(grouping:matching,by:\.category)
        return HStack(spacing:0) {
            if tab == "All Tools" {
                    ScrollView {
                        VStack(alignment:.leading,spacing:4) {
                            Text("WORKSPACE").font(.system(size:10,weight:.bold)).tracking(1.2)
                                .foregroundStyle(.secondary).padding(.leading,12).padding(.vertical,10)
                            ForEach([LibraryResults.everything]+ToolEntry.categories,id:\.self) { group in
                                CategoryRow(name:group,count:results.counts[group,default:0],selected:category == group) {
                                    category = group; subgroup = ""
                                }
                                if group == category && ["Images","Developer"].contains(group) {
                                    ForEach(Set(matches.map(\.section)).sorted(),id:\.self) { section in
                                        Button { subgroup = subgroup == section ? "" : section } label: {
                                            HStack {Text(section); Spacer(); Text(String(matches.filter{$0.section == section}.count))}
                                                .padding(.leading,38).padding(.trailing,15).frame(height:24).contentShape(Rectangle())
                                                .foregroundStyle(subgroup == section ? crimson : .secondary)
                                        }
                                    }
                                }
                                if group == LibraryResults.everything { Divider().padding(.vertical,5).padding(.horizontal,8) }
                            }
                        }.padding(12)
                    }.frame(width:204).background(Color(white:0.048))
                    Divider()
            }
                    VStack(spacing:16) {
                        HStack(spacing:12) {
                            VStack(alignment:.leading,spacing:4) {
                                Text(category == LibraryResults.everything ? tab : category)
                                    .font(.system(size:32,weight:.bold)).lineLimit(1).minimumScaleFactor(0.75)
                                Text("\(matching.count) \(matching.count == 1 ? "tool" : "tools")")
                                    .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            Spacer(minLength:0)
                            HStack(spacing:9) {
                                Image(systemName:"magnifyingglass").foregroundStyle(searching ? crimson : Color.secondary)
                                TextField("Search tools",text:$query).textFieldStyle(.plain).focused($searching)
                                    .onSubmit { if let first = matching.first {openTool(first)} }
                                if !query.isEmpty {
                                    Button { query = "" } label: { Image(systemName:"xmark.circle.fill") }.help("Clear search")
                                }
                                Button("⌘ F") { searching = true }.keyboardShortcut("f").font(.caption)
                                    .foregroundStyle(.secondary).padding(4).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:6))
                            }.padding(.horizontal,13).frame(maxWidth:380,minHeight:46)
                                .panel(12,.black)
                                .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(searching ? crimson : .clear).allowsHitTesting(false))
                        }.padding(.horizontal,2)
                        GeometryReader { bounds in ScrollView { VStack {
                            if tab == "All Tools" && query.isEmpty && category == LibraryResults.everything {
                                ToolStrip(label:"Pinned",tools:pinned,open:openTool)
                                ToolStrip(label:"Recently used",tools:Array(recent.prefix(5)),open:openTool)
                            }
                            if matching.isEmpty { Text(tab == "Favorites" && saved.isEmpty ? "Star a tool to keep it here." : "No matching tools.").padding(32) }
                            ForEach(ToolEntry.categories.filter {groups[$0] != nil},id: \.self) { group in
                                let entries = groups[group] ?? []
                                Divider()
                                HStack {
                                    Text(group.uppercased()+" TOOLS").font(.caption.bold())
                                    Spacer()
                                    Menu(alphabetical ? "Sort by name":"Catalog order") {
                                        Button("Name"){alphabetical = true}
                                        Button("Catalog order"){alphabetical = false}
                                    }.menuStyle(.borderlessButton).fixedSize()
                                }.foregroundStyle(.secondary).padding(.vertical,8)
                                LazyVGrid(columns:[GridItem(.adaptive(minimum:242),spacing:14)],spacing:14) {
                                ForEach(alphabetical ? entries.sorted{$0.title.localizedStandardCompare($1.title) == .orderedAscending}:entries) { entry in
                                    ToolCard(entry:entry,pinned:saved.contains(entry.id),open:{ openTool(entry) }) {
                                        togglePin(entry)
                                    }.onDrop(of:[.fileURL],isTargeted:nil){ providers in
                                        receiveFiles(providers){runTool(entry,$0)};return true
                                    }
                                }
                                }.padding(.bottom,15)
                            }
                        }.frame(width:bounds.size.width) }.id(category+tab+query+subgroup) }
                    }.padding(22)
        }
    }
}

private struct CategoryRow: View {
    let name: String
    let count: Int
    let selected: Bool
    let choose: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action:choose) {
            HStack(spacing:9) {
                Image(systemName:ToolEntry.icons[name] ?? "square.grid.2x2")
                    .font(.system(size:14,weight:.medium)).frame(width:19)
                Text(name).font(.system(size:12,weight:selected ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength:1)
                Text(String(count)).font(.system(size:11,weight:.medium,design:.rounded).monospacedDigit())
                    .frame(minWidth:21)
                    .foregroundStyle(selected ? MiracleTheme.text : MiracleTheme.text.opacity(0.65))
            }.foregroundStyle(selected ? MiracleTheme.text : MiracleTheme.text.opacity(hover ? 1 : 0.8))
                .padding(.horizontal,11).frame(height:34).contentShape(Rectangle())
                .background(selected ? crimson : .white.opacity(hover ? 0.065 : 0),in:RoundedRectangle(cornerRadius:9,style:.continuous))
        }.accessibilityLabel("\(name), \(count) tools")
            .onHover { hover = $0 }
    }
}

private struct ToolCard: View {
    let entry: ToolEntry
    let pinned: Bool
    let open,pin: () -> Void
    @State private var hover = false
    var body: some View {
        ZStack(alignment:.topTrailing) {
            Button(action:open) {
                VStack(alignment:.leading,spacing:10) {
                    Image(systemName:entry.icon).font(.system(size:16,weight:.medium)).foregroundStyle(.white)
                        .frame(width:52,height:52)
                        .background(RadialGradient(colors:[Color(rgb:0x96CECE),Color(rgb:0x263AA1),Color(rgb:0x101444)],center:.top,startRadius:0,endRadius:40),in:Circle())
                        .overlay(Circle().stroke(.white.opacity(0.24)))
                    Text(entry.title).font(.custom("Manrope",size:18).bold()).foregroundStyle(Color(rgb:0x5468ff)).lineLimit(2)
                    Text(entry.summary).font(.system(size:13)).foregroundStyle(.white.opacity(0.66)).lineLimit(3)
                    Spacer(minLength:0)
                    Divider()
                    HStack {
                        Text(entry.category).font(.caption).foregroundStyle(.white.opacity(0.65)).padding(.horizontal,7).padding(.vertical,4).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:6))
                        Spacer()
                        Text("Run")
                        Image(systemName:"chevron.right").font(.caption)
                    }.foregroundStyle(Color(rgb:0x5468ff))
                }.multilineTextAlignment(.leading).padding(22).frame(maxWidth:.infinity,alignment:.leading).frame(height:264).contentShape(Rectangle())
            }.help(entry.summary)
            Button(action:pin) {
                Image(systemName:pinned ? "star.fill":"star").foregroundStyle(pinned ? crimson:.white.opacity(0.45)).padding(19)
            }.help("Toggle favorite")
        }.background(RadialGradient(colors:[Color(rgb:hover ? 0x202F72:0x161a3a),Color(rgb:0x0a0a0c)],center:.topTrailing,startRadius:0,endRadius:155),in:RoundedRectangle(cornerRadius:28,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:28,style:.continuous).strokeBorder(hover ? crimson : .white.opacity(0.1)).allowsHitTesting(false))
        .offset(y:hover ? -2:0)
        .animation(.easeOut(duration:0.14),value:hover)
        .onHover { hover = $0 }
    }
}

extension ToolEntry {
    var section:String {
        let groups:[(String,[String])] = category == "Images" ?
        [("Batch",["batch"]),("Mockups",["mockup","frame","screenshot"]),("Generate",["generator","maker","creator"]),("Convert",[" to ","converter","export"]),("Effects",["blur","effect","filter","pixel","shadow","vintage","noise","color"])] :
        [("Formats",["json","yaml","xml","csv","sql"]),("Web",["html","css","url","http","svg"]),("Encoding",["base","encode","decode","hex"]),("Security",["hash","token","jwt","key","hmac","certificate"]),("Time",["time","date"])]
        return groups.first { group in group.1.contains { title.lowercased().contains($0) } }?.0 ?? (category == "Images" ? "Edit":"Other")
    }
    static func relevant(_ files:[URL])->[ToolEntry] {
        let kinds = Set(files.map(ContextActionEngine.context))
        var ids = [226,382,385,391,610]
        if kinds == ["pdf"] {ids = [600,601,636,637,638,121,602,603,604,605,606]}
        if kinds == ["image"] {ids = [600,607,608,609,611,612,613,50]}
        if kinds == ["audio"] {ids = [639,625,628,629,524,536]}
        if kinds == ["video"] {ids = [639,626,627,530,533,545]}
        if kinds == ["archive"] {ids = [381,392]}
        if files.allSatisfy({$0.pathExtension.lowercased()=="csv"}) {ids = [614,615,616,617,618]}
        if files.allSatisfy({$0.pathExtension.lowercased()=="xlsx"}) {ids = [619,113]}
        if files.allSatisfy({$0.hasDirectoryPath}) {ids = [620,621,622,391]}
        return ids.compactMap { id in available.first{$0.id == id} }
    }
}
struct ToolStrip:View {
    let label:String
    let tools:[ToolEntry]
    let open:(ToolEntry)->Void
    var body:some View {
        if !tools.isEmpty {
            HStack {
                Text(label).font(.caption.bold()).foregroundStyle(.secondary).frame(width:86,alignment:.leading)
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack {
                        ForEach(tools) { t in
                            Button {open(t)} label:{Label(t.title,systemImage:t.icon).font(.callout).padding(9).background(crimson.opacity(0.1),in:Capsule())}
                        }
                    }
                }
            }.padding(.bottom,6)
        }
    }
}
struct CommandSearch:View {
    let recent,pinned:[ToolEntry]
    let open:(ToolEntry)->Void
    let action:(String)->Void
    @State private var text = ""
    @FocusState private var focus:Bool
    @Environment(\.dismiss) var dismiss
    var body:some View {
        let results = LibraryResults(query:text,favorites:nil).tools
        VStack {
            HStack {
                Image(systemName:"magnifyingglass")
                TextField("Find a tool or action",text:$text).focused($focus).textFieldStyle(.plain).font(.title3)
                    .onSubmit { if let first = results.first { open(first) } }
                Button("Close"){dismiss()}.keyboardShortcut(.cancelAction)
            }.padding(10)
            Divider()
            ScrollView {
                if text.isEmpty {
                    ToolStrip(label:"Pinned",tools:pinned,open:open)
                    ToolStrip(label:"Recent",tools:recent,open:open)
                }
                LazyVStack(alignment:.leading,spacing:6) {
                    ForEach(["Home","Quick Actions","All Tools","Favorites","Presets","Pipeline","Studios","History","Float Shelf","Settings"].filter{text.isEmpty || $0.localizedCaseInsensitiveContains(text)},id:\.self) { name in
                        Button {action(name)} label:{Label(name,systemImage:"arrow.up.right").foregroundStyle(crimson).padding(7)}
                    }
                    ForEach(results) { entry in
                        Button {open(entry)} label:{
                            HStack {Label(entry.title,systemImage:entry.icon);Spacer();Text(entry.category).foregroundStyle(.secondary)}.padding(7).contentShape(Rectangle())
                        }
                    }
                }
            }.id(text)
        }.buttonStyle(.plain).padding(20).frame(width:540,height:450).background(MiracleTheme.glass).foregroundStyle(MiracleTheme.text).tint(crimson).preferredColorScheme(.dark).onAppear {focus = true}
    }
}

private struct HomeDesk:View {
    let recent:[ToolEntry]
    let pinned:[ToolEntry]
    @Binding var files:[URL]
    let run:(ToolEntry,[URL])->Void
    let navigate:(String)->Void
    let pin:(ToolEntry)->Void
    @State private var current="All Tools"
    @State private var query=""
    @State private var hover=false
    static let sections=["PDF & Docs","Images","Video & Audio","Files & Data"]
    static let everyday=[109,121,601,128,158,60,600,39,43,88,607,530,704,435]
    @ObservedObject private var downloads=OfficeDownloads.shared
    private var groups:[[Int]] {
        let office=downloads.ready || FileManager.default.isExecutableFile(atPath:EngineLocator.office.path)
        return [[121,159,123,109,72,142,601,128,158,149,148,60,600]+(office ? [162,113,147]:[]),
                        [44,39,43,52,45,53,15,607,59,612,50,88,4,535],
                        [546,530,545,550,704,538,523,524,521,536,543],
                        [391,392,382,384,388,385,226,387,200,435,600,212]]
    }
    private func entries(_ ids:[Int])->[ToolEntry] {
        ids.compactMap {id in ToolEntry.available.first{$0.id==id}}
    }
    private func choose(_ urls:[URL]){
        files=urls;query="";current="All Tools"
    }
    private func pick(){
        let panel=NSOpenPanel()
        panel.allowsMultipleSelection=true
        if panel.runModal() == .OK {choose(panel.urls)}
    }
    private func nav(_ name:String,_ label:String)->some View {
        Button {
            query=""
            if ["Settings","Quick Actions","Presets","History","Catalog","Replay Intro"].contains(name) {
                navigate(name=="Catalog" ? "All Tools":name)
            } else { current=name;files=[] }
        } label:{
            Text(label).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,12).padding(.vertical,8)
                .background(current==name ? crimson:Color.clear,in:RoundedRectangle(cornerRadius:10))
                .contentShape(Rectangle())
        }.accessibilityAddTraits(current==name ? .isSelected:[])
    }
    private var navigation:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:4) {
                Text("CATEGORIES").font(.custom("Doto",size:12).bold()).padding(10)
                nav("All Tools","Home")
                nav("Catalog","All Tools · "+String(ToolEntry.available.count))
                ForEach(Self.sections.indices,id:\.self) { i in
                    nav(Self.sections[i],Self.sections[i]+" · "+String(entries(groups[i]).count))
                }
                ForEach(["Notes","Vault","Settings"],id:\.self){nav($0,$0)}
                Divider().padding(.vertical,10)
                Text("SYSTEM").font(.custom("Doto",size:12).bold()).padding(10)
                nav("Settings","On-device Engine")
                nav("Replay Intro","Replay Intro   ↺")

                ForEach(["Favorites","Quick Actions","Presets","History"],id:\.self){nav($0,$0)}
            }.padding(.horizontal,10).padding(.vertical,16)
        }.frame(width:200)
    }
    private var hero:some View {
        HStack(spacing:20) {
            VStack(alignment:.leading,spacing:10) {
                Text("● \(ToolEntry.all.count) TOOLS · ZERO UPLOADS").font(.custom("Doto",size:11).bold())
                    .padding(.horizontal,12).padding(.vertical,5).background(crimson.opacity(0.14),in:Capsule())
                VStack(alignment:.leading,spacing:0) {
                    Text("Drop a file.")
                    Text("Pick what’s next.").foregroundStyle(Color(rgb:0xc3ceff))
                }.font(.custom("Manrope",size:40).weight(.heavy)).tracking(-1.4).lineLimit(1).minimumScaleFactor(0.55)
                Text("Every conversion, OCR scan, and compression runs privately on your Mac.").font(.custom("Manrope",size:14)).foregroundStyle(Color(rgb:0x9b9faf))
            }.frame(maxWidth:.infinity,alignment:.leading)
            Button(action:pick) {
                VStack(spacing:8) {
                    Image(systemName:"arrow.up.to.line").frame(width:48,height:48)
                        .background(LinearGradient(colors:[Color(rgb:0x86aeb0),Color(rgb:0x27359c),Color(rgb:0x151c58)],startPoint:.top,endPoint:.bottom),in:Circle())
                    Text("Drop any file here").font(.custom("Manrope",size:14).bold())
                    Text("Or click to choose files").font(.custom("Manrope",size:12)).foregroundStyle(.secondary)
                }.frame(maxWidth:.infinity,minHeight:164)
                    .background(Color(rgb:0x0a0a0c),in:RoundedRectangle(cornerRadius:22))
                    .overlay(RoundedRectangle(cornerRadius:22).stroke(hover ? crimson:Color(rgb:0x3a418a),style:StrokeStyle(lineWidth:1.5,dash:[5])))
            }
        }.padding(28).background(LinearGradient(stops:[.init(color:Color(rgb:3),location:0.4),.init(color:Color(rgb:0x1b2275),location:1)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:28))
        .onDrop(of:[.fileURL],isTargeted:$hover){ providers in receiveFiles(providers,completion:choose);return true }
    }
    private func tiles(_ title:String,_ items:[ToolEntry])->some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Text(title).font(.custom("Manrope",size:20).bold())
                Spacer()
                if title=="Everyday tools" { Button("All \(ToolEntry.all.count) tools ›"){navigate("All Tools")}.foregroundStyle(Color(rgb:0x8fa0ff)) }
            }
            LazyVGrid(columns:[GridItem(.adaptive(minimum:252),spacing:16)],spacing:16) {
                ForEach(items) { item in
                    ToolCard(entry:item,pinned:pinned.contains{$0.id==item.id},open:{run(item,files)},pin:{pin(item)})
                    .onDrop(of:[.fileURL],isTargeted:nil){ providers in
                        receiveFiles(providers){run(item,$0)};return true
                    }
                }
            }
        }.padding(.bottom,24)
    }
    @ViewBuilder private var content:some View {
        if current=="Notes" { MarkdownNote() }
        else if current=="Vault" {
            Text("Vault (Beta)").font(.title.bold())
            Text("Protect a file with a password or decrypt a Miracle file. Keep your password safe.").foregroundStyle(.secondary).padding(.vertical,12)
            tiles("File protection",entries([385,383]))
        } else if current=="Favorites" {
            if pinned.isEmpty { Text("Use a tile’s context menu or star a catalog card to add favorites.") }
            tiles("Favorites",pinned)
        } else if let i=Self.sections.firstIndex(of:current) { tiles(current,entries(groups[i])) }
        else {
            hero
            TextField("Search tools",text:$query).textFieldStyle(.plain).padding(12)
                .background(Color(rgb:0x0b0c16),in:RoundedRectangle(cornerRadius:12))
                .overlay(RoundedRectangle(cornerRadius:12).stroke(Color(rgb:0x262a4d))).padding(.vertical,16)
            if !files.isEmpty {
                HStack {
                    Text(files.count==1 ? files[0].lastPathComponent:"\(files.count) files").lineLimit(1)
                    Button("Clear"){files=[]}.foregroundStyle(crimson)
                    Spacer()
                    Button("Quick Actions"){navigate("Quick Actions")}.foregroundStyle(crimson)
                }.padding(.bottom,12)
            }
            if !query.isEmpty || !files.isEmpty {
                let matching=LibraryResults(query:query,favorites:nil).tools
                let list=files.isEmpty ? matching:matching.filter{ $0.matchesDrop(files) }
                if list.isEmpty {Text("No matching tools.")}
                else {tiles(files.isEmpty ? "Results":"Suggested tools",list)}
            } else {
                tiles("Everyday tools",entries(Self.everyday))
                if !recent.isEmpty {tiles("Recently used",Array(recent.prefix(5)))}

            }
        }
    }
    var body:some View {
        HStack(spacing:0) {
            navigation
            Divider()
            GeometryReader { area in
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:0){content}.padding(20).frame(width:area.size.width,alignment:.leading)
                }.id(current)
            }
        }.font(.custom("Manrope",size:16)).foregroundStyle(Color(rgb:0xeef0ff))
        .background(LinearGradient(stops:[.init(color:Color(rgb:3),location:0.4),.init(color:Color(rgb:0x141a5c),location:1)],startPoint:.topLeading,endPoint:.bottomTrailing))
        .onChange(of:files){if !$0.isEmpty {current="All Tools";query=""}}
    }
}

extension ToolEntry {
    var homeTitle:String {
        [123:"Organize Pages",128:"Edit PDF",600:"OCR",43:"Compress Image",52:"Resize Image",45:"Crop Image",53:"Rotate Image",607:"Remove Background",59:"Watermark",612:"Combine Images",50:"Metadata Remover",88:"Mark Up Screenshot",4:"Icon Maker",535:"GIF Maker",546:"Convert Video",538:"Mute Video",524:"Trim Audio",521:"Join Audio",388:"Size Analyzer",226:"Checksum",435:"QR Code"][id] ?? title
    }
    func matchesDrop(_ files:[URL])->Bool {
        let kinds=Set(files.map(FileCategory.resolve))
        if [226,382,385,391].contains(id) {return true}
        if kinds.count != 1 {return false}
        switch kinds.first {
        case .image:return [44,39,43,52,45,53,15,607,59,612,50,88,4,535,60,600].contains(id) && (id != 39 || files.allSatisfy{["heic","heif"].contains($0.pathExtension.lowercased())})
        case .pdf:return [121,159,123,109,72,142,601,128,158,149,148,600,606].contains(id)
        case .video:return [546,530,545,550,704,538,533,531,547,529,701,702].contains(id)
        case .audio:return [523,524,521,536,520,544,703,628,629].contains(id)
        case .archive:return [381,392].contains(id)
        case .slides:return id==147
        case .document:return id==162 && files.allSatisfy{["docx","doc"].contains($0.pathExtension.lowercased())} || id==119 && files.allSatisfy{["md","markdown"].contains($0.pathExtension.lowercased())}
        case .spreadsheet:return id==113 || (id==619 && files.allSatisfy{$0.pathExtension.lowercased()=="xlsx"})
        default:return Self.relevant(files).contains{$0.id==id}
        }
    }
}

private struct MarkdownNote:View {
    @State private var text=""
    @State private var loaded=false
    @State private var issue=""
    private var file:URL {FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Miracle/Notes/Note.md")}
    var body:some View {
        Text("Notes").font(.title.bold())
        TextEditor(text:$text).scrollContentBackground(.hidden).frame(minHeight:360).padding(12)
            .background(Color(rgb:0x0a0a0c),in:RoundedRectangle(cornerRadius:12)).disabled(!loaded)
            .onAppear {
                do {
                    try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
                    if FileManager.default.fileExists(atPath:file.path) {text=try String(contentsOf:file,encoding:.utf8)}
                    loaded=true
                }catch{issue=error.localizedDescription}
            }.onChange(of:text){ value in
                guard loaded else {return}
                do {try value.write(to:file,atomically:true,encoding:.utf8);issue=""}catch{issue=error.localizedDescription}
            }
        if !issue.isEmpty {Text(issue).foregroundStyle(.orange)}
        Button("Show note in Finder"){NSWorkspace.shared.activateFileViewerSelecting([file])}
    }
}
