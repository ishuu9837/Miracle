import SwiftUI

struct BatchRecipe:Codable,Equatable {
    var name="My conversions"
    var pattern="{name}-{format}-{index}"
    var targetKB=500
    var targets=[String:String]()
    func stem(_ url:URL,format:String,index:Int)throws->String {
        let value=pattern.replacingOccurrences(of:"{format}",with:format.lowercased())
            .replacingOccurrences(of:"{index}",with:String(format:"%03d",index))
            .replacingOccurrences(of:"{name}",with:url.deletingPathExtension().lastPathComponent)
            .trimmingCharacters(in:.whitespacesAndNewlines)
        guard !value.isEmpty,!value.hasPrefix("."),value.utf8.count<200,
              !value.contains("/"),!value.contains(":"),!value.contains("\0") else {
            throw AppError.input("Choose a shorter visible file name without slashes or colons.")
        }
        return value
    }
}

struct BatchRow:Identifiable {
    let id=UUID()
    let file:URL
    let choices:[FileOption]
    var target:String
    var status="Waiting"
    var outputs=[URL]()
    var failed=false
    var active=false
    var destination:URL?
    init(_ file:URL,recipe:BatchRecipe) {
        self.file=file
        var options=CapabilityRegistry.shiftWheel([file]).filter{$0.unavailableReason==nil}
        func add(_ id:String,_ title:String) {options.append(FileOption(id:id,title:title,symbol:"doc",kind:.context(id)))}
        switch FileCategory.resolve(file) {
        case .image:add("img_remove_exif","Strip metadata");add("batch_image","Fit JPG");add("batch_ocr","OCR PDF")
        case .video:add("batch_video","Fit MP4")
        case .pdf:add("batch_ocr","OCR PDF");add("pdf_protect","Lock PDF");add("batch_unlock","Unlock PDF")
        default:break
        }
        choices=options
        target=recipe.targets[file.pathExtension.lowercased()] ?? choices.first?.title ?? ""
    }
}

@MainActor final class BatchSession:ObservableObject {
    @Published var rows=[BatchRow]()
    @Published var busy=false
    @Published var issue=""
    @Published var recipe=BatchRecipe()
    @Published var password=""
    var task:Task<Void,Never>?
    nonisolated static func expand(_ sources:[URL])throws->[URL] {
        let fm=FileManager.default
        var result=[URL](),seen=Set<URL>()
        func visit(_ file:URL)throws {
            try Task.checkCancellation()
            let meta=try file.resourceValues(forKeys:[.isSymbolicLinkKey,.isDirectoryKey,.isPackageKey,.isRegularFileKey])
            guard meta.isSymbolicLink != true,seen.insert(file.standardizedFileURL).inserted else {return}
            if meta.isDirectory==true && !["pages","rtfd"].contains(file.pathExtension.lowercased()) {
                guard meta.isPackage != true else {return}
                for child in try fm.contentsOfDirectory(at:file,includingPropertiesForKeys:nil,options:.skipsHiddenFiles).sorted(by:{$0.path<$1.path}) {
                    try visit(child)
                }
            } else {result.append(file)}
        }
        for source in sources {try visit(source)}
        return result
    }
    func add(_ urls:[URL]) {
        guard !busy else {return}
        busy=true;issue=""
        task=Task {
            defer {busy=false;task=nil}
            let scan=Task.detached {try Self.expand(urls)}
            do {
                let files=try await withTaskCancellationHandler(operation:{try await scan.value},onCancel:{scan.cancel()})
                var seen=Set(rows.map(\.file))
                for file in files where seen.insert(file).inserted {rows.append(BatchRow(file,recipe:recipe))}
                if files.isEmpty {issue="No regular files found."}
            } catch {issue=error.localizedDescription}
        }
    }
    @Published private(set) var watching:URL?
    private var watchTask:Task<Void,Never>?
    func stopWatching(){
        watchTask?.cancel();watchTask=nil;watching=nil
    }
    func startWatching(_ folder:URL,model:AppModel) {
        guard !busy,rows.isEmpty,watching==nil else {return}
        watching=folder
        issue=""
        watchTask=Task { [weak self] in
            do {
                var scan=try WatchScan(folder)
                while !Task.isCancelled {
                    try await Task.sleep(for:.seconds(2))
                    guard let self,!self.busy,model.canStartBatch else {continue}
                    let fresh=try scan.poll()
                    if fresh.isEmpty {continue}
                    let output=folder.appendingPathComponent("Miracle Results",isDirectory:true)
                    if !FileManager.default.fileExists(atPath:output.path) {
                        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:false)
                    }
                    let info=try output.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])
                    guard info.isDirectory==true,info.isSymbolicLink != true else {throw AppError.input("Choose a folder with a regular Miracle Results directory.")}
                    var ids=Set<UUID>()
                    for url in fresh {
                        var row=BatchRow(url,recipe:recipe)
                        row.destination=output
                        ids.insert(row.id);rows.append(row)
                    }
                    run(model,only:ids)
                }
            } catch {
                if !Task.isCancelled {self?.issue=error.localizedDescription;self?.stopWatching()}
            }
        }
    }
    func run(_ model:AppModel,retry:Bool=false,only:Set<UUID>?=nil) {
        guard !busy else {return}
        guard model.canStartBatch else {issue="Wait for the current job or recovery to finish, then try again.";return}
        busy=true;issue=""
        task=Task {
            defer {busy=false;task=nil;password=""}
            for i in rows.indices where rows[i].outputs.isEmpty && (!retry || rows[i].failed) {
                if Task.isCancelled {break}
                if let only,!only.contains(rows[i].id) {continue}
                let item=rows[i]
                rows[i].active=true;rows[i].failed=false;rows[i].status="Converting"
                defer {rows[i].active=false}
                do {
                    guard let action=item.choices.first(where:{$0.title==item.target}) else {
                        throw AppError.input("No compatible output for this file.")
                    }
                    var params=JobParameters(quality:model.settings.quality)
                    if ["pdf_protect","batch_unlock"].contains(action.id) {params.secret=password}
                    if ["batch_image","batch_video"].contains(action.id) {params.toolValue=String(recipe.targetKB)}
                    params.outputFolder=item.destination ?? model.settings.wheel.folders[WheelPreferences.family(item.file)] ?? model.settings.outputFolder
                    params.outputStem=try recipe.stem(item.file,format:item.target,index:i+1)
                    rows[i].outputs=try await model.queue.run(option:action,inputs:[item.file],parameters:params){_ in}
                    rows[i].status="Saved"
                } catch {
                    rows[i].failed=true
                    rows[i].status=Task.isCancelled ? "Cancelled":error.localizedDescription
                }
            }
        }
    }
}

