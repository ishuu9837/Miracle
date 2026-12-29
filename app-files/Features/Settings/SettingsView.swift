import SwiftUI

struct SettingsView:View {
    @ObservedObject var model:AppModel
    @ObservedObject var settings:SettingsStore
    @State var pane="General"
    @State private var formatSearch = ""
    @State private var family="image"
    @State private var conflict=""
    @State private var packs=false
    @State private var studio=false
    @ObservedObject private var downloads=OfficeDownloads.shared
    let done:()->Void
    init(model:AppModel,settings:SettingsStore,pane:String="General",done:@escaping ()->Void={}) {
        self.model=model; self.settings=settings; _pane=State(initialValue:pane); self.done=done
    }
    private func group<Content:View>(_ title:String,@ViewBuilder content:()->Content)->some View {
        VStack(alignment:.leading,spacing:11) {
            Text(title).font(.headline)
            content()
        }.padding(14).frame(maxWidth:.infinity,alignment:.leading)
        .materialPanel(16)
    }
    private var general:some View {
        Group {
            group("Appearance"){
                WheelSizeControl(store: model.presets)
                Button("Preset Studio…"){studio=true}
            }
            group("General") {
                BackgroundSettings(model:model)
                Toggle("Show Miracle in Dock", isOn: $settings.showInDock)
                Toggle("Show Miracle in menu bar",isOn:$settings.wheel.menu)
                if !settings.showInDock && !settings.wheel.menu {
                    Text("Open Miracle from Applications or Spotlight to return.").font(.caption)
                }
                DisclosureGroup("Feedback and updates") {
                    Toggle("Show What’s New after updates",isOn:$settings.wheel.whatsNew)
                    Toggle("Sound feedback",isOn:$settings.wheel.sound)
                    Toggle("Haptic feedback",isOn:$settings.wheel.haptic)
                }
                Toggle("Show Desktop results in Finder",isOn:$settings.wheel.revealDesktop)
                Toggle("Replace original files",isOn:$settings.wheel.replace)
                Text("For individual image conversions, Miracle checks the new image before moving the original to Trash. Other jobs keep originals.").font(.caption).foregroundStyle(.secondary)
                Toggle("Pause drag shortcuts",isOn:$model.paused)
                Toggle("Keep recent job history",isOn:$settings.historyEnabled)
                Button("Clear history",action:model.clearHistory)
            }
            group("Terminal app") {
                Picker("Terminal", selection: $settings.terminalApp) {
                    Text("Terminal").tag("com.apple.Terminal")
                    Text("iTerm2").tag("com.googlecode.iterm2")
                        .disabled(NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.googlecode.iterm2") == nil)
                }
            }
            group("Drag Modifiers") {
                ForEach(WheelMode.allCases) { mode in
                    Picker(mode == .convert ? "Conversion wheel":"\(mode.rawValue) wheel",selection:Binding(
                        get:{settings.wheel.key(mode)},set:{ value in
                            conflict=settings.wheel.assign(value,to:mode) ? "" : "\(value.rawValue) is already assigned. Choose a free key first."
                        })) {
                            ForEach(DragKey.allCases) { key in Text(key.symbol+" "+key.rawValue).tag(key) }
                        }
                }
                if !conflict.isEmpty {Text(conflict).foregroundStyle(.orange)}
                Button("Reset modifiers"){ settings.wheel.shortcuts=WheelPreferences().shortcuts;conflict="" }
            }
        }.toggleStyle(.checkbox)
    }
    private var formats:some View {
        let order=settings.wheel.orders[family] ?? WheelPreferences.defaults(family)
        let hidden=settings.wheel.hidden[family] ?? []
        return group("Conversion wheel") {
            if family == "image" {
                HStack {
                    Slider(value: $settings.quality, in: 0.1...1, step: 0.05) { Text("Image quality") }
                    Text(settings.quality, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                }
            }
            TextField("Search output formats", text: $formatSearch)
            Picker("File type",selection:$family) {
                ForEach(WheelPreferences.families,id:\.self){Text($0=="epub" ? "EPUB":$0=="pdf" ? "PDF":$0.capitalized).tag($0)}
            }
            Text("Clockwise from the top. The source format is always omitted.").font(.caption).foregroundStyle(.secondary)
            ForEach(order.indices.filter { formatSearch.isEmpty || order[$0].localizedCaseInsensitiveContains(formatSearch) },id:\.self) { i in
                HStack {
                    Toggle(order[i],isOn:Binding(get:{ !hidden.contains(order[i]) },set:{ show in
                        var updated=hidden
                        if show {updated.remove(order[i])} else {updated.insert(order[i])}
                        settings.wheel.hidden[family]=updated
                    })).toggleStyle(.checkbox).disabled(!hidden.contains(order[i]) && order.count-hidden.count <= 2)
                    Spacer()
                    ForEach([-1,1],id:\.self) { delta in
                        Button {
                            var updated=order;updated.swapAt(i,i+delta);settings.wheel.orders[family]=updated
                        } label:{Image(systemName:delta<0 ? "arrow.up":"arrow.down")}
                        .disabled(!order.indices.contains(i+delta)).accessibilityLabel("Move "+order[i]+(delta<0 ? " up":" down"))
                    }
                }
            }
            Button("Restore defaults"){if family == "image" {settings.quality = 0.8};settings.wheel.orders[family]=nil;settings.wheel.hidden[family]=nil}
        }
    }
    private var folders:some View {
        group("Save new files") {
            ForEach(["Default"]+WheelPreferences.families,id:\.self) { key in
                let url=key=="Default" ? settings.outputFolder:settings.wheel.folders[key]
                HStack {
                    Text(key.capitalized).frame(width:91,alignment:.leading)
                    Text(url?.lastPathComponent ?? (key=="Default" ? "Beside original":"Default")).lineLimit(1).help(url?.path ?? "")
                    Spacer()
                    Button("Choose…"){
                        let panel=NSOpenPanel();panel.canChooseFiles=false;panel.canChooseDirectories=true;panel.canCreateDirectories=true
                        if panel.runModal() == .OK { if key=="Default"{settings.outputFolder=panel.url}else{settings.wheel.folders[key]=panel.url} }
                    }
                    Button("Reset"){ if key=="Default"{settings.outputFolder=nil}else{settings.wheel.folders[key]=nil} }.disabled(url==nil)
                }
            }
        }
    }
    var body:some View {
        VStack(spacing:12) {
            Picker("Settings", selection: $pane) {
                ForEach(["General","Formats","Compatibility","Folders","About"],id:\.self) { name in
                    Text(name).tag(name)
                }
            }.labelsHidden().pickerStyle(.segmented).padding(6).materialPanel(16)
            ScrollView {
                VStack(spacing:12) {
                    switch pane {
                    case "General":general
                    case "Formats":formats
                    case "Folders":folders
                    case "Compatibility":
                        group("Conversions by input") {
                            ForEach(["jpg","png","heic","pdf","docx","pptx","xlsx","epub","mp4","mp3","srt","zip"], id: \.self) { ext in
                                let options = CapabilityRegistry.options(for: [URL(fileURLWithPath: "/Example."+ext)], mode: .convert)
                                DisclosureGroup(ext.uppercased()) {
                                    ForEach(options) { option in
                                        LabeledContent(option.title, value: option.unavailableReason ?? "Supported")
                                    }
                                    if options.isEmpty { Text("No conversion available") }
                                }
                            }
                        }
                        group("Conversion engines"){
                            LabeledContent("Video and audio",value:FileManager.default.isExecutableFile(atPath:EngineLocator.ffmpeg.path) ? "Included":"Missing")
                            LabeledContent("Office",value:downloads.ready || FileManager.default.isExecutableFile(atPath:EngineLocator.office.path) ? "Installed":"Optional")
                            LabeledContent("Apple Pages",value:PagesService.available ? "Installed":"Optional")
                            Text("Pages export also needs Automation permission. Office handles rich layouts, slides and spreadsheets.").foregroundStyle(.secondary)
                            Button("Manage optional downloads…"){packs=true}
                        }
                    default:
                        group("About Miracle"){
                            Text("Miracle " + MiracleTheme.version).font(.system(size:13).monospacedDigit())
                            Image(nsImage:MiracleTheme.logo).resizable().frame(width:72,height:72)
                            Text("Your files are processed on this Mac. Pack downloads contact GitHub only when requested.")
                            Link("Release notes",destination:URL(string:"https://github.com/ishuu9837/Miracle/releases")!)
                        }
                    }
                }.padding(.horizontal,4)
            }.id(pane)
            HStack {
                Button("Quit Miracle") { NSApplication.shared.terminate(nil) }
                Spacer()
                Button("Done",action:done).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }.padding(16).frame(width:460,height:560).materialPanel(22)
        .foregroundStyle(Color(rgb:0xeef0ff)).preferredColorScheme(.dark).tint(MiracleTheme.selected)
        .sheet(isPresented:$packs){OptionalDownloads()}
        .sheet(isPresented:$studio){VStack {PresetStudio(model:model,settings:settings,store:model.presets);Button("Done"){studio=false}}.padding().frame(width:860,height:560)}
    }
}

private struct WheelSizeControl: View {
    @ObservedObject var store: PresetStore
    var body: some View {
        HStack {
            Text("Wheel size")
            Slider(value: Binding(get: { store.style(.wheel).sizeLevel }, set: { level in
                var style = store.style(.wheel)
                style.sizeLevel = level
                store.save(style, for: .wheel)
            }), in: -5...5, step: 1).accessibilityLabel("Wheel size")
            Text(store.style(.wheel).scale, format: .percent.precision(.fractionLength(0))).monospacedDigit()
        }
    }
}
