import SwiftUI

enum InteractionPreset: String, CaseIterable {
    case wheel = "Wagon Wheel", bar = "Bar", bento = "Bento", notch = "Notch", shelf = "Shelf", command = "Command HUD"
    var shortcut: String {
        switch self {
        case .wheel: "⇧"
        case .bar: "⌥ Space"
        case .bento: "⌘ 3"
        case .notch: "⌘ 4"
        case .shelf: "⌘ 5"
        case .command: "⇧ ⌘ Space"
        }
    }
}

struct PresetPanel: View {
    @ObservedObject var model: AppModel
    let preset: InteractionPreset
    let style: PresetStyle
    var sample = false
    var hardware = false
    var cameraClearance: CGFloat = 0
    let dismiss: () -> Void
    @State private var query = ""
    @State private var index = 0
    @State private var hover: String?
    @State private var keyboard = false
    @State private var parent: FileOption?
    @State private var expanded = false
    @FocusState private var search: Bool
    @State private var sampleMode: WheelMode = .convert
    @Environment(\.accessibilityReduceMotion) private var reduced

    var files: [URL] { sample ? [URL(fileURLWithPath:"/Sample.png")] : model.selected }
    var mode: WheelMode { sample ? sampleMode : model.mode }
    func routes(_ inputs:[URL], _ currentMode:WheelMode) -> [FileOption] {
        if preset == .wheel && currentMode == .convert {
            let direct = CapabilityRegistry.shiftWheel(inputs)
            if !direct.isEmpty,let first=inputs.first {
                let visible=model.settings.wheel.ordered(direct,family:WheelPreferences.family(first))
                if !visible.isEmpty { return visible }
                return [FileOption(id:"hidden",title:"Hidden",symbol:"eye.slash",kind:.choices,unavailableReason:"Enable more outputs in Settings → Formats.")]
            }
        }
        return ContextActionEngine.options(inputs,mode:currentMode)
    }
    var count: Int { preset == .wheel && mode != .actions ? 10 : preset == .bar || preset == .shelf ? min(6,Int(style.slots)) : Int(style.slots) }
    var columns: Int {
        switch preset {
        case .command: 1
        case .bar,.shelf: count
        case .wheel: 1
        default: (count+1)/2
        }
    }
    var options: [FileOption] {
        let source = preset == .wheel || sample ? routes(files,mode) : model.options
        var list = parent?.children ?? source
        if preset == .command && parent == nil && !query.isEmpty {
            list += list.flatMap { $0.children }
        }
        guard preset == .command else { return list }
        return list.filter { item in
            var chars = item.title.lowercased()[...]
            for c in query.lowercased() where !c.isWhitespace {
                guard let next = chars.firstIndex(of: c) else { return false }
                chars = chars[chars.index(after: next)...]
            }
            return true
        }
    }
    func reset() { index = 0; hover = nil; keyboard = false }
    func select(_ item: FileOption) {
        if item.kind == .choices {
            parent = item; query = ""; reset()
        } else if !sample { model.select(item) }
    }
    func back() {
        if parent != nil { parent = nil; reset() }
        else { dismiss() }
    }
    func drop(_ providers: [NSItemProvider], _ item: FileOption) {
        guard !sample else { hover = nil; return }
        model.wheelController?.retainDrop()
        let parentID = parent?.id
        let dropMode = mode
        receiveFiles(providers) { urls in
            let inputs = preset == .shelf ? accumulated(urls) : urls
            if preset == .shelf { model.shelf = inputs }
            let current = routes(inputs,dropMode)
            let items = parentID.flatMap { id in current.first { $0.id == id }?.children } ?? current
            model.mode = dropMode
            model.selected = inputs
            guard let match = items.first(where: { $0.id == item.id }) else { parent = nil; reset(); return }
            select(match)
        }
    }
    func accumulated(_ additions: [URL]) -> [URL] {
        var seen = Set<URL>()
        return (model.shelf + files + additions).filter { seen.insert($0).inserted }
    }
    func add(_ urls: [URL]) {
        guard !sample else { return }
        if preset == .shelf { model.shelf = accumulated(urls); model.selected = model.shelf }
        else { model.selected = urls }
        parent = nil; reset()
    }
    var body: some View {
        let list = options
        let start = index/count*count
        let page = Array(list.dropFirst(start).prefix(count))
        let active = hover ?? ((keyboard || preset == .command) && list.indices.contains(index) ? list[index].id : nil)
        layout(page,active,list.count)
            .foregroundStyle(MiracleTheme.text.opacity(style.contrast)).buttonStyle(.plain)
            .environment(\.colorScheme,.dark)
            .presetFocusAppearance()
            .tint(style.active)
            .onAppear {
                search = preset == .command && !sample
                withAnimation(reduced ? nil : .spring(response: 0.28,dampingFraction: 0.82)) { expanded = true }
            }
            .onChange(of: active) { id in
                if id != nil && !sample { NSHapticFeedbackManager.defaultPerformer.perform(.alignment,performanceTime: .now) }
            }
            .onChange(of: query) { _ in reset() }
            .onChange(of: mode) { _ in parent = nil; query = ""; reset() }
            .onChange(of: files) { _ in
                if let id = parent?.id { parent = model.options.first { $0.id == id } }
                reset()
            }
            .onExitCommand(perform: back)
            .onMoveCommand { direction in
                guard !list.isEmpty else { return }
                let step = direction == .up || direction == .down ? columns : 1
                index = min(list.count-1,max(0,index + (direction == .up || direction == .left ? -step : step)))
                hover = nil; keyboard = true
            }
            .onReceive(NotificationCenter.default.publisher(for:FloatingHUDPanel.presetKey)) { event in
                guard !sample, preset != .command, !list.isEmpty,
                      let code = event.userInfo?["code"] as? UInt16 else { return }
                if code == 36 || code == 76 {
                    if let item = list.first(where: { $0.id == active }) ?? list.first { select(item) }
                } else {
                    let step = code == 125 || code == 126 ? columns : 1
                    index = min(list.count-1,max(0,index + (code == 123 || code == 126 ? -step : step)))
                    hover = nil; keyboard = true
                }
            }
    }
    @ViewBuilder func layout(_ page: [FileOption],_ active: String?,_ total: Int) -> some View {
        if preset == .wheel {
            VStack(spacing: 8) {
                if files.isEmpty {
                    VStack(spacing:16) {
                        Image(systemName:"tray.and.arrow.down").font(.largeTitle).foregroundStyle(style.active)
                        Text("Drop files here").font(.headline)
                        Button("Cancel",action:dismiss)
                    }.frame(width:style.outer*2,height:style.outer*2).background(Glass(shape:Circle(),style:style))
                } else {
                WheelView(options: page,style: style,hovered: $hover,active: active,select: select,drop: drop,hub: back,hubText: parent == nil ? "Cancel" : "Back")
                }
                HStack { modes; navigation(total) }.padding(10).background(Glass(shape: Capsule(style: .continuous),style: style))
            }
            .onDrop(of:[.fileURL],isTargeted:nil,perform:accept)
        } else if preset == .bar || preset == .shelf {
            VStack(spacing:6) {
            HStack(spacing: style.gap) {
                if preset == .shelf {
                    stack.contextMenu {
                        Button("Clear shelf") { if !sample { model.shelf = []; model.selected = []; parent = nil } }
                    }
                }
                if parent != nil { backButton }
                if page.isEmpty { Text("Drop files here").font(.caption) }
                ForEach(page,id: \.id) { item in
                    tile(item,active).frame(width: 68,height: 52)
                }
                if preset == .shelf {
                    Button { if !sample {
                        let picker = NSOpenPanel(); picker.allowsMultipleSelection = true
                        if picker.runModal() == .OK { add(picker.urls) }
                    } } label: { Image(systemName: "plus.circle.fill").font(.title2) }
                }
                navigation(total)
                if !sample {
                    Button(action: dismiss) { Image(systemName:"xmark.circle.fill") }.accessibilityLabel("Close")
                }
            }.padding(.vertical,style.padding).padding(.horizontal,style.padding+12)
                .background(Glass(shape: RoundedRectangle(cornerRadius: style.mask == .squircle && style.radius == 26 ? 100 : style.corner,style: .continuous),style: style))
                .onDrop(of: [.fileURL],isTargeted: nil,perform: accept)
            modes.padding(6).background(Glass(shape:Capsule(),style:style))
            }
        } else {
            VStack(spacing: style.gap) {
                HStack {
                    if parent != nil { backButton }
                    if preset == .command {
                        Image(systemName: "magnifyingglass")
                        TextField("Search actions",text: $query).textFieldStyle(.plain).focused($search)
                            .onSubmit { if let item = options.indices.contains(index) ? options[index] : nil { select(item) } }
                    } else if preset == .notch {
                        HStack(spacing: 9) {
                            Image(systemName: files.isEmpty ? "tray.and.arrow.down" : "doc.on.doc")
                                .font(.system(size: 13, weight: .medium)).foregroundStyle(style.active)
                                .frame(width: 27,height: 27).background(style.active.opacity(0.13),in:Circle())
                            Text(parent?.title ?? (files.isEmpty ? "Drop files here" : files.count == 1 ? files[0].lastPathComponent : "\(files.count) files"))
                                .font(.system(size:13,weight:.semibold)).lineLimit(1).truncationMode(.middle)
                        }.contentShape(Rectangle()).onDrop(of: [.fileURL],isTargeted:nil,perform:accept)
                    } else { Text(parent?.title ?? files.first?.lastPathComponent ?? "Miracle").lineLimit(1) }
                    Spacer()
                    navigation(total)
                    Button(action: back) {
                        Image(systemName: "xmark").font(.system(size:10,weight:.bold))
                            .frame(width:23,height:23).background(.white.opacity(0.1),in:Circle())
                    }.accessibilityLabel(parent == nil ? "Close" : "Back")
                }.padding(.horizontal,8).frame(height: 28)
                if page.isEmpty && preset != .notch { Text("No matching actions").foregroundStyle(.secondary).padding() }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(),spacing: style.gap),count: columns),spacing: style.gap) {
                    ForEach(page,id: \.id) { item in
                        tile(item,active).frame(height: preset == .command ? 40 : preset == .notch ? 58 : 84)
                    }
                }
                .frame(minHeight:preset == .notch ? 116 + style.gap : nil,alignment:.top)
                .overlay {
                    if page.isEmpty && preset == .notch { Text("No matching actions").foregroundStyle(.secondary) }
                }
                modes
            }.padding(style.padding).padding(.horizontal,hardware ? 10 : 0)
                .padding(.top,cameraClearance)
                .frame(width: preset == .command ? 520 : preset == .notch ? style.expansion : 388)
                .background {
                    if hardware {
                        // A single seamless black crown extends behind the camera.
                        NotchPocket(radius:style.corner).fill(.black)
                            .overlay {
                                LinearGradient(stops: [
                                    .init(color:.clear,location:0.16),
                                    .init(color:Color(rgb:style.tint).opacity(style.opacity),location:1)
                                ],startPoint:.top,endPoint:.bottom)
                                .clipShape(NotchPocket(radius:style.corner))
                            }
                    }
                    else { Glass(shape: RoundedRectangle(cornerRadius: preset == .command ? style.corner*0.85 : style.corner,style: .continuous),style: style) }
                }
                // Reveal the surface without transforming any control or its hit area.
                .mask(alignment:.top) {
                    Rectangle().scaleEffect(y:preset == .notch && !expanded && !sample ? 0.12 : 1,anchor:.top)
                }
        }
    }
    func accept(_ providers: [NSItemProvider]) -> Bool {
        guard !sample else { return false }
        model.wheelController?.retainDrop()
        receiveFiles(providers,completion: add)
        return true
    }
    var stack: some View {
        ZStack(alignment: .topTrailing) {
            ForEach(Array(files.prefix(3).enumerated()),id: \.offset) { i,url in
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 36,height: 36)
                    .rotationEffect(.degrees(Double(i)*10-10)).offset(x: CGFloat(i)*3)
            }
            Text("\(files.count)").font(.caption.bold()).foregroundStyle(style.onActive).padding(4).background(style.active,in: Circle())
        }.frame(width: 48).onDrop(of: [.fileURL],isTargeted:nil,perform:accept)
    }
    var modes: some View {
        HStack(spacing: preset == .notch ? 3 : 14) {
            ForEach(WheelMode.allCases) { m in
                Text("\(model.settings.wheel.key(m).symbol) \(m.rawValue)").lineLimit(1).minimumScaleFactor(0.8)
                    .font(.system(size:11,weight:.semibold))
                    .foregroundStyle(mode == m ? style.onActive : .white.opacity(0.74))
                    .padding(.horizontal,preset == .notch ? 10 : 4)
                    .frame(minWidth:68,minHeight:28)
                    .background(style.active.opacity(mode == m ? 1 : 0),in:Capsule(style:.continuous))
                    .overlay {
                        ModeControl(mode:m,selected:mode == m) {
                            parent = nil
                            reset()
                            if sample { sampleMode = m }
                            else {
                                model.mode = m
                                model.wheelController?.retainDrop()
                            }
                        } dragOver: {
                            if sample { sampleMode = m } else { model.mode = m }
                        } dropFiles: { urls in
                            guard !sample else { return }
                            model.wheelController?.retainDrop()
                            add(urls)
                            model.mode = m
                        }
                    }
            }
        }.font(.caption)
    }
    var backButton: some View { Button(action: back) { Image(systemName: "chevron.backward") } }
    @ViewBuilder func navigation(_ total: Int) -> some View {
        if total > count {
            Button {
                index = (index/count+1)*count < total ? (index/count+1)*count : 0
                hover = nil
            } label: { Image(systemName: "ellipsis.circle").font(.title3) }.help("Next actions")
        }
    }
    func tile(_ item: FileOption,_ active: String?) -> some View {
        let selected = active == item.id
        let shape = RoundedRectangle(cornerRadius: preset == .command ? 24 : min(style.corner,18),style: .continuous)
        let layout = preset == .command ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 5))
        return Button { select(item) } label: {
            layout {
                Image(systemName: item.symbol).font(.system(size: preset == .bento ? 22 : preset == .notch ? 17 : 16))
                Text(item.title).font(.system(size: preset == .command ? 14 : 11,weight: .medium)).lineLimit(2).minimumScaleFactor(0.76)
                if preset == .command { Spacer(); Image(systemName: "return").opacity(selected ? 1 : 0) }
            }.foregroundStyle(selected ? style.onActive : MiracleTheme.text.opacity(style.contrast))
                .padding(.horizontal,preset == .command ? 14 : 3).frame(maxWidth: .infinity,maxHeight: .infinity)
                .background(TrackingSurface(shape: shape,style: style,active: selected)).contentShape(shape)
        }.opacity(item.unavailableReason == nil ? 1 : 0.5).help(item.unavailableReason ?? item.note ?? item.title)
            .onHover { inside in track(item.id,inside) }
            .onDrop(of: [.fileURL],isTargeted: Binding(get: { hover == item.id },set: { track(item.id,$0) })) { providers in
                drop(providers,item); return true
            }
    }
    func track(_ id: String,_ inside: Bool) {
        if inside { hover = id; keyboard = false } else if hover == id { hover = nil }
    }
}