struct BatchDesk:View {
    @ObservedObject var model:AppModel
    @ObservedObject var session:BatchSession
    @AppStorage("batch.recipes.v2") private var data=Data()
    @Environment(\.dismiss) private var dismiss
    private var saved:[BatchRecipe] {(try? JSONDecoder().decode([BatchRecipe].self,from:data)) ?? []}
    private func save(remove:Bool) {
        var list=saved.filter{$0.name != session.recipe.name}
        if !remove {list.append(session.recipe)}
        if let encoded=try? JSONEncoder().encode(list){data=encoded}
    }
    private func watch(){
        let panel=NSOpenPanel()
        panel.canChooseDirectories=true;panel.canChooseFiles=false
        panel.message="Convert new files while this panel stays open. Results go in Miracle Results. Existing files and subfolders are ignored."
        panel.prompt="Start watching"
        if panel.runModal() == .OK,let folder=panel.url {session.startWatching(folder,model:model)}
    }
    private func add(){
        let panel=NSOpenPanel()
        panel.canChooseDirectories=true;panel.canChooseFiles=true;panel.allowsMultipleSelection=true
        if panel.runModal() == .OK {session.add(panel.urls)}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text("Batch conversions").font(.custom("Manrope",size:24).bold())
                Spacer()
                if let folder=session.watching {
                    Button("Stop watching "+folder.lastPathComponent){session.stopWatching()}.lineLimit(1)
                } else {
                    Button("Watch folder…",action:watch).disabled(session.busy || !session.rows.isEmpty).help("Clear this batch to start watching a folder.")
                    Button("Add files or folders…",action:add).disabled(session.busy)
                }
                Button("Done"){dismiss()}.disabled(session.busy)
            }
            VStack(alignment:.leading) {
                HStack {
                    Menu("Presets"){
                        ForEach(saved,id:\.name){recipe in
                            Button(recipe.name){
                                session.recipe=recipe
                                for i in session.rows.indices where session.rows[i].outputs.isEmpty {
                                    let previous=session.rows[i]
                                    var replacement=BatchRow(previous.file,recipe:recipe)
                                    replacement.destination=previous.destination
                                    session.rows[i]=replacement
                                }
                            }
                        }
                    }.frame(width:135)
                    TextField("Preset name",text:$session.recipe.name)
                    Button("Save preset"){
                        for row in session.rows where !row.target.isEmpty {
                            session.recipe.targets[row.file.pathExtension.lowercased()]=row.target
                        }
                        save(remove:false)
                    }.disabled(session.recipe.name.isEmpty)
                    Button("Delete"){save(remove:true)}.disabled(!saved.contains{$0.name==session.recipe.name})
                }
                if session.rows.contains(where:{$0.target.hasPrefix("Fit ")}) {
                    HStack {Text("Target KB");TextField("KB",value:$session.recipe.targetKB,format:.number.grouping(.never))}
                }
                if session.rows.contains(where:{["Lock PDF","Unlock PDF"].contains($0.target)}) {
                    SecureField("PDF password (12+ characters to lock)",text:$session.password)
                }
                TextField("Output name",text:$session.recipe.pattern)
                Text("Use {name}, {format} and {index}. Format choices are saved by input extension.").font(.caption).foregroundStyle(.secondary)
            }.disabled(session.busy || session.watching != nil)
            ScrollView {
                LazyVStack {
                    ForEach($session.rows){$row in
                        HStack {
                            Text(row.file.lastPathComponent).lineLimit(1).truncationMode(.middle).help(row.file.path)
                            Spacer()
                            if !row.choices.isEmpty {
                                Picker("Output",selection:$row.target){
                                    ForEach(row.choices){Text($0.title).tag($0.title)}
                                }.labelsHidden().frame(width:120).disabled(session.busy || !row.outputs.isEmpty)
                                .onChange(of:row.target){session.recipe.targets[row.file.pathExtension.lowercased()]=$0}
                            }
                            if row.active {ProgressView().controlSize(.small)}
                            if row.outputs.isEmpty {
                                Text(row.status).font(.caption).foregroundStyle(row.failed ? Color.orange:Color.secondary).frame(width:190,alignment:.leading)
                            } else {Button("Show in Finder"){NSWorkspace.shared.activateFileViewerSelecting(row.outputs)}}
                        }.padding(10).background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:12))
                    }
                }
            }.frame(minHeight:170)
            if !session.issue.isEmpty {Text(session.issue).foregroundStyle(.orange)}
            let completed=session.rows.filter{!$0.outputs.isEmpty || $0.failed}.count
            ProgressView(value:Double(completed),total:Double(max(1,session.rows.count))) {Text("\(completed) of \(session.rows.count) processed")}
            HStack {
                if session.busy { Button("Cancel"){session.stopWatching();session.task?.cancel()} }
                else {
                    Button("Clear"){session.rows.removeAll();session.issue=""}
                    Spacer()
                    Button("Retry failed"){session.run(model,retry:true)}.disabled(!session.rows.contains{$0.failed})
                    Button("Convert remaining"){session.run(model)}.buttonStyle(.borderedProminent).disabled(!session.rows.contains{$0.outputs.isEmpty})
                }
            }
        }.padding(26).frame(width:680,height:520).background(Color(rgb:0x090b19))
        .tint(MiracleTheme.selected).preferredColorScheme(.dark).interactiveDismissDisabled(session.busy)
        .onDisappear {session.stopWatching();session.password=""}
        .onDrop(of:[.fileURL],isTargeted:nil){ providers in
            guard !session.busy,session.watching==nil else {return false}
            receiveFiles(providers){session.add($0)};return true
        }
    }
}

/// Only process new top-level files after their size and modification time settle.
struct WatchScan {
    struct Stamp:Equatable {let size:Int;let date:Date}
    let folder:URL
    private var previous=[URL:Stamp]()
    private var seen=Set<URL>()
    init(_ folder:URL)throws {
        self.folder=folder
        _=try poll()
        seen=Set(previous.keys)
    }
    mutating func poll()throws->[URL] {
        let keys:Set<URLResourceKey>=[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey,.contentModificationDateKey]
        let files=try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:Array(keys),options:.skipsHiddenFiles)
        var next=[URL:Stamp](),ready=[URL]()
        for file in files {
            guard let info=try? file.resourceValues(forKeys:keys),info.isRegularFile==true,info.isSymbolicLink != true,
                  let size=info.fileSize,size>0,let date=info.contentModificationDate,FileCategory.resolve(file) != .other else {continue}
            let stamp=Stamp(size:size,date:date)
            next[file]=stamp
            if previous[file]==stamp,seen.insert(file).inserted {ready.append(file)}
        }
        seen.formIntersection(next.keys)
        previous=next
        return ready.sorted{$0.path<$1.path}
    }
}
