import SwiftUI

private extension Color {
    // The library always uses dark materials. Avoid system secondary dimming over bright windows.
    static let librarySecondary = Color.white.opacity(0.90)
}

private struct LibraryBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        if opaque { Color(nsColor: .windowBackgroundColor) }
        else { BehindWindowMaterial() }
    }
}

private struct BehindWindowMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .underWindowBackground
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

private extension View {
    func searchFieldSurface() -> some View {
        background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
    }
}

@MainActor final class LibraryWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    init(model: AppModel,settings: @escaping ()->Void,history: @escaping ()->Void) {
        let bounds = NSScreen.main?.visibleFrame.size ?? CGSize(width:1200,height:800)
        super.init(contentRect:CGRect(x:0,y:0,width:min(1200,bounds.width),height:min(732,bounds.height)),styleMask:[.titled,.resizable,.miniaturizable,.closable,.fullSizeContentView],backing:.buffered,defer:false)
        title = "Miracle"
        collectionBehavior = [.fullScreenPrimary]
        titleVisibility = .hidden
        isOpaque = false
        backgroundColor = .clear
        titlebarAppearsTransparent = true
        appearance = NSAppearance(named:.darkAqua)
        isReleasedWhenClosed = false; isMovableByWindowBackground = true
        let view = ToolLibrary(model:model,settings:settings,history:history,close:{ [weak self] in self?.close() },minimize:{ [weak self] in self?.miniaturize(nil) })
        let host = NSHostingView(rootView:view.frame(minWidth:780,minHeight:550).ignoresSafeArea())
        if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
        contentView = host
        minSize = CGSize(width:780,height:550)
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
    // Sample passes documented in the supplied December 28 Miracle 2.0 audit.
    static let audited:Set<Int> = [179,312,313,318,319,320,323,326,331,333,336,340,341,342,345,350,353,354,355,359]
    var inputKind:String {
        if MathTools.hints[id] != nil {return "Numbers"}
        if CaptureDesk.ids.contains(id) {return "Capture"}
        if [390,391,620,621,622].contains(id) {return "Folder"}
        if ImageRecipe.ids.contains(id) {return "Image"}
        if PagePlan.modes[id] != nil {return "PDF"}
        if FileTools.ids.contains(id) {return "File"}
        if TextTools.ids.contains(id) {return "Text"}
        return "Interactive"
    }
    private static let symbolsByID = [600:"text.viewfinder",601:"doc.richtext",602:"list.clipboard",603:"eraser",604:"rectangle.split.2x1",605:"scissors",606:"tablecells",607:"person.crop.rectangle",608:"plus.magnifyingglass",609:"barcode.viewfinder",610:"checkmark.seal",611:"arrow.triangle.branch",612:"square.grid.2x2",630:"cylinder",636:"text.alignleft",637:"questionmark.bubble",638:"character.book.closed",639:"captions.bubble",701:"film",702:"eye.slash",703:"waveform",704:"music.note",359:"number"]
    var icon:String {
        if let symbol=Self.symbolsByID[id] {return symbol}
        let terms = title.lowercased()
        let symbols = [("compress","arrow.down.right.and.arrow.up.left"),("split","scissors"),
                       ("merge","doc.on.doc"),("rotate","rotate.right"),("crop","crop"),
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
    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State var tab = "Home"
    @State private var subgroup = ""
    @AppStorage("intro200") private var finishedIntro=false
    @State private var moreCategories = true
    @Environment(\.colorSchemeContrast) private var contrast
    private var batchSession:BatchSession {model.batchSession}
    @State private var studioOpen=false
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
    @State private var inputKind="All inputs"
    @State private var batchOnly=false
    @State private var passedOnly=false
    private var filteredIDs:Set<Int>? {
        guard tab=="All Tools",inputKind != "All inputs" || batchOnly || passedOnly else{return nil}
        return Set(ToolEntry.available.filter {
            (inputKind=="All inputs" || $0.inputKind==inputKind) &&
            (!batchOnly || $0.section=="Batch" || $0.title.localizedCaseInsensitiveContains("batch")) &&
            (!passedOnly || ToolEntry.audited.contains($0.id))
        }.map(\.id))
    }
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
        GeometryReader { proxy in
            HStack(spacing: 8) {
                Image(nsImage: MiracleTheme.logo).resizable().scaledToFit().frame(width:29,height:29)
                if proxy.size.width >= 900 { Text("Miracle").font(.headline) }
                Spacer()
                Button { palette = true } label: {
                    HStack(spacing:7) {
                        if proxy.size.width >= 1000 { Text("Commands").font(.system(size:12,weight:.medium)) }
                        Text("⌘ K").font(.system(size:12,weight:.semibold))
                    }.padding(.horizontal,12).frame(height:32).background(MiracleSurface(shape:Capsule()))
                }.keyboardShortcut("k").help("Quick Commands").accessibilityLabel("Quick Commands")
                Button(action:history){ Image(systemName:"clock").frame(width:32,height:32).background(MiracleSurface(shape:Circle())).contentShape(Circle()) }
                    .help("History").accessibilityLabel("History")
                Button(action:settings){ Image(systemName:"gearshape").frame(width:32,height:32).background(MiracleSurface(shape:Circle())).contentShape(Circle()) }
                    .keyboardShortcut(",").help("Settings (⌘ ,)").accessibilityLabel("Settings")
            }.padding(.leading,84).padding(.trailing,16).frame(height:60)
            HStack(spacing:2) {
                ForEach(["Home","All Tools","Quick Actions","Presets"],id:\.self) { name in
                    Button { navigate(name) } label: {
                        Text(name).font(.system(size:12,weight:.semibold))
                            .foregroundStyle(tab == name || contrast == .increased ? Color.white : Color.white.opacity(0.8))
                            .padding(.horizontal,proxy.size.width < 960 ? 10 : 15).frame(height:30)
                            .background {
                                if tab == name {
                                    Capsule().fill(.white.opacity(contrast == .increased ? 0.32 : 0.17))
                                        .matchedGeometryEffect(id:"tab",in:selection)
                                }
                            }.contentShape(Capsule())
                    }.accessibilityAddTraits(tab == name ? .isSelected : [])
                }
            }.padding(4).background(MiracleSurface(shape:Capsule()))
                .animation(reduceMotion ? nil : .easeInOut(duration:0.22),value:tab)
                .frame(maxWidth:.infinity,maxHeight:.infinity)
        }.frame(height:60)
    }
    private func workspaceIcon(_ name:String)->String {
        ["Favorites":"star","Notes":"note.text","Vault":"lock","Studios":"folder","Pipeline":"arrow.triangle.2.circlepath"][name] ?? "arrow.counterclockwise"
    }
    private func sidebarHeading(_ title:String) -> some View {
        Text(title).font(.system(size:10,weight:.bold)).tracking(1.2)
            .foregroundStyle(Color.librarySecondary).padding(.leading,12).padding(.vertical,10)
            .accessibilityAddTraits(.isHeader)
    }
    private var sidebar:some View {
        let results = LibraryResults(query:tab == "All Tools" ? query : "",favorites:filteredIDs)
        let matches = results.entries(in:category)
        return GeometryReader { viewport in
                    ScrollView {
                        VStack(alignment:.leading,spacing:4) {
                            sidebarHeading("CATEGORIES")
                            ForEach([LibraryResults.everything]+ToolEntry.categories,id:\.self) { group in
                                CategoryRow(name:group,count:results.counts[group,default:0],selected:tab == "All Tools" && category == group) {
                                    if tab != "All Tools" { navigate("All Tools") }; category = group; subgroup = ""
                                }
                                if tab == "All Tools" && group == category && ["Images","Developer"].contains(group) {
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
                            Divider().padding(8)
                            sidebarHeading("WORKSPACE")
                            ForEach(["Favorites","Notes","Vault","Studios","Pipeline","Replay Intro"],id:\.self) { name in
                                Button { navigate(name) } label: {
                                    Label(name,systemImage:workspaceIcon(name))
                                        .font(.system(size:12,weight:.medium)).padding(.horizontal,12)
                                        .frame(maxWidth:.infinity,minHeight:34,alignment:.leading)
                                        .background(tab == name ? crimson:.clear,in:RoundedRectangle(cornerRadius:9))
                                        .contentShape(Rectangle())
                                }
                            }
                        }.padding(12).padding(.bottom,12).background(GeometryReader { content in
                            let remaining = content.frame(in:.named("categories")).maxY - viewport.size.height
                            Color.clear.onAppear { moreCategories = remaining > 1 }
                                .onChange(of:remaining > 1) { moreCategories = $0 }
                        })
                    }.coordinateSpace(name:"categories")
                    .mask {
                        VStack(spacing:0) {
                            Color.black
                            if moreCategories {
                                LinearGradient(colors:[.black,.black.opacity(0.12)],startPoint:.top,endPoint:.bottom).frame(height:14)
                            }
                        }
                    }
        }.frame(width:204).clipShape(RoundedRectangle(cornerRadius:20))
            .background(MiracleSurface(shape:RoundedRectangle(cornerRadius:20)))
            .padding(.leading,12).padding(.bottom,12)
    }
    var body: some View {
        let recent = recents.split(separator:",").compactMap { id in ToolEntry.available.first { String($0.id) == id } }
        let pinned = ToolEntry.available.filter { favorites.contains($0.id) }
        VStack(spacing:0) {
            if model.showIntro {
                Entrance { finishedIntro=true;model.showIntro=false;tab="Home" }
            } else {
            header
            HStack(spacing:0) {
                if selected == nil {sidebar}
                if ["Home","Notes","Vault"].contains(tab) && selected==nil {
                HomeDesk(recent:recent,pinned:pinned,files:$inputs,run:runTool,navigate:navigate,pin:togglePin,current:tab).id(tab)

                } else if let tool = selected {
                    ToolWorkspace(tool:tool,model:model,back:{selected=nil},initial:inputs,openRelated:openTool).id(tool.id).id(session)
                } else if tab == "Presets" {
                    PresetGallery(preferences:model.settings,customize:{studioOpen=true})
                        .sheet(isPresented:$studioOpen) {
                            VStack {
                                PresetStudio(model:model,settings:model.settings,store:model.presets)
                                Button("Done"){studioOpen=false}
                            }.padding().frame(width:860,height:560)
                        }
                } else {
                    HStack(spacing:0) {

                        switch tab {
                        case "Quick Actions":
                            GeometryReader { area in
                                ScrollView {
                                    HStack(spacing:18) {
                                        Button {
                                            if !inputs.isEmpty { batchSession.add(inputs) }
                                            batchOpen=true
                                        } label: { Label("Batch conversions",systemImage:"square.stack") }
                                        Button { model.showShelf?() } label: { Label("Float shelf",systemImage:"tray") }
                                        Spacer()
                                    }.buttonStyle(.bordered).padding(.horizontal,22)
                                    WelcomeView(model:model,mode:$quickMode,inputs:$inputs,open:openTool).frame(width:area.size.width)
                                }
                            }
                        default:catalog(recent,pinned)
                        }
                    }
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }.buttonStyle(.plain).tint(crimson).foregroundStyle(MiracleTheme.text)
        .background { LibraryBackdrop().ignoresSafeArea().allowsHitTesting(false) }.environment(\.colorScheme,.dark)
        .onDrop(of:[.fileURL],isTargeted:nil) { providers in receiveFiles(providers,completion:receive); return true }
        .onReceive(model.$incoming) { urls in
            guard !urls.isEmpty else {return}
            receive(urls)
            DispatchQueue.main.async {model.incoming=[]}
        }
        .alert("What’s new in Miracle 2.0.9",isPresented:$model.showChanges) {
            Button("OK"){}
        } message:{ Text("A new window background keeps text readable, with standard panels and a clearer search field.") }
        .task(id:model.editorRequest?.id) {
            guard let request=model.editorRequest else {return}
            receive(request.files)
            session=request.id
            openTool(request.tool)
            model.editorRequest=nil
        }
        .sheet(isPresented:$batchOpen){BatchDesk(model:model,session:batchSession)}
        .sheet(isPresented:$palette) {
            CommandSearch(recent:recent,pinned:pinned,open:openTool,action:{ name in palette=false;navigate(name) })
        }
    }

    private func catalog(_ recent:[ToolEntry],_ pinned:[ToolEntry])->some View {
        let saved = favorites
        let studio = Set(ToolEntry.available.filter {CreativeDesk.ids.contains($0.id) || CaptureDesk.ids.contains($0.id) || [118,220].contains($0.id)}.map(\.id))
        let results = LibraryResults(query:query,favorites:tab == "Favorites" ? saved : tab == "Studios" ? studio:filteredIDs)
        let matches = results.entries(in:category)
        let matching = subgroup.isEmpty ? matches : matches.filter { $0.section == subgroup }
        let groups = Dictionary(grouping:matching,by:\.category)
        return HStack(spacing:0) {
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
                                Image(systemName:"magnifyingglass").foregroundStyle(searching ? crimson : Color.librarySecondary)
                                TextField("Filter tools",text:$query,prompt:Text("Filter tools").foregroundColor(.librarySecondary)).textFieldStyle(.plain).focused($searching)
                                    .onSubmit { if let first = matching.first {openTool(first)} }
                                if !query.isEmpty {
                                    Button { query = "" } label: { Image(systemName:"xmark.circle.fill") }.help("Clear search")
                                }
                                Button("⌘ F") { searching = true }.keyboardShortcut("f").font(.caption)
                                    .foregroundStyle(.secondary).padding(4).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:6))
                            }.padding(.horizontal,13).frame(maxWidth:380,minHeight:46)
                                .searchFieldSurface()
                                .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(searching ? crimson : .clear).allowsHitTesting(false))
                        }.padding(.horizontal,2)
                        if tab=="All Tools" {
                            HStack {
                                Picker("Input",selection:$inputKind) {
                                    Text("All inputs").tag("All inputs")
                                    ForEach(Set(ToolEntry.available.map(\.inputKind)).sorted(),id:\.self){Text($0)}
                                }.frame(maxWidth:190)
                                Toggle("Batch tools",isOn:$batchOnly).help("Tools labelled Batch")
                                Toggle("2.0 sample passed",isOn:$passedOnly).help("20 sample passes in the December 28 audit of version 2.0")
                                Spacer()
                                Button("Reset"){inputKind="All inputs";batchOnly=false;passedOnly=false;category=LibraryResults.everything;subgroup="";query=""}
                            }.toggleStyle(.checkbox).buttonStyle(.bordered)
                        }
                        GeometryReader { bounds in ScrollView { VStack {
                            if tab == "All Tools" && filteredIDs == nil && query.isEmpty && category == LibraryResults.everything {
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
                                LazyVGrid(columns:ToolCard.columns,spacing:14) {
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
                    .foregroundStyle(selected ? MiracleTheme.text : MiracleTheme.text.opacity(0.82))
            }.foregroundStyle(selected ? MiracleTheme.text : MiracleTheme.text.opacity(hover ? 1 : 0.9))
                .padding(.horizontal,11).frame(height:34).contentShape(Rectangle())
                .background(selected ? crimson : .white.opacity(hover ? 0.065 : 0),in:RoundedRectangle(cornerRadius:9,style:.continuous))
        }.accessibilityLabel("\(name), \(count) tools")
            .onHover { hover = $0 }
    }
}

struct ToolCard: View {
    #if DEBUG
    static let previewHover = Notification.Name("Miracle.ToolCard.previewHover")
    #endif
    @Environment(\.accessibilityReduceMotion) private var reduced
    static let columns = [GridItem(.adaptive(minimum:270),spacing:14)]
    let entry: ToolEntry
    let pinned: Bool
    let open,pin: () -> Void
    var compact = false
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var hover = false
    var body: some View {
        ZStack(alignment:.topTrailing) {
            Button(action:open) {
                if compact {
                    VStack(alignment:.leading,spacing:5) {
                        HStack(spacing:10) {
                            Image(systemName:entry.homeIcon).font(.system(size:16,weight:.medium)).frame(width:22)
                            Text(entry.title).font(.custom("Manrope",size:16).bold()).lineLimit(1).minimumScaleFactor(0.82)
                        }.padding(.trailing,29)
                        Text(entry.compactSummary).font(.system(size:13)).foregroundStyle(contrast == .increased ? Color.white : Color.librarySecondary).lineLimit(1)
                    }.padding(.horizontal,16).frame(maxWidth:.infinity,minHeight:64,alignment:.leading)
                        .contentShape(Rectangle())
                } else {
                VStack(alignment:.leading,spacing:10) {
                    Image(systemName:entry.icon).font(.system(size:16,weight:.medium)).foregroundStyle(.white)
                        .frame(width:52,height:52)
                        .background(ContentSurface(shape: Circle()))
                        .overlay(Circle().stroke(.white.opacity(0.24)))
                    Text(entry.title).font(.custom("Manrope",size:18).bold()).foregroundStyle(Color.primary).lineLimit(2)
                    Text(entry.summary).font(.system(size:13)).foregroundStyle(.white.opacity(0.88)).lineLimit(3)
                    Spacer(minLength:0)
                    Divider()
                    HStack {
                        Text(entry.category).font(.caption).foregroundStyle(.white.opacity(0.65)).padding(.horizontal,7).padding(.vertical,4).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:6))
                        Spacer()
                        Text("Run")
                        Image(systemName:"chevron.right").font(.caption)
                    }.foregroundStyle(Color.primary)
                }.multilineTextAlignment(.leading).padding(22).frame(maxWidth:.infinity,alignment:.leading).frame(height:264).contentShape(Rectangle())
                }
            }.buttonStyle(.plain).help(entry.summary).accessibilityLabel(entry.title)
            Button(action:pin) {
                Image(systemName:pinned ? "star.fill":"star").foregroundStyle(pinned ? crimson:.white.opacity(0.45)).padding(compact ? 14 : 19)
            }.buttonStyle(.plain).accessibilityLabel((pinned ? "Remove from favorites, " : "Add to favorites, ") + entry.title).help("Toggle favorite")
        }.materialPanel(compact ? 16 : 28)
        .overlay(RoundedRectangle(cornerRadius:compact ? 16 : 28,style:.continuous).strokeBorder(hover ? crimson : .white.opacity(contrast == .increased ? 0.65 : 0.1)).allowsHitTesting(false))
        .offset(y:hover && !reduced ? -2:0)
        .animation(reduced ? nil : .easeOut(duration:0.14),value:hover)
        #if DEBUG
        .onReceive(NotificationCenter.default.publisher(for: Self.previewHover)) {
            hover = ($0.object as? Int) == entry.id
        }
        #endif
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
        }.buttonStyle(.plain).padding(20).frame(width:540,height:450).materialPanel(22).foregroundStyle(MiracleTheme.text).tint(crimson).preferredColorScheme(.dark).onAppear {focus = true}
    }
}

private struct HomeDesk:View {
    let recent:[ToolEntry]
    let pinned:[ToolEntry]
    @Binding var files:[URL]
    let run:(ToolEntry,[URL])->Void
    let navigate:(String)->Void
    let pin:(ToolEntry)->Void
    @FocusState private var searchFocus:Bool
    let current:String
    @State private var query=""
    @State private var hover=false
    @State private var pointing=false
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var opaque
    static let everyday=[109,121,601,128,158,60,600,39,43,88,607,530]
    private func entries(_ ids:[Int])->[ToolEntry] {
        ids.compactMap {id in ToolEntry.available.first{$0.id==id}}
    }
    private func choose(_ urls:[URL]){
        files=urls;query=""
    }
    private func pick(){
        let panel=NSOpenPanel()
        panel.allowsMultipleSelection=true
        if panel.runModal() == .OK {choose(panel.urls)}
    }
    private var hero:some View {
        HStack(spacing:20) {
            VStack(alignment:.leading,spacing:10) {
                Text("\(ToolEntry.available.count) TOOLS").font(.system(size:11,weight:.semibold).monospacedDigit())
                    .padding(.horizontal,12).padding(.vertical,5).background(crimson.opacity(0.14),in:Capsule())
                VStack(alignment:.leading,spacing:0) {
                    Text("Drop a file.")
                    Text("Pick what’s next.").foregroundStyle(Color(rgb:0xc3ceff))
                }.font(.custom("Manrope",size:32).bold()).tracking(-1.4).lineLimit(1).minimumScaleFactor(0.55)
                Text("Convert, scan and compress files privately on your Mac.").font(.custom("Manrope",size:14)).foregroundStyle(Color.librarySecondary)
            }.frame(maxWidth:.infinity,alignment:.leading)
            Button(action:pick) {
                VStack(spacing:8) {
                    Image(systemName:"tray.and.arrow.down").font(.system(size:25,weight:.medium))
                    Text("Drop any file here").font(.custom("Manrope",size:14).bold())
                    Text("Or click to choose files").font(.custom("Manrope",size:12)).foregroundStyle(Color.librarySecondary)
                }.frame(maxWidth:.infinity,minHeight:126)
                    .background(Color.black.opacity(opaque ? 1 : 0.28),in:RoundedRectangle(cornerRadius:18))
                    .overlay(RoundedRectangle(cornerRadius:18).strokeBorder(.white.opacity(hover || pointing ? 1 : contrast == .increased ? 0.7 : 0.34),style:StrokeStyle(lineWidth:hover || pointing ? 2:1,dash:[5,4])))
                    .contentShape(Rectangle())
            }.onHover { pointing=$0 }
        }.padding(.horizontal,22).padding(.vertical,12).materialPanel(24)
        .onDrop(of:[.fileURL],isTargeted:$hover){ providers in receiveFiles(providers,completion:choose);return true }
    }
    private func tiles(_ title:String,_ items:[ToolEntry])->some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Text(title).font(.custom("Manrope",size:20).bold())
                Spacer()
                if title=="Everyday tools" { Button("All \(ToolEntry.all.count) tools ›"){navigate("All Tools")}.foregroundStyle(Color(rgb:0x8fa0ff)) }
            }
            LazyVGrid(columns:current == "Home" ? [GridItem(.adaptive(minimum:250),spacing:14)] : ToolCard.columns,spacing:current == "Home" ? 8 : 14) {
                ForEach(items) { item in
                    ToolCard(entry:item,pinned:pinned.contains{$0.id==item.id},open:{run(item,files)},pin:{pin(item)},compact:current=="Home")
                    .onDrop(of:[.fileURL],isTargeted:nil){ providers in
                        receiveFiles(providers){run(item,$0)};return true
                    }
                }
            }
        }.padding(.bottom,current == "Home" ? 14 : 24)
    }
    @ViewBuilder private var content:some View {
        if current=="Notes" { MarkdownNote() }
        else if current=="Vault" {
            Text("Vault (Beta)").font(.title.bold())
            Text("Protect a file with a password or decrypt a Miracle file. Keep your password safe.").foregroundStyle(.secondary).padding(.vertical,12)
            tiles("File protection",entries([385,383]))
        }
        else {
            hero
            HStack {
                Image(systemName:"magnifyingglass").foregroundStyle(contrast == .increased ? Color.white : Color.librarySecondary)
                TextField("Filter tools",text:$query,prompt:Text("Filter tools").foregroundColor(contrast == .increased ? .white : .librarySecondary)).textFieldStyle(.plain).focused($searchFocus)
                if !query.isEmpty {Button {query=""} label:{Image(systemName:"xmark.circle.fill")}}
                Button("⌘ F"){searchFocus=true}.keyboardShortcut("f").font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal,13).frame(minHeight:46)
                .searchFieldSurface()
                .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(searchFocus ? crimson : .clear).allowsHitTesting(false)).padding(.vertical,10)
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
            GeometryReader { area in
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:0){content}.padding(.horizontal,18).padding(.bottom,18).frame(width:area.size.width,alignment:.leading)
                }.id(current)
            }
        .onChange(of:files){if !$0.isEmpty {query=""}}
    }
}

