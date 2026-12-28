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
    var finish:(()->Void)? = nil
    var manifest:OfficePack?=OfficePack.bundled
    @Environment(\.dismiss) private var dismiss
    @State private var pages = PagesService.available
    @ObservedObject private var manager=OfficeDownloads.shared
    private var ready:Bool { manager.ready }
    private var busy:Bool { manager.busy }
    private var issue:String { manager.issue }
    @State private var removing = false
    private func choose(_ pack:OfficePack) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.zip]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        manager.start(pack,archive:url)
    }
    @State private var selected=false
    private func row<Content:View>(_ title:String,_ detail:String,@ViewBuilder control:()->Content)->some View {
        HStack {
            VStack(alignment:.leading,spacing:4){
                Text(title).bold()
                Text(detail).font(.custom("Manrope",size:12)).foregroundStyle(Color(rgb:0x9b9faf))
            }
            Spacer()
            control()
        }.padding(14).background(Color(rgb:0x0a0a0d),in:RoundedRectangle(cornerRadius:14))
        .overlay(RoundedRectangle(cornerRadius:14).stroke(Color(rgb:0x262a4d)))
    }
    var body:some View {
        VStack(spacing:12) {
            Text("OPTIONAL PACKS").font(.custom("Doto",size:12).bold()).foregroundStyle(Color(rgb:0x8fa0ff))
            Text("Unlock more conversions").font(.custom("Manrope",size:26).bold())
            Text("Files stay on your Mac. Optional packs require an internet connection to download.").fixedSize(horizontal:false,vertical:true).foregroundStyle(.secondary)
            if let pack=manifest {
                row("Office pack","Word, Excel, PowerPoint") {
                    if busy { Button("Pause"){manager.pause()} }
                    else if ready { Button("Remove"){removing=true} }
                    else if pack.online == true { Toggle("Office",isOn:$selected).labelsHidden().toggleStyle(.checkbox) }
                }.confirmationDialog("Remove Office from this Mac?",isPresented:$removing) {
                    Button("Remove Office",role:.destructive){manager.remove(pack)}
                }
                Text("\(ByteCountFormatter.string(fromByteCount:pack.bytes,countStyle:.file)) download · \(ByteCountFormatter.string(fromByteCount:pack.installedKB*1024,countStyle:.file)) installed").font(.caption).foregroundStyle(.secondary)
                if busy {ProgressView(value:manager.progress)}
                if !issue.isEmpty {Text(issue).foregroundStyle(.red).font(.caption)}
            } else {Text("Office pack manifest unavailable").font(.caption)}
            row("Video pack","FFmpeg · Audio and video"){Label("Included",systemImage:"checkmark")}
            row("Apple Pages","Native .pages export"){
                if pages {Text("Installed")}
                else {Link("Get Pages ↗",destination:URL(string:"https://apps.apple.com/app/id361309726")!)}
            }
            if let pack=manifest,!busy,!ready {
                if pack.online == true {
                Button {manager.start(pack)} label:{
                    Text(pack.canResume ? "Resume":"Download selected")
                        .frame(maxWidth:.infinity).padding(12).background(Color(rgb:0x5468ff),in:Capsule())
                }.buttonStyle(.plain).disabled(!selected).opacity(selected ? 1:0.5)
                } else {
                    Text("Select "+pack.remote.lastPathComponent+" from the preview files.").font(.caption).foregroundStyle(.secondary)
                }
                Button("Install Office ZIP…"){choose(pack)}.buttonStyle(.borderedProminent)
            }
            Button(finish == nil ? "Done":(busy || ready ? "Continue":"Skip for now")){
                if let finish {finish()} else {dismiss()}
            }.keyboardShortcut(.defaultAction).buttonStyle(.plain)
        }.font(.custom("Manrope",size:14)).frame(width:420).padding(24).fixedSize(horizontal:false,vertical:true)
        .background(Color(rgb:0x090b19),in:RoundedRectangle(cornerRadius:28))
        .overlay(RoundedRectangle(cornerRadius:28).stroke(Color(rgb:0x262a4d)))
        .tint(Color(rgb:0x5468ff)).preferredColorScheme(.dark)
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in pages=PagesService.available}
    }
}

