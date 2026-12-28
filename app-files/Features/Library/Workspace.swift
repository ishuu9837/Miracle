import SwiftUI

extension Color {
    static let tile = Color(rgb:0x191919)
}

extension View {
    func panel(_ radius:CGFloat = 11,_ fill:Color = MiracleTheme.glass) -> some View {
        let shape = RoundedRectangle(cornerRadius:radius,style:.continuous)
        return background {
            if fill == MiracleTheme.selected || fill == PresetStyle.selection { shape.fill(fill) }
            else { MiracleSurface(shape: shape) }
        }
    }
}

extension WheelMode {
    var workspaceSymbol:String { self == .convert ? "arrow.triangle.2.circlepath" : self == .tools ? "slider.horizontal.3" : "square.3.layers.3d" }
    var workspaceTitle:String { self == .convert ? "Convert" : self == .tools ? "Edit" : "Organize" }
    var caption:String { self == .convert ? "Change format" : self == .tools ? "Adjust and enhance" : "Manage files" }
}

struct WorkspaceHome:View {
    let recent,pinned:[ToolEntry]
    let open:(ToolEntry)->Void
    let navigate:(String)->Void
    let choose:(WheelMode)->Void
    let search:()->Void
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                VStack(alignment:.leading,spacing:11) {
                    Text("COMMAND CENTER").font(.caption.bold()).foregroundStyle(.secondary)
                    Text("What are you making today?").font(.system(size:34,weight:.bold)).lineLimit(1).minimumScaleFactor(0.68)
                    Text("Convert, edit and automate. Everything stays on your Mac.").font(.title3).foregroundStyle(.secondary)
                    Button(action:search) {
                        HStack(spacing:12) {
                            Image(systemName:"magnifyingglass")
                            Text("Search tools or describe a task…")
                            Spacer()
                            Text("⌘ K").padding(.horizontal,12).padding(.vertical,5).panel(18)
                        }.foregroundStyle(.secondary).padding(.horizontal,12).frame(height:46).panel(12,.black).contentShape(Rectangle())
                    }
                }.padding(23).panel(17,Color(white:0.13))
                heading("Quick actions","Browse all","All Tools")
                HStack(spacing:10) {
                    ForEach(WheelMode.allCases) { mode in
                        Button {choose(mode)} label:{action(mode.workspaceTitle,mode.caption,mode.workspaceSymbol,mode == .convert)}
                    }
                    Button {navigate("Pipeline")} label:{action("Automate","Build a pipeline","play.rectangle",false)}
                }
                heading("Recent tools","View history","History")
                tools(recent,limit:3,empty:"Tools you open will appear here.")
                heading("Pinned tools","Favorites","Favorites")
                tools(pinned,limit:4,empty:"Star a tool in All Tools to pin it here.")
            }.padding(22)
        }
    }
    private func heading(_ title:String,_ link:String,_ target:String)->some View {
        HStack {
            Text(title).font(.title3.bold())
            Spacer()
            Button(link+" →"){navigate(target)}.font(.callout).foregroundStyle(.secondary)
        }
    }
    private func action(_ title:String,_ detail:String,_ icon:String,_ active:Bool)->some View {
        VStack(alignment:.leading,spacing:5) {
            Image(systemName:icon).font(.system(size:20)).padding(.bottom,5)
            Text(title).font(.title3.bold())
            Text(detail).font(.caption).opacity(active ? 1:0.75).lineLimit(1).minimumScaleFactor(0.8)
        }.padding(.horizontal,14).frame(maxWidth:.infinity,minHeight:98,alignment:.leading)
            .panel(12,active ? MiracleTheme.selected : .tile).contentShape(Rectangle())
    }
    @ViewBuilder private func tools(_ entries:[ToolEntry],limit:Int,empty:String)->some View {
        if entries.isEmpty {
            Button {navigate("All Tools")} label:{
                HStack {Text(empty).foregroundStyle(.secondary);Spacer();Image(systemName:"plus")}
                    .padding(.horizontal,16).frame(height:56).panel().contentShape(Rectangle())
            }
        } else {
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:10),count:limit)) {
                ForEach(entries.prefix(limit)) { entry in
                    Button {open(entry)} label:{
                        HStack(spacing:12) {
                            Image(systemName:entry.icon).font(.title3)
                            VStack(alignment:.leading,spacing:4) {
                                Text(entry.title).font(.headline).lineLimit(2)
                                if limit == 3 {Text(entry.category).font(.caption).foregroundStyle(.secondary)}
                            }
                            Spacer(minLength:0)
                            if limit == 3 {Image(systemName:"chevron.right").foregroundStyle(.secondary)}
                        }.padding(.horizontal,14).frame(height:limit == 3 ? 76:56)
                            .panel(11,limit == 3 ? .tile:MiracleTheme.glass).contentShape(Rectangle())
                    }
                }
            }
        }
    }
}

