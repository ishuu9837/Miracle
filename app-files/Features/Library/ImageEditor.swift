import SwiftUI

struct ImageEditor:View {
    let tool:ToolEntry
    @ObservedObject var model:AppModel
    @Binding var files:[URL]
    @State var recipe:ImageRecipe
    @State private var index=0
    @State private var individual=false
    @State private var shared:ImageRecipe?
    @State private var overrides:[URL:ImageRecipe]=[:]
    private func move(to next:Int) {
        guard files.indices.contains(next) else {return}
        if individual,let source {
            overrides[source]=recipe
            recipe=overrides[files[next]] ?? shared ?? recipe
        }
        index=next
        undoStack=[];redoStack=[]
    }
    private var presetBar:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Picker("Crop",selection:$recipe.crop) {
                    ForEach(ImageRecipe.crops.prefix(6),id:\.self){Text($0).tag($0)}
                    if !ImageRecipe.crops.prefix(6).contains(recipe.crop) {Text(recipe.crop).tag(recipe.crop)}
                }.pickerStyle(.segmented)
                Menu("Long edge") {
                    ForEach([640,1024,1280,1920,2048,2560,3840],id:\.self){ size in
                        Button(String(size)+" px"){recipe.sizing="Max size";recipe.width=size}
                    }
                }.frame(width:116)
            }
            if recipe.crop=="Free" {
                HStack {
                    slider("Width %",$recipe.cropWidth,1...100)
                    slider("Height %",$recipe.cropHeight,1...100)
                }
            }
            if !["Original","Circle"].contains(recipe.crop) {
                HStack {
                    slider("Horizontal position",$recipe.cropX,0...100)
                    slider("Vertical position",$recipe.cropY,0...100)
                }
            }
        }.padding(12).panel()
    }
    @State private var zipImages=false
    @State private var undoStack=[ImageRecipe]()
    @State private var redoStack=[ImageRecipe]()
    @State private var restoring=false
    @State private var preview:PreviewOutput?
    @State private var rendered:Request?
    @State private var error=""
    @State private var advanced=false
    @State private var originalSize=0
    @State private var outputSize=0
    @State private var outputPixels=""
    @State private var targeted=false
    private struct Request:Equatable {
        let source:URL?
        let options:ImageRecipe
    }
    private var source:URL? {files.indices.contains(index) ? files[index]:files.first}
    private var request:Request {Request(source:source,options:recipe)}
    private var current:Bool {rendered == request && preview != nil}
    private var action:FileOption {FileOption(id:"editor.\(tool.id)",title:tool.title,symbol:"photo",kind:.image(recipe.format))}
    private var params:JobParameters {JobParameters(imageRecipe:recipe)}
    private var lossy:Bool {["jpeg","heic"].contains(recipe.format)}
    private func choose() {
        let picker=NSOpenPanel()
        picker.allowedContentTypes=[.image];picker.allowsMultipleSelection=true
        if picker.runModal() == .OK {index=0;files=picker.urls}
    }
    private func metric(_ label:String,_ value:String)->some View {
        VStack(alignment:.leading,spacing:5) {
            Text(label).foregroundStyle(.secondary).font(.callout)
            Text(value).bold().monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }.padding(12).frame(maxWidth:.infinity,alignment:.leading).panel()
    }
    private func control<V:View>(_ title:String,@ViewBuilder _ content:()->V)->some View {
        VStack(alignment:.leading,spacing:7) {
            Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
            content().frame(maxWidth:.infinity,alignment:.leading).frame(height:28)
        }
    }
    private func select(_ title:String,_ value:Binding<String>,_ options:[String])->some View {
        control(title) {
            Picker(title,selection:value){ForEach(options,id:\.self){Text($0).tag($0)}}.labelsHidden()
        }
    }
    private func slider(_ title:String,_ value:Binding<Double>,_ range:ClosedRange<Double>)->some View {
        control(title+" (\(Int(value.wrappedValue)))"){Slider(value:value,in:range,step:1).accessibilityLabel(title)}
    }
    private func color(_ label:String,_ rgb:Binding<Int>)->some View {
        ColorPicker(label,selection:Binding(get:{Color(rgb:rgb.wrappedValue)},set:{rgb.wrappedValue=$0.rgb}),supportsOpacity:false)
    }
    private var pixels:(Int,Int) {
        (try? recipe.dimensions(recipe.sourceWidth,recipe.sourceHeight)) ?? (0,0)
    }
    private func dimension(_ horizontal:Bool)->Binding<Int> {
        Binding(get:{
            if recipe.sizing=="Exact" && (horizontal || !recipe.locked) {return horizontal ? recipe.width:recipe.height}
            return horizontal ? pixels.0:pixels.1
        },set:{ value in
            let r=recipe.ratio(recipe.sourceWidth,recipe.sourceHeight)
            let v=min(16384,max(1,value))
            let previous=pixels
            recipe.width=horizontal ? v:recipe.locked ? max(1,Int((Double(v)*r).rounded())):previous.0
            recipe.height = !horizontal ? v:recipe.locked ? max(1,Int((Double(v)/r).rounded())):previous.1
            recipe.sizing="Exact"
        })
    }
    private var columns:[GridItem] {Array(repeating:GridItem(.flexible(minimum:0),spacing:15),count:4)}
    private var controls:some View {
        LazyVGrid(columns:columns,alignment:.leading,spacing:14) {
            control("Output format") {
                Picker("Output format",selection:$recipe.format) {
                    Text("PNG (Lossless)").tag("png")
                    Text("JPEG").tag("jpeg")
                    Text("WebP (Lossless)").tag("webp")
                    Text("TIFF").tag("tiff")
                    Text("BMP").tag("bmp")
                    if ImageEngine.canWriteHEIC {Text("HEIC").tag("heic")}
                }.labelsHidden()
            }
            control(lossy ? "Quality (\(Int(recipe.quality))%)":"Quality (Lossless)") {
                Slider(value:$recipe.quality,in:1...100,step:1).disabled(!lossy).accessibilityLabel("Quality")
            }
            control("Width (px)") {TextField("Width",value:dimension(true),format:.number.grouping(.never))}
            control("Height (px)") {TextField("Height",value:dimension(false),format:.number.grouping(.never))}
            select("Effect / Filter",$recipe.effect,ImageRecipe.effects)
            control("Rotate") {
                Picker("Rotate",selection:$recipe.rotation){ForEach([0,90,180,270],id:\.self){Text("\($0)°").tag($0)}}.labelsHidden()
            }
            slider("Strength / Tolerance",$recipe.strength,0...100).disabled(recipe.effect=="None")
            control("Overlay / Watermark text"){TextField("Optional caption or stamp",text:$recipe.caption)}
            Toggle("Lock aspect ratio",isOn:$recipe.locked).onChange(of:recipe.locked){ locked in
                if !locked && recipe.sizing=="Exact" {
                    recipe.height=max(1,Int((Double(recipe.width)/recipe.ratio(recipe.sourceWidth,recipe.sourceHeight)).rounded()))
                }
            }
            select("Crop aspect",$recipe.crop,ImageRecipe.crops)
            select("Resize",$recipe.sizing,["Original","Max size","Percent","Exact","Match width","Match height"])
                .onChange(of:recipe.sizing) { value in
                    if value=="Match height" && recipe.height==0 {recipe.height=1080}
                    if ["Max size","Match width"].contains(value) && recipe.width==0 {recipe.width=1920}
                    if value=="Exact" && recipe.width==0 {recipe.width=recipe.sourceWidth;recipe.height=recipe.sourceHeight}
                }
            if recipe.sizing=="Percent" {slider("Scale %",$recipe.percent,1...400)}
            else if recipe.sizing=="Match height" {control("Height for all (px)"){TextField("Pixels",value:$recipe.height,format:.number.grouping(.never))}}
            else if recipe.sizing=="Match width" {control("Width for all (px)"){TextField("Pixels",value:$recipe.width,format:.number.grouping(.never))}}
            else if recipe.sizing=="Max size" {
                control("Longest side (px)"){TextField("Pixels",value:$recipe.width,format:.number.grouping(.never))}
            } else {control("Filename suffix"){TextField("-edited",text:$recipe.suffix)}}
        }.controlSize(.large)
    }
    private var details:some View {
        DisclosureGroup("Adjustments, layers, annotations, frames and text",isExpanded:$advanced) {
            PhotoAdjustments(recipe:$recipe,preview:current ? preview?.url:nil)
            Divider()
            LazyVGrid(columns:columns,spacing:12) {
                control("Brightness"){Slider(value:$recipe.brightness,in:-1...1)}
                control("Contrast"){Slider(value:$recipe.contrast,in:0...3)}
                control("Saturation"){Slider(value:$recipe.saturation,in:0...3)}
                color("Background",$recipe.background)
                slider("Corners %",$recipe.radius,0...50)
                slider("Border %",$recipe.border,0...15)
                slider("Padding %",$recipe.padding,0...25)
                slider("Shadow %",$recipe.shadow,0...20)
                color("Border color",$recipe.stroke)
                Toggle("Transparent",isOn:$recipe.transparent).disabled(lossy || recipe.format=="bmp")
                color("Text color",$recipe.ink)
                slider("Text size %",$recipe.textSize,1...20)
                select("Text position",$recipe.position,["Top","Center","Bottom"])
                Toggle("Outline",isOn:$recipe.outline)
                Toggle("Uppercase",isOn:$recipe.uppercase)
                if ["Percent","Max size"].contains(recipe.sizing) {control("Filename suffix"){TextField("-edited",text:$recipe.suffix)}}
            }.padding(.vertical,10)
        }.padding(10).panel()
    }
    private func size(_ bytes:Int)->String {ByteCountFormatter.string(fromByteCount:Int64(bytes),countStyle:.file)}
    private var delta:String {
        guard current,originalSize>0 else {return "—"}
        let percent=Int((100*Double(outputSize-originalSize)/Double(originalSize)).rounded())
        return percent==0 ? "Same size (~0%)":"\(abs(percent))% "+(percent<0 ? "smaller":"larger")
    }
    private var stats:some View {
        HStack(spacing:12) {
            metric("Original","\(size(originalSize))  (\(recipe.sourceWidth)×\(recipe.sourceHeight))")
            metric("Output",current ? "\(size(outputSize))  (\(outputPixels))":"—")
            metric("Size change",delta)
            metric("EXIF / GPS","Stripped on export")
        }
    }
    private var actions:some View {
        ScrollView(.horizontal,showsIndicators:false) {
        HStack(spacing:10) {
            Button {
                var config=params;config.zipImages=zipImages && files.count>1
                if individual,let source {
                    config.imageRecipe=shared ?? recipe
                    config.photoOverrides=overrides
                    config.photoOverrides[source]=recipe
                }
                model.selected=files; model.run(action,parameters:config)
            } label: {
                Text(files.count>1 ? "Export \(files.count) images":"Export image").bold().padding(.horizontal,15).frame(height:36).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .background(current && !model.running ? MiracleTheme.selected : .tile,in:RoundedRectangle(cornerRadius:9))
                .disabled(!current || model.running)
            Button("Flip horizontal"){recipe.flipX.toggle()}
            Button("Flip vertical"){recipe.flipY.toggle()}
            Button("Load another image",action:choose)
            Spacer()
            Button("Undo"){if let last=undoStack.popLast(){restoring=true;redoStack.append(recipe);recipe=last}}.disabled(undoStack.isEmpty).keyboardShortcut("z")
            Button("Redo"){if let last=redoStack.popLast(){restoring=true;undoStack.append(recipe);recipe=last}}.disabled(redoStack.isEmpty).keyboardShortcut("z",modifiers:[.command,.shift])
            Button("Reset"){reset()}

        }.buttonStyle(.bordered).controlSize(.large)
        }
    }
    private func reset() {
        let w=recipe.sourceWidth,h=recipe.sourceHeight
        recipe=ImageRecipe(id:tool.id);recipe.sourceWidth=w;recipe.sourceHeight=h
    }
    var body:some View {
        ScrollView {
            VStack(spacing:14) {
                if let source {
                    if files.count>1 {
                        HStack {
                            Button("Previous"){move(to:index-1)}.disabled(index==0)
                            Text("\(index+1) of \(files.count)  ·  "+source.lastPathComponent)
                            Button("Next"){move(to:index+1)}.disabled(index+1>=files.count)
                            Toggle("ZIP output",isOn:$zipImages);Spacer()
                            if individual {
                                Button("Apply current to all"){individual=false;shared=nil;overrides=[:]}
                            } else {
                                Button("Edit individually"){shared=recipe;individual=true}
                            }
                        }
                    }
                    HStack(spacing:14) {
                        FilePreviewPane(title:"Original",url:source)
                        if let preview,current {FilePreviewPane(title:"Preview",url:preview.url)}
                        else {
                            VStack {if error.isEmpty {ProgressView()} else {Text(error).padding()}}
                                .frame(maxWidth:.infinity,maxHeight:.infinity).panel()
                        }
                    }.frame(height:192)
                } else {
                    VStack(spacing:10) {
                        Image(systemName:"photo.on.rectangle.angled").font(.largeTitle)
                        Text("Drop images here to compare the original and output").font(.headline)
                        Button("Choose images…",action:choose).buttonStyle(.borderedProminent).controlSize(.large)
                    }.frame(maxWidth:.infinity,minHeight:150).panel(14,.tile)
                }
                presetBar
                controls
                stats
                actions
                if [9,44].contains(tool.id),!files.isEmpty {
                    Button("Combine original images into PDF") {
                        model.selected=files
                        model.run(FileTools.action(tool,format:"pdf"))
                    }.buttonStyle(.bordered).disabled(model.running)
                }
                details
            }.padding(3)
        }.onAppear {advanced=[1,2,3,59,74,87].contains(tool.id)}
        .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(targeted ? MiracleTheme.selected:.clear,lineWidth:2).allowsHitTesting(false))
        .onDrop(of:[.fileURL],isTargeted:$targeted){ providers in receiveFiles(providers){index=0;files=$0};return true }
        .onChange(of:files){_ in index=0;undoStack=[];redoStack=[];individual=false;shared=nil;overrides=[:]}
        .onChange(of:recipe){ [recipe] next in
            if restoring {restoring=false;return}
            guard recipe.sourceWidth==next.sourceWidth,recipe.sourceHeight==next.sourceHeight else {undoStack=[];redoStack=[];return}
            undoStack.append(recipe)
            if undoStack.count>100 {undoStack.removeFirst()}
            redoStack=[]
        }
        .task(id:request) {await update(request)}
    }
    private func update(_ key:Request) async {
        preview=nil;error=""
        guard let url=key.source else {recipe.sourceWidth=0;recipe.sourceHeight=0;originalSize=0;return}
        do {
            let meta=try await Task.detached {try Self.metadata(url)}.value
            try Task.checkCancellation()
            originalSize=meta.0
            if recipe.sourceWidth != meta.1 || recipe.sourceHeight != meta.2 {
                recipe.sourceWidth=meta.1;recipe.sourceHeight=meta.2;return
            }
            try await Task.sleep(for:.milliseconds(260))
            let result=try await PreviewOutput.render(action,inputs:[url],parameters:params)
            let output=try await Task.detached {try Self.metadata(result.url)}.value
            try Task.checkCancellation()
            guard request==key else {return}
            outputSize=output.0;outputPixels="\(output.1)×\(output.2)"
            preview=result;rendered=key
        } catch {if !Task.isCancelled {self.error=error.localizedDescription}}
    }
    nonisolated static func metadata(_ url:URL)throws->(Int,Int,Int) {
        let bytes=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
        if let src=CGImageSourceCreateWithURL(url as CFURL,nil),
           let props=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
           let w=props[kCGImagePropertyPixelWidth] as? Int,let h=props[kCGImagePropertyPixelHeight] as? Int {
            return (props[kCGImagePropertyOrientation] as? Int ?? 1)>4 ? (bytes,h,w):(bytes,w,h)
        }
        let image=try ImageEngine.load(url)
        return (bytes,image.width,image.height)
    }
}
