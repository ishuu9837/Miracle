import UniformTypeIdentifiers
import SwiftUI

struct WelcomeView: View {
    @ObservedObject var model: AppModel
    @State private var targeted = false
    @Binding var mode: WheelMode
    @Binding var inputs:[URL]
    let open:(ToolEntry)->Void
    @AppStorage("didTour214") private var toured = false
    private let accent = MiracleTheme.selected
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                VStack(alignment:.leading,spacing:7) {
                    Text("Quick Actions").font(.system(size:32,weight:.bold))
                    Text("Select an action, add your files, and let Miracle do the rest.").foregroundStyle(.secondary)
                }
                Spacer()
                Text("On device").font(.callout).foregroundStyle(.secondary).frame(width:136,height:32).panel(18)
            }.padding(.bottom,4)
            HStack(spacing:12) {
                ForEach(WheelMode.allCases) { item in
                    modeButton(item)
                }
            }
            if !inputs.isEmpty {
                HStack {
                    Text(inputs.count == 1 ? inputs[0].lastPathComponent : "\(inputs.count) files").font(.headline)
                    Spacer()
                    Button("Clear"){inputs = []}
                }
                LazyVGrid(columns:[GridItem(.adaptive(minimum:140))]) {
                    if mode == .convert {
                        ForEach(ToolEntry.relevant(inputs)) { tool in
                            Button {open(tool)} label:{ Label(tool.title,systemImage:tool.icon).frame(maxWidth:.infinity,minHeight:42) }.buttonStyle(.bordered)
                        }
                    }
                    ForEach(ContextActionEngine.options(inputs,mode:mode).flatMap { $0.kind == .choices ? $0.children : [$0] },id:\.id) { option in
                        Button {model.selected = inputs; model.select(option)} label:{ Label(option.title,systemImage:option.symbol).frame(maxWidth:.infinity,minHeight:42) }.buttonStyle(.bordered)
                    }
                }
            }
            dropZone
            if !toured {
                HStack {
                    Label("Select files in Finder, press ⇧ Shift, then click an option or drop onto it.",systemImage:"shift")
                    Spacer()
                    Button("Got it"){ toured = true }.bold()
                }.padding(14).panel()
            }
            if let output=model.outputs.first,!model.running {
                HStack {
                    OutputThumbnail(url:output).id(output)
                    VStack(alignment:.leading) {
                        Text(output.lastPathComponent).lineLimit(1).truncationMode(.middle)
                        Text(model.sizeSummary).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Reveal in Finder"){NSWorkspace.shared.activateFileViewerSelecting(model.outputs)}.padding(.horizontal,15).padding(.vertical,7).panel(18)
                }.padding(9).panel()
            }
        }.buttonStyle(.plain).padding(22)
    }

    private func modeButton(_ item:WheelMode)->some View {
        let active = item == mode
        return Button { mode = item } label: {
            HStack(spacing:16) {
                Image(systemName:item.workspaceSymbol).font(.system(size:23)).frame(width:30)
                VStack(alignment:.leading,spacing:8) {
                    Text(item.workspaceTitle).font(.system(size:17,weight:.bold))
                    Text(item.caption).font(.callout).lineLimit(2).minimumScaleFactor(0.82).opacity(active ? 1 : 0.72)
                }
                Spacer(minLength:0)
            }.padding(.horizontal,16).frame(minWidth:0,maxWidth:.infinity,minHeight:86)
                .overlay(alignment:.topTrailing) {
                    if active {Image(systemName:"checkmark").font(.caption.bold()).padding(14)}
                }.panel(12,active ? accent : .tile).contentShape(Rectangle())
        }.accessibilityAddTraits(active ? .isSelected : [])
            .animation(reduceMotion ? nil : .easeOut(duration:0.16),value:active)
    }

    private var dropZone:some View {
        let shape = RoundedRectangle(cornerRadius:18,style:.continuous)
        return VStack(spacing:12) {
            Image(systemName:"arrow.down.to.line").font(.system(size:23))
                .frame(width:60,height:60).panel(16,targeted ? accent : .tile)
            Text(targeted ? "Release to see your options" : "Drop files here")
                .font(.system(size:25,weight:.bold))
            Text(mode == .convert ? "Choose an output format after adding files." : mode == .tools ? "See editing tools for the files you add." : "Copy, move or share the files you add.")
                .foregroundStyle(.secondary)
            Button {
                let picker = NSOpenPanel()
                picker.allowsMultipleSelection = true
                picker.canChooseDirectories = true
                if picker.runModal() == .OK {inputs = picker.urls;model.selected = inputs}
            } label: {
                Label("Choose files…",systemImage:"folder").font(.headline)
                    .frame(width:180,height:42)
                    .panel(10,.tile)
            }.keyboardShortcut("o",modifiers:.command).padding(.top,4)
            Text("Images · PDFs · Documents · Audio · Video · Archives · Folders").font(.caption).foregroundStyle(.secondary)
        }.padding(.vertical,27).frame(maxWidth:.infinity)
            .background(targeted ? accent.opacity(0.24) : Color(white:0.13),in:shape)
            .overlay(shape.strokeBorder(accent,lineWidth:targeted ? 3 : 1.5))
            .contentShape(shape)
            .animation(reduceMotion ? nil : .spring(response:0.25,dampingFraction:0.85),value:targeted)
            .onDrop(of:[.fileURL],isTargeted:$targeted) { providers in
                receiveFiles(providers) { urls in
                    inputs = urls;model.selected = urls
                }
                return true
            }
    }
}