struct MiracleSpark:Shape {
    func path(in rect:CGRect)->Path {
        var p=Path()
        p.move(to:CGPoint(x:512,y:232))
        func quad(_ a:CGFloat,_ b:CGFloat,_ x:CGFloat,_ y:CGFloat) {
            p.addQuadCurve(to:CGPoint(x:x,y:y),control:CGPoint(x:a,y:b))
        }
        quad(552,472,792,512);quad(552,552,512,792);quad(472,552,232,512);quad(472,472,512,232)
        p.closeSubpath()
        p.move(to:CGPoint(x:745,y:225))
        quad(756,292,823,303);quad(756,315,745,382);quad(734,315,667,303);quad(734,292,745,225)
        p.closeSubpath()
        let scale=min(rect.width/620,rect.height/620)
        return p.applying(CGAffineTransform(translationX:rect.midX-542*scale,y:rect.midY-500*scale).scaledBy(x:scale,y:scale))
    }
}

struct Entrance:View {
    let done:()->Void
    var manifest:OfficePack?=OfficePack.bundled
    @State var step=0
    @State private var offset:CGFloat=0
    @State var appeared=false
    @Environment(\.accessibilityReduceMotion) private var reduce
    private func enter(){ if step==0 {step=1} }
    var body:some View {
        VStack(spacing:16) {
            if step==2 { ViewThatFits(in:.vertical) { OptionalDownloads(finish:done,manifest:manifest); ScrollView {OptionalDownloads(finish:done,manifest:manifest)} } }
            else {
                Group {
                    if step==0 { MiracleSpark().fill(Color(rgb:0xc3ceff)) }
                    else { Image(systemName:"checkmark").resizable().scaledToFit().foregroundStyle(Color(rgb:0xc3ceff)) }
                }.frame(width:120,height:120)
                    .rotationEffect(.degrees(appeared || reduce ? 0:-120))
                    .scaleEffect(appeared || reduce ? 1:0.01)
                Text(step==0 ? "Miracle":"Welcome").font(.custom("Manrope",size:72).bold())
                Text(step==0 ? "A little file magic.":"Miracle is ready.").foregroundStyle(Color(rgb:0x9b9faf))
                if step==0 {
                    ZStack(alignment:.leading) {
                        Capsule().fill(Color(rgb:0x39393c))
                        Text("SLIDE TO ENTER").font(.custom("Doto",size:20).bold()).tracking(2)
                            .frame(maxWidth:.infinity).padding(.leading,70).opacity(1-offset/268)
                        Circle().fill(.white).frame(width:60,height:60)
                            .overlay(Image(systemName:"chevron.right").font(.system(size:23,weight:.bold)).foregroundStyle(.black))
                            .padding(6).offset(x:offset)
                            .gesture(DragGesture(minimumDistance:1).onChanged { drag in
                                offset=min(268,max(0,drag.translation.width))
                                if offset>254.6 { enter() }
                            }.onEnded { _ in withAnimation(reduce ? nil:.easeOut){offset=0} })
                    }.frame(width:340,height:72)
                    .accessibilityElement(children:.ignore).accessibilityLabel("Slide to enter")
                    .accessibilityAddTraits(.isButton).accessibilityAction { enter() }
                    .background(Button("Enter",action:enter).keyboardShortcut(.defaultAction).opacity(0).accessibilityHidden(true))
                    HStack(spacing:10) {
                        ForEach(["100% ON-DEVICE","\(ToolEntry.all.count) TOOLS","macOS"],id:\.self) { title in
                            Text(title).font(.custom("Doto",size:12).bold()).padding(.horizontal,10).padding(.vertical,5).background(.white.opacity(0.06),in:Capsule())
                        }
                    }
                }
            }
        }.font(.custom("Manrope",size:16)).foregroundStyle(Color(rgb:0xeef0ff))
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .background(LinearGradient(stops:[.init(color:Color(rgb:3),location:0.4),.init(color:Color(rgb:0x141a5c),location:1)],startPoint:.topLeading,endPoint:.bottomTrailing))
        .onAppear {withAnimation(reduce ? nil:.easeOut(duration:1)){appeared=true}}
        .animation(reduce ? nil:.easeOut(duration:0.6),value:step)
        .task(id:step) {
            if step==1 {try? await Task.sleep(for:.milliseconds(1500)); if !Task.isCancelled {step=2}}
        }
    }
}
