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
            let text = "\(tool.title) \(tool.summary) \(tool.category)".lowercased()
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
    @State var tab = "Quick Actions"
    @State private var subgroup = ""
    @AppStorage("intro175") private var finishedIntro=false
    @State private var setup=false
    @State private var session=UUID()
    @State private var palette = false
    @State private var inputs:[URL] = []
    @AppStorage("library.recents") private var recents = ""
    private func openTool(_ tool:ToolEntry) {
        selected = tool
        let ids = recents.split(separator:",").compactMap { Int($0) }.filter { $0 != tool.id }
        recents = ([tool.id]+ids.prefix(11)).map(String.init).joined(separator:",")
        palette = false
    }
    private func receive(_ urls:[URL]) {
        guard !urls.isEmpty else {return}
        inputs = urls
        model.selected = urls
        selected = nil
        tab = "Quick Actions"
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
        }.background(Color(white:0.115))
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
            header
            Divider()
            Group {
                if let tool = selected {
                    ToolWorkspace(tool:tool,model:model,back:{selected=nil},initial:tab == "Quick Actions" ? inputs:[],openRelated:openTool).id(tool.id).id(session)
                } else if tab == "Presets" {
                    PresetGallery(preferences:model.settings,customize:settings)
                } else {
                    HStack(spacing:0) {
                        if tab != "All Tools" {sidebar;Divider()}
                        switch tab {
                        case "Home":
                            WorkspaceHome(recent:recent,pinned:pinned,open:openTool,navigate:navigate,choose:{ mode in
                                quickMode = mode; navigate("Quick Actions")
                            },search:{palette=true})
                        case "Quick Actions":
                            GeometryReader { area in ScrollView {WelcomeView(model:model,mode:$quickMode,inputs:$inputs,open:openTool).frame(width:area.size.width)} }
                        default:catalog(recent,pinned)
                        }
                    }
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
            Divider()
            HStack {
                Label("On-device  ·  Originals protected",systemImage:"lock.shield")
                Spacer()
                Button("Optional downloads"){setup=true}
                Button("Float shelf"){model.showShelf?()}
                Divider().frame(height:11)
                Text("Miracle 1.7.5")
            }.font(.caption).foregroundStyle(.secondary).padding(.horizontal,22).frame(height:35)
        }.buttonStyle(.plain).tint(crimson).foregroundStyle(MiracleTheme.text)
        .background(Color(white:0.035)).environment(\.colorScheme,.dark)
        .onDrop(of:[.fileURL],isTargeted:nil) { providers in receiveFiles(providers,completion:receive); return true }
        .onAppear { if !finishedIntro && model.editorRequest == nil { setup=true } }
        .task(id:model.editorRequest?.id) {
            guard let request=model.editorRequest else {return}
            setup=false
            receive(request.files)
            session=request.id
            openTool(request.tool)
            model.editorRequest=nil
        }
        .sheet(isPresented:$setup,onDismiss:{finishedIntro=true}) { OptionalDownloads() }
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
                                ToolStrip(label:"Recently used",tools:Array(recent.prefix(4)),open:openTool)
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
                                        var values = favorites
                                        if !values.insert(entry.id).inserted { values.remove(entry.id) }
                                        pins = values.sorted().map(String.init).joined(separator:",")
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
                        .frame(width:36,height:36)
                        .background(RadialGradient(colors:[Color(rgb:0x96CECE),Color(rgb:0x263AA1),Color(rgb:0x101444)],center:.top,startRadius:0,endRadius:40),in:Circle())
                        .overlay(Circle().stroke(.white.opacity(0.24)))
                    Text(entry.title).font(.system(size:15,weight:.medium)).foregroundStyle(Color(rgb:0x6380FF)).lineLimit(2)
                    Text(entry.summary).font(.system(size:13)).foregroundStyle(.white.opacity(0.66)).lineLimit(3)
                    Spacer(minLength:0)
                    Divider()
                    HStack {
                        Text(entry.category).font(.caption).foregroundStyle(.white.opacity(0.65)).padding(.horizontal,7).padding(.vertical,4).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:6))
                        Spacer()
                        Text("Run")
                        Image(systemName:"chevron.right").font(.caption)
                    }.foregroundStyle(Color(rgb:0x6380FF))
                }.multilineTextAlignment(.leading).padding(15).frame(maxWidth:.infinity,alignment:.leading).frame(height:210).contentShape(Rectangle())
            }.help(entry.summary)
            Button(action:pin) {
                Image(systemName:pinned ? "star.fill":"star").foregroundStyle(pinned ? crimson:.white.opacity(0.45)).padding(19)
            }.help("Toggle favorite")
        }.background(RadialGradient(colors:[Color(rgb:hover ? 0x202F72:0x141B39),Color(rgb:0x0B0B0C)],center:.topTrailing,startRadius:0,endRadius:155),in:RoundedRectangle(cornerRadius:22,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:22,style:.continuous).strokeBorder(hover ? crimson : .white.opacity(0.1)).allowsHitTesting(false))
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