// A borderless nonactivating panel must accept the very first click, even
// while Finder is active. Keep keyboard navigation independent of focus rings.
struct ModeControl: NSViewRepresentable {
    let mode:WheelMode
    let selected:Bool
    let choose:()->Void
    let dragOver:()->Void
    let dropFiles:([URL])->Void

    func makeNSView(context:Context)->ModeButton {
        let button = ModeButton(frame:.zero)
        button.title = ""
        button.isBordered = false
        button.focusRingType = .none
        button.refusesFirstResponder = true
        button.target = button
        button.action = #selector(ModeButton.invokeMode)
        button.registerForDraggedTypes([.fileURL])
        return button
    }
    func updateNSView(_ button:ModeButton,context:Context) {
        button.mode = mode
        button.setAccessibilityLabel(mode.rawValue)
        button.setAccessibilityValue(selected ? "Selected" : "")
        button.choose = choose
        button.dragOver = dragOver
        button.dropFiles = dropFiles
    }
    func sizeThatFits(_ proposal:ProposedViewSize,nsView:ModeButton,context:Context)->CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}
final class ModeButton:NSButton {
    var mode:WheelMode = .convert
    var choose:(()->Void)?
    var dragOver:(()->Void)?
    var dropFiles:(([URL])->Void)?
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func draw(_ dirtyRect:NSRect) {}
    @objc func invokeMode() { choose?() }
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation {
        dragOver?()
        return .copy
    }
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool {
        guard let urls = sender.draggingPasteboard.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL], !urls.isEmpty else {return false}
        dropFiles?(urls)
        return true
    }
}
