import SwiftUI

struct ToolWorkspace: View {
    let tool: ToolEntry
    @ObservedObject var model: AppModel
    let back: ()->Void
    var initial:[URL] = []
    let openRelated:(ToolEntry)->Void
    @State private var reference=false
    @AppStorage("pipeline.resize") private var pipelineWidth=1600
    @AppStorage("pipeline.quality") private var pipelineQuality=82
    @AppStorage("pipeline.presets") private var presets = ""
    @State private var trimStart=0.0
    @State private var trimDuration=10.0
    @State private var trimFormat="wav"
    private var issue:String? {
        if tool.id==642 {return AudioDucking.issue(files)}
        if trimming && (trimStart<0 || trimDuration<=0 || !(trimStart+trimDuration).isFinite) {return "Choose a nonnegative start and a positive duration."}
        if tool.id==611 && pipelineWidth<=0 {return "Choose a positive width in pixels."}
        return FileControls.issue(tool.id,option)
    }
    private var trimming:Bool {tool.id==524 || tool.id==545}
    @State private var preview:PreviewOutput?
    @State private var generation=0
    @State private var clean = false
    private var fileAction:FileOption {
        tool.id==50 && clean ? FileOption(id:"img_remove_exif",title:"Remove metadata",symbol:"photo",kind:.context("img_remove_exif")) : FileTools.action(tool,format:format)
    }
    private var fileParams:JobParameters {
        if trimming {return JobParameters(start:trimStart,duration:trimDuration,toolValue:tool.id==524 ? trimFormat:"")}
        return JobParameters(quality:model.settings.quality,toolValue:tool.id==611 ? "\(pipelineWidth) \(pipelineQuality)" : option)
    }
    private func invalidate() {
        generation+=1; job?.cancel();working=false;preview=nil;error=""
    }
    private func makePreview() {
        invalidate()
        let version=generation, action=fileAction, params=fileParams
        let inputs=FileTools.grouped.contains("library_\(tool.id)") || action.kind == .imagePDF ? files:Array(files.prefix(1))
        working=true
        job=Task {
            defer {if version==generation {working=false}}
            do {
                let rendered=try await PreviewOutput.render(action,inputs:inputs,parameters:params)
                if version==generation && !Task.isCancelled {preview=rendered}
            } catch {if !Task.isCancelled {self.error=error.localizedDescription}}
        }
    }
    @State private var removeQuery = false
    @State private var removeFragment = false
    @State private var input = ""
    @State private var option = ""
    @State private var resetToken=0
    @State private var output = ""
    @State private var error = ""
    @State private var working = false
    @State private var config=EditorOptions(0)
    @State private var live=true
    private var generated:Bool { [514,515,516,517].contains(tool.id) || (tool.id==304 && config.idKind != "Inspect") }
    private var resultName:String {
        if tool.id==663 {return option.lowercased()=="vtt" ? "Subtitles.vtt":"Subtitles.srt"}
        if EditorOptions.csvIDs.contains(tool.id) {return config.separator=="Tab" ? "Results.tsv":"Results.csv"}
        if EditorOptions.jsonIDs.contains(tool.id) && config.action != "Validate" {return config.lines ? "Results.jsonl":"Results.json"}
        return "Result.txt"
    }
    @State private var files: [URL] = []
    @State private var target = false
    @State private var format = "png"
    @State private var job: Task<Void,Never>?
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Button(action:back) { Label("Back",systemImage:"chevron.backward") }.keyboardShortcut(.cancelAction)
                Divider().frame(height:20)
                Image(systemName:tool.icon).foregroundStyle(MiracleTheme.selected)
                Text(tool.title).font(.title2.bold())
                if MathTools.hints[tool.id]==nil && !BillDraft.ids.contains(tool.id) && !SocialCanvas.ids.contains(tool.id) && (TextTools.ids.contains(tool.id) || FileTools.ids.contains(tool.id)) {
                    Button {job?.cancel();working=false;input="";resetToken+=1;option=tool.id==663 ? "srt":"";files=[];output="";error="";config=EditorOptions(tool.id)} label:{Label("Clear",systemImage:"xmark.circle")}.buttonStyle(.bordered)
                }
                Spacer()
                if OptionProfile.byTool[tool.id] != nil {
                    Button {reference=true} label:{Label("Options reference",systemImage:"book")}.buttonStyle(.bordered)
                }
            }.sheet(isPresented:$reference){OptionReference(current:tool.id,open:openRelated)}
            Label("Input   ·   " + tool.acceptedInput, systemImage: "arrow.down.doc")
                .font(.callout.weight(.medium)).foregroundStyle(.primary)
                .fixedSize(horizontal:false, vertical:true)
                .padding(.horizontal,12).padding(.vertical,8)
                .frame(maxWidth:.infinity,alignment:.leading)
                .background(Color.accentColor.opacity(0.13), in: RoundedRectangle(cornerRadius:9))
                .accessibilityLabel("Accepted input: " + tool.acceptedInput)
            if MathTools.hints[tool.id] != nil {
                CalculatorDesk(tool:tool)
            } else if BillDraft.ids.contains(tool.id) {
                BillDesk(tool:tool)
            } else if PagePlan.modes[tool.id] != nil {
                PageDesk(tool:tool,model:model,files:$files,plan:PagePlan(tool.id))
            } else if ImageRecipe.ids.contains(tool.id) {
                ImageEditor(tool:tool,model:model,files:$files,recipe:ImageRecipe(id:tool.id))
            } else if SocialCanvas.ids.contains(tool.id) {
                SocialCanvas(selected:tool.id,round:tool.id==502,initial:initial.first)
            } else if [118,220].contains(tool.id) {
                SourceDesk(tex:tool.id==118)
            } else if CaptureDesk.ids.contains(tool.id) {
                CaptureDesk(id:tool.id).id(tool.id)
            } else if LiveDesk.ids.contains(tool.id) {
                LiveDesk(id:tool.id)
            } else if CreativeDesk.ids.contains(tool.id) {
                CreativeDesk(tool:tool)
            } else if FileTools.ids.contains(tool.id) {
                Text(FileTools.hint(tool.id)).foregroundStyle(.secondary)
                VStack(spacing:14) {
                    if let first=files.first,!first.hasDirectoryPath {
                        HStack {
                            FilePreviewPane(title:tool.id==642 ? "Background":files.count>1 ? "First file":"Original",url:first)
                            if let preview {FilePreviewPane(title:"Output preview",url:preview.url)}
                        }
                    } else { Image(systemName:"tray.and.arrow.down").font(.largeTitle) }
                    if tool.id==642 {
                        HStack(spacing:14) {
                            duckSlot(0,"Background")
                            Button {files.swapAt(0,1)} label:{Image(systemName:"arrow.left.arrow.right")}
                                .disabled(files.count != 2).help("Swap tracks")
                            duckSlot(1,"Voice")
                        }.padding(.horizontal,16).padding(.bottom,12)
                    } else {
                    Text(files.isEmpty ? "Drop files here" : "\(files.count) selected").font(.title3.bold())
                    Text(files.prefix(4).map(\.lastPathComponent).joined(separator:" • ")).lineLimit(2)
                    Button("Choose files…") {
                        let picker = NSOpenPanel(); picker.allowsMultipleSelection = true
                        picker.canChooseDirectories = [390,391,620,621,622].contains(tool.id)
                        if picker.runModal() == .OK { files = picker.urls }
                    }.buttonStyle(.bordered)
                    }
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
                .background(.white.opacity(0.05),in:RoundedRectangle(cornerRadius:22,style:.continuous))
                .overlay(RoundedRectangle(cornerRadius:22,style:.continuous).strokeBorder(target ? MiracleTheme.selected : .white.opacity(0.2)))
                .onDrop(of:[.fileURL],isTargeted:$target) { providers in receiveFiles(providers) { urls in
                    if tool.id==642 && files.count==1 && urls.count==1 {files+=urls}
                    else {files=urls}
                }; return true }
                .onChange(of:files){_ in invalidate()}.onChange(of:option){_ in invalidate()}
                .onChange(of:clean){_ in invalidate()}.onChange(of:format){_ in invalidate()}
                .onChange(of:pipelineWidth){_ in invalidate()}.onChange(of:pipelineQuality){_ in invalidate()}
                if let choices = FileTools.choices[tool.id] {
                    Picker("Export as",selection:$format) { ForEach(choices,id:\.self) { Text($0.uppercased()).tag($0) } }.onAppear { format = choices[0] }
                }
                if tool.id==50 {
                    Picker("Mode",selection:$clean) { Text("Inspect EXIF").tag(false);Text("Remove metadata • PNG").tag(true) }.pickerStyle(.segmented)
                }
                if trimming {
                    HStack {
                        Text("Start (seconds)")
                        TextField("Start",value:$trimStart,format:.number.grouping(.never))
                        Text("Duration (seconds)")
                        TextField("Length",value:$trimDuration,format:.number.grouping(.never))
                        if tool.id==524 {Picker("Output",selection:$trimFormat){Text("WAV").tag("wav");Text("M4A").tag("m4a")}.frame(width:140)}
                    }.padding(12).panel().onChange(of:trimStart){_ in invalidate()}.onChange(of:trimDuration){_ in invalidate()}.onChange(of:trimFormat){_ in invalidate()}
                } else if tool.id==611 {
                    HStack {
                        Text("Resize")
                        TextField("Pixels",value:$pipelineWidth,format:.number.grouping(.never)).frame(width:65)
                        Text("px → JPEG")
                        Stepper("\(pipelineQuality)%",value:$pipelineQuality,in:1...100)
                        Text("→ WebP")
                        Spacer()
                        Menu("Presets") {
                            Button("Save current settings") {
                                let key="\(pipelineWidth) × \(pipelineQuality)%"
                                var items=presets.components(separatedBy:"|").filter{!$0.isEmpty && $0 != key}
                                items.insert(key,at:0);presets=items.prefix(20).joined(separator:"|")
                            }
                            ForEach(presets.split(separator:"|").map(String.init),id:\.self) { key in
                                Button(key) {
                                    let nums=key.split(whereSeparator:{!$0.isNumber}).compactMap{Int($0)}
                                    if nums.count==2 {pipelineWidth=nums[0];pipelineQuality=nums[1]}
                                }
                            }
                        }.fixedSize()
                    }.padding(12).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:14))
                } else if FileTools.options.contains(tool.id) {
                    FileControls(id:tool.id,option:$option).id(resetToken)
                }
                if let issue {Text(issue).foregroundStyle(.orange).font(.callout)
                }
                HStack {
                    Text("New files are saved using your output settings.").foregroundStyle(.secondary)
                    Spacer()
                    if !fileAction.needsPanel || trimming, ["Images","PDF","Media","Data"].contains(tool.category), ![107,155,161,125,33,4,30].contains(tool.id) {
                        if working {ProgressView().controlSize(.small);Button("Cancel preview"){invalidate()}}
                        else {Button("Preview output"){makePreview()}.buttonStyle(.bordered).disabled(files.isEmpty || model.running || issue != nil)}
                    }
                    Button("Run tool") {
                        invalidate()
                        model.selected=files
                        if fileAction.needsPanel && !trimming {model.select(fileAction)}
                        else {model.run(fileAction,parameters:fileParams)}
                    }.buttonStyle(.borderedProminent).controlSize(.large).disabled(files.isEmpty || model.running || issue != nil)
                }
            } else {
                if EditorOptions.specific.contains(tool.id) {
                    if tool.id != 313 {EditorControls(id:tool.id,options:$config)}
                } else {Text(TextTools.hint(tool.id)).foregroundStyle(.secondary).textSelection(.enabled)}
                HStack(spacing:16) {
                    if !generated {editor("Input",$input)}
                    editor("Result",$output)
                }
                if EditorOptions.specific.contains(tool.id) {EmptyView()}
                else if [297,302].contains(tool.id) {
                    HStack {
                        Toggle("Remove all parameters",isOn:$removeQuery)
                        Toggle("Remove #fragment",isOn:$removeFragment)
                        Spacer()
                        Button("Clean link") {run()}.buttonStyle(.bordered)
                    }.onChange(of:removeQuery){_ in run()}.onChange(of:removeFragment){_ in run()}
                } else if [250,315,317,651].contains(tool.id) { SecureField("Secret",text:$option) } else if tool.id==663 {
                    Picker("Subtitle format",selection:$option){Text("SRT").tag("srt");Text("VTT").tag("vtt")}.pickerStyle(.segmented)
                } else if [287,288,289,290,294].contains(tool.id) {
                    Picker("Mode",selection:$option){Text("Encode").tag("");Text("Decode").tag("decode")}.pickerStyle(.segmented)
                } else if ![318,319,320,323,329,331,339,342,345,346,347,349,351,352,354,357,359,650,652].contains(tool.id) {
                    TextField([223:"Second version",332:"Second version",355:"Second version",268:"Regular expression",270:"Regular expression",271:"Regular expression",303:"Base URL"][tool.id] ?? tool.title+" · optional parameter",text:$option).textFieldStyle(.roundedBorder)
                }
                HStack {
                    if !generated {
                    Toggle("Live result",isOn:$live).toggleStyle(.switch).controlSize(.small)
                    Button("Load text…") {
                        let picker = NSOpenPanel()
                        if picker.runModal() == .OK,let url = picker.url {
                            do { input = String(decoding:try NativeTools.bounded(url),as:UTF8.self) } catch { self.error = error.localizedDescription }
                        }
                    }
                    }
                    Button(generated ? "Generate":"Run") { run() }.keyboardShortcut(.return,modifiers:.command).buttonStyle(.borderedProminent).disabled(working)
                    if working { ProgressView().controlSize(.small) }
                    Spacer()
                    Button("Copy result") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(output,forType:.string) }.disabled(output.isEmpty)
                    Button("Save…") {
                        let picker = NSSavePanel(); picker.nameFieldStringValue = resultName
                        if picker.runModal() == .OK,let url = picker.url {
                            do { try output.write(to:url,atomically:true,encoding:.utf8) } catch { self.error = error.localizedDescription }
                        }
                    }.disabled(output.isEmpty)
                }.buttonStyle(.bordered)
                .onChange(of:input){_ in refresh()}
                .onChange(of:config){_ in refresh()}
                .onChange(of:option){_ in refresh()}
                .onChange(of:live){_ in refresh()}
            }
            if !error.isEmpty { Text(error).foregroundStyle(MiracleTheme.selected).textSelection(.enabled) }
        }.padding(26).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
            .onAppear {
                if tool.id==663 {option="srt"}
                config=EditorOptions(tool.id)
                if files.isEmpty { files = initial }
                if TextTools.ids.contains(tool.id),!FileTools.ids.contains(tool.id),let file=initial.first,
                    let data=try? NativeTools.bounded(file),let source=String(data:data,encoding:.utf8) {input=source}
            }
            .onDisappear { job?.cancel() }
    }
    private func duckSlot(_ index:Int,_ name:String)->some View {
        Button {
            let panel=NSOpenPanel()
            panel.allowedContentTypes=index==0 ? [.audio,.movie]:[.audio]
            if panel.runModal() == .OK,let url=panel.url {
                if files.indices.contains(index) {files[index]=url}
                else if files.count==index {files.append(url)}
            }
        } label:{
            VStack(alignment:.leading,spacing:4) {
                Text(name).font(.caption.bold()).foregroundStyle(.secondary)
                Text(files.indices.contains(index) ? files[index].lastPathComponent:"Choose "+name.lowercased()+"…")
                    .lineLimit(1).truncationMode(.middle)
            }.frame(maxWidth:.infinity,alignment:.leading).padding(8)
        }.buttonStyle(.bordered).disabled(files.count<index)
    }
    func editor(_ title:String,_ value:Binding<String>) -> some View {
        VStack(alignment:.leading) {
            Text(title).font(.headline)
            TextEditor(text:value).font(.system(.body,design:.monospaced)).scrollContentBackground(.hidden).padding(12)
                .panel(14,MiracleTheme.glass)
        }
    }
    func refresh() {
        job?.cancel();working=false;error="";output=""
        guard !generated,live,!input.isEmpty,input.utf8.count<=256000,!config.regex,
              ![250,252,268,270,271,315,317,331,650].contains(tool.id) else {return}
        run(delayed:true)
    }
    func run(delayed:Bool=false) {
        job?.cancel()
        let id = tool.id, text = input, options=config
        let extra = [297,302].contains(id) ? (removeQuery ? "query":"")+(removeFragment ? "fragment":"") : option
        error = ""; output = ""; working = true
        job = Task {
            defer { if !Task.isCancelled {working=false} }
            do {
                if delayed {try await Task.sleep(for:.milliseconds(250))}
                let value = try await Task.detached(priority:.userInitiated) {try options.process(id,text,extra)}.value
                if !Task.isCancelled { output = value }
            } catch { if !Task.isCancelled {self.error = error.localizedDescription} }
        }
    }
}