struct PresetGallery:View {
    @ObservedObject var preferences:SettingsStore
    let customize:()->Void
    private let descriptions = ["Radial selection","Horizontal launcher","Compact grid","Top-edge launcher","File collection","Keyboard-first search"]
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                HStack {
                    VStack(alignment:.leading,spacing:7) {
                        Text("Interaction presets").font(.system(size:32,weight:.bold))
                        Text("Press Shift in Finder to show actions for your selection.").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(action:customize) {Label("Preset Studio",systemImage:"slider.horizontal.3").padding(10).panel()}
                }
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:16),count:3),spacing:16) {
                    ForEach(Array(InteractionPreset.allCases.enumerated()),id:\.offset) { index,preset in
                        let active = preferences.preset == preset
                        Button {preferences.preset = preset} label:{
                            VStack(alignment:.leading,spacing:5) {
                                PresetSketch(preset:preset).frame(maxWidth:.infinity).frame(height:142)
                                Text(preset.rawValue).font(.title3.bold())
                                Text(descriptions[index]).foregroundStyle(.secondary).font(.callout)
                            }.padding(14).panel(17,.tile)
                            .overlay(RoundedRectangle(cornerRadius:17,style:.continuous).strokeBorder(active ? PresetStyle.selection : .clear,lineWidth:2))
                            .overlay(alignment:.topTrailing) {
                                Circle().fill(active ? PresetStyle.selection : Color.clear).overlay(Circle().stroke(.white.opacity(0.14))).frame(width:14,height:14).padding(16)
                            }.contentShape(Rectangle())
                        }.accessibilityAddTraits(active ? .isSelected:[])
                    }
                }
                Label("Shift shortcut  ·  File-aware actions  ·  "+preferences.preset.rawValue,systemImage:"shift").foregroundStyle(.secondary).font(.callout).padding(.top,8)
            }.padding(24)
        }
    }
}

private struct PresetSketch:View {
    let preset:InteractionPreset
    let icons = ["photo","doc.text","music.note","chevron.left.forwardslash.chevron.right","play.rectangle","folder"]
    var body:some View {
        Group {
            switch preset {
            case .wheel:
                ZStack {
                    ForEach(0..<6,id:\.self) { i in
                        Circle().trim(from:0.005,to:0.162)
                            .stroke(i == 1 ? PresetStyle.selection : Color(white:0.14),lineWidth:42)
                            .frame(width:90,height:90).rotationEffect(.degrees(Double(i*60-120)))
                        Image(systemName:icons[i]).foregroundStyle(i == 1 ? PresetStyle.selectionText : .white).offset(x:46*sin(Double(i)*Double.pi/3),y: -46*cos(Double(i)*Double.pi/3))
                    }
                    Text("PDF").font(.caption.bold())
                }
            case .bar,.notch:
                HStack(spacing:4) {ForEach(0..<5,id:\.self) {i in icon(i,35)}}
                    .padding(6).panel(preset == .bar ? 24:11,Color(white:0.09))
            case .bento:
                VStack(spacing:6) {
                    HStack(spacing:6){icon(0,48);icon(1,48)}
                    HStack(spacing:6){icon(3,48);icon(4,48)}
                }
            case .shelf:
                VStack(spacing:-3) {
                    HStack(spacing:6) {
                        ForEach([5,0,1],id:\.self) { i in Image(systemName:icons[i]).frame(width:48,height:66).panel(8,.tile) }
                    }
                    Capsule().fill(Color(white:0.08)).frame(width:198,height:15).panel(8)
                }
            case .command:
                VStack(alignment:.leading,spacing:3) {
                    Label("Convert to WebP",systemImage:"magnifyingglass").foregroundStyle(.secondary).padding(5)
                    ForEach(["Convert to WebP","Compress Image","Resize Image"],id:\.self) { title in
                        Text(title).foregroundStyle(title == "Convert to WebP" ? PresetStyle.selectionText : .white).padding(5).frame(maxWidth:.infinity,alignment:.leading).panel(5,title == "Convert to WebP" ? PresetStyle.selection:MiracleTheme.glass)
                    }
                }.font(.system(size:10,weight:.medium)).padding(9).frame(width:216).panel(11,.black)
            }
        }.font(.system(size:16)).accessibilityHidden(true)
    }
    private func icon(_ index:Int,_ size:CGFloat)->some View {
        Image(systemName:icons[index]).foregroundStyle(index == 1 ? PresetStyle.selectionText : .white).frame(width:size,height:size).panel(9,index == 1 ? PresetStyle.selection : .tile)
    }
}