extension ToolEntry {
    var homeIcon: String {
        switch id {
        case 43: return "photo"
        case 530: return "film"
        case 128: return "square.and.pencil"
        default: return icon
        }
    }
    var compactSummary: String {
        switch id {
        case 109: return "Reduce PDF file size"
        case 121: return "Combine PDFs in any order"
        case 601: return "Export PDF text to Word"
        case 128: return "Add text, images and signatures"
        case 158: return "Place a signature on a PDF"
        case 60: return "Combine photos into one PDF"
        case 600: return "Extract text from scans"
        case 39: return "Convert HEIC photos to JPEG"
        case 43: return "Reduce image file size"
        case 88: return "Frame and style screenshots"
        case 607: return "Isolate the foreground"
        case 530: return "Reduce video file size"
        case 704: return "Extract audio from a video"
        case 435: return "Create a QR code for a link or text"
        default: return summary
        }
    }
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
            .materialPanel(12).disabled(!loaded)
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

extension ToolEntry {
    @MainActor var acceptedInput: String {
        let image = "Images · PNG, JPG, HEIC, TIFF, BMP, WebP"
        let video = "Video · MP4, MOV, MKV, AVI, WebM, WMV"
        let audio = "Audio · MP3, WAV, M4A, FLAC, AIFF, OGG, OPUS, WMA"
        if MathTools.hints[id] != nil { return "Numbers · " + (MathTools.hints[id] ?? "") }
        if BillDraft.ids.contains(id) { return "Form fields · text and amounts" }
        if SocialCanvas.ids.contains(id) { return "Canvas · text and optional image (PNG, JPG)" }
        switch id {
        case 98,553:return "Camera · allow camera access"
        case 551:return "Microphone · allow microphone access"
        case 543,640:return "Display · allow screen recording"
        case 253:return "Keyboard · press a key"
        case 5,6:return "AVIF"
        case 17:return "BMP"
        case 33,35,641:return "GIF"
        case 39:return "HEIC, HEIF"
        case 62,63:return "JPG, JPEG"
        case 79,80:return "PNG"
        case 96:return "SVG"
        case 99,100:return "WebP"
        case 29,72,134,145,601...606:return "PDF"
        case 113,619:return "XLSX, XLS, ODS"
        case 117:return "HTML"
        case 118:return "LaTeX source · TEX"
        case 119:return "Markdown · MD"
        case 147:return "PPTX, PPT"
        case 160:return "Plain text · TXT"
        case 162:return "DOCX, DOC"
        case 171,173,614...618:return "CSV files · UTF-8"
        case 184:return "JSON file · array of objects"
        case 199:return "TSV file"
        case 163...175,192,196:return "CSV text · include column headers"
        case 176...191,654...657:return "JSON text"
        case 200:return "YAML or JSON text"
        case 187:return "JSON string · include the surrounding quotes"
        case 405:return "Target date and time · ISO 8601"
        case 432:return "Focus duration · minutes"
        case 211:return "Source code · paste as text"
        case 212:return "Colour picker · no file needed"
        case 398:return "Code 128 · ASCII text"
        case 435:return "Text or URL"
        case 201:return "Base32 secret"
        case 204,222,225,229,244,297,300,302:return "URL · include https://"
        case 206:return "Base64 text"
        case 210:return "Three octal digits · e.g. 755"
        case 214:return "Two hex colours · e.g. #112233 #ffffff"
        case 218...220:return "CSS source"
        case 221:return "cURL command"
        case 233:return "Hexadecimal text"
        case 239,240,327:return "HTML markup"
        case 246:return "Two IPv4 addresses"
        case 247:return "IPv6 network · CIDR notation"
        case 249:return "JWT token"
        case 250:return "JSON object and signing secret"
        case 264:return "Key=value pairs · one per line"
        case 268,270,271:return "Text and regular expression"
        case 275,276:return "Semantic version · e.g. 1.2.3"
        case 280,283:return "SQL source"
        case 285,286:return "IPv4 network · CIDR notation"
        case 307,308:return "XML markup"
        case 309:return "YAML text"
        case 332,337,338,335:return "Markdown text"
        case 376,377:return "SVG markup"
        case 393,394,407,442,466,471:return "Date · YYYY-MM-DD"
        case 404:return "Name, phone and email · one per line"
        case 411:return "EAN-13 · 12 or 13 digits"
        case 426:return "Tempo · 30–240 BPM"
        case 458:return "ISO 8601 timestamp and time zone"
        case 460,525,534:return "Frequency in Hz and duration in seconds"
        case 461:return "Value and units · e.g. 10 m cm"
        case 463:return "UPC-A · 11 or 12 digits"
        case 469:return "Noise colour · white, pink or brown"
        case 470:return "Wi-Fi name and password · one per line"
        case 532:return "Phone keypad · up to 120 characters"
        case 652:return "Two .env blocks separated by a line containing ---"
        case 653:return "Dockerfile text"
        case 659:return "GraphQL schema text"
        case 660:return "Protobuf source · .proto"
        case 661:return "OpenAPI JSON"
        case 333,336:return "Markdown text"
        case 378,664:return "SVG markup"
        case 381,392:return "Archives · ZIP, TAR, GZ, RAR"
        case 383:return "File encrypted by Miracle"
        case 390,620...622:return "Folder"
        case 391:return "Files or folders"
        case 384,386,624:return "Multiple files · any format"
        case 600:return "PDF or " + image
        case 613:return "HEIC, RAW, TIFF"
        case 630:return "SQLite database · SQLITE, SQLITE3, DB"
        case 631:return "X.509 certificate · PEM, DER"
        case 636...638:return "PDF or UTF-8 text · up to 1 MB of text"
        case 639:return "Speech recording · WAV, M4A"
        case 663:return "Subtitle text · SRT, VTT"
        case 666,667:return "JavaScript or TypeScript source"
        case 634:return "Image (PNG, JPG, TIFF) and a 3D LUT (.cube)"
        case 420,535,607...609,611,612,632,633,635,643,511,42,58:return image
        case 529...531,533,538,540,542,545...550,626,627,701,702,704:return video
        case 642:return "Background · MP4, MOV, M4V or audio   /   Voice · MP3, WAV, M4A, AAC, FLAC, AIFF, OGG, OPUS, WMA"
        case 519...524,526...528,536,537,539,541,544,552,625,628,629,703:return audio
        case 514...517,650:return "Generator · no file needed"
        default:break
        }
        if LiveDesk.ids.contains(id) { return "Live controls · no file needed" }
        if CreativeDesk.ids.contains(id) { return "Editor controls · no file needed" }
        if ImageRecipe.ids.contains(id) { return image }
        if PagePlan.modes[id] != nil { return "PDF" }
        if FileTools.ids.contains(id) {
            if category == "Images" { return image }
            if category == "PDF" { return "PDF" }
            return "File · any format"
        }
        return "Text · type or paste"
    }
}