struct HistoryView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack { Text("Recent jobs").font(DesignTokens.title); Spacer(); Button("Clear", action: model.clearHistory).disabled(model.history.isEmpty) }
            if model.history.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "clock").font(.largeTitle).foregroundStyle(.tertiary)
                    Text("No conversions yet.").foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, minHeight: 180)
            } else {
                List(model.history) { entry in
                    HStack(spacing: 12) {
                        Image(systemName: entry.status == "succeeded" ? "checkmark.circle" : entry.status == "cancelled" ? "minus.circle" : "exclamationmark.circle")
                            .foregroundStyle(entry.status == "succeeded" ? .green : .secondary)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.operation).font(.headline)
                            Text(entry.name).lineLimit(1).truncationMode(.middle).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(entry.date, style: .relative).font(.caption).foregroundStyle(.secondary)
                    }.padding(.vertical, 4)
                }.frame(height: 300)
            }
        }.padding(20).frame(width: 480)
    }
}

private struct OutputThumbnail:View {
    let url:URL
    @State private var preview:NSImage?
    var body:some View {
        Image(nsImage:preview ?? NSWorkspace.shared.icon(forFile:url.path))
            .resizable().scaledToFit().frame(width:34,height:34)
            .task {
                let image=await Task.detached { [url] in
                    guard let src=CGImageSourceCreateWithURL(url as CFURL,nil) else {return nil as CGImage?}
                    return CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:160,kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary)
                }.value
                if let image {preview=NSImage(cgImage:image,size:.zero)}
            }
    }
}

struct OptionalDownloads:View {
    @Environment(\.dismiss) private var dismiss
    @State private var pages = PagesService.available
    @State private var ready = OfficePack.bundled?.installed ?? false
    @State private var busy = false
    @State private var issue = ""
    @State private var removing = false
    private func choose(_ pack:OfficePack) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.zip]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        busy = true
        issue = ""
        Task {
            defer { busy = false }
            do {
                try await pack.install(url,at:pack.directory)
                ready = pack.installed
            } catch { issue = error.localizedDescription }
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:18) {
            HStack {
                Image(nsImage:MiracleTheme.logo).resizable().frame(width:62,height:62)
                Text("Welcome to Miracle 1.8.1").font(.title.bold())
            }
            Text("Drag a file in Finder and tap Shift to convert or Command to edit. Keep dragging until you reach the tool you want.")
            Divider()
            HStack {
                Label("Apple Pages",systemImage:"doc.richtext").font(.headline)
                Spacer()
                if pages { Label("Installed",systemImage:"checkmark.circle") }
                else { Link("Get Pages ↗",destination:URL(string:"https://apps.apple.com/app/id361309726")!) }
            }
            Text("Optional for native .pages export. Install Pages from the App Store and allow Miracle to control Pages when macOS asks. You can continue without it.").foregroundStyle(.secondary)
            Label("FFmpeg · Audio and video included",systemImage:"waveform")
            if let pack = OfficePack.bundled {
                HStack {
                    Label("Office · Documents and slides",systemImage:"doc.text").font(.headline)
                    Spacer()
                    if busy { ProgressView().controlSize(.small) }
                    else if ready { Button("Remove"){ removing = true } }
                    else { Button("Install ZIP…"){ choose(pack) } }
                }.confirmationDialog("Remove Office from this Mac?",isPresented:$removing) {
                    Button("Remove Office",role:.destructive) {
                        do { try FileManager.default.removeItem(at:pack.directory); ready = false; issue = "" }
                        catch { issue = error.localizedDescription }
                    }
                }
                Text("Office \(pack.version) · \(ByteCountFormatter.string(fromByteCount:pack.bytes,countStyle:.file)) download · \(ByteCountFormatter.string(fromByteCount:pack.installedKB * 1024,countStyle:.file)) installed").foregroundStyle(.secondary)
                if !ready { Text("Select the matching ZIP for rich documents, spreadsheets, slides and some PDF exports. You can skip this step.") }
                if !issue.isEmpty { Text(issue).foregroundStyle(.red) }
            }
            HStack {
                Button("Check again"){ pages=PagesService.available; ready=OfficePack.bundled?.installed ?? false }
                Spacer()
                Button("Continue"){dismiss()}.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }.padding(28).frame(width:500).fixedSize(horizontal:false,vertical:true).tint(MiracleTheme.selected).preferredColorScheme(.dark)
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in pages=PagesService.available}
    }
}
