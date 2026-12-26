import SwiftUI
import Quartz

/// Keep rendered results private and remove the entire staging directory on release.
final class PreviewOutput:Sendable {
    let root:URL
    let url:URL
    private init(root:URL,url:URL) {self.root=root;self.url=url}
    deinit {try? FileManager.default.removeItem(at:root)}
    static func render(_ action:FileOption,inputs:[URL],parameters:JobParameters) async throws -> PreviewOutput {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("Miracle-Preview-"+UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        do {
            var params = parameters
            params.outputFolder = root
            let queue = JobQueue(journalRoot:root.appendingPathComponent("journal"))
            let outputs = try await queue.run(option:action,inputs:inputs,parameters:params){_ in}
            try Task.checkCancellation()
            guard let first = outputs.first else {throw AppError.engine("No output to preview.")}
            return PreviewOutput(root:root,url:first)
        } catch {
            try? FileManager.default.removeItem(at:root)
            throw error
        }
    }
}

private struct InlineFile: NSViewRepresentable {
    let url:URL
    func makeNSView(context:Context)->QLPreviewView {
        let view = QLPreviewView(frame:.zero,style:.normal)!
        view.autostarts = false
        view.previewItem = url as NSURL
        return view
    }
    func updateNSView(_ view:QLPreviewView,context:Context) {
        if (view.previewItem as? NSURL) != url as NSURL {view.previewItem=url as NSURL}
    }
    static func dismantleNSView(_ view:QLPreviewView,coordinator:()) {view.previewItem=nil;view.close()}
}

struct FilePreviewPane:View {
    let title:String
    let url:URL
    @State private var expanded = false
    @State private var info = ""
    @State private var thumbnail:CGImage?
    @State private var unavailable=false
    @ViewBuilder private var display:some View {
        if let thumbnail {
            Image(decorative:thumbnail,scale:1).resizable().scaledToFit()
        } else if ContextActionEngine.context(url)=="image" {
            if unavailable {Text("No image preview available").foregroundStyle(.secondary)} else {ProgressView()}
        } else { InlineFile(url:url).id(url) }
    }
    var body:some View {
        VStack(spacing:8) {
            HStack {
                Text(title).bold()
                Text(info).font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Button {expanded = true} label:{Image(systemName:"arrow.up.left.and.arrow.down.right").padding(5)}.help("Enlarge preview")
            }
            display.frame(minWidth:0,maxWidth:.infinity,minHeight:80,maxHeight:.infinity)
                .clipShape(RoundedRectangle(cornerRadius:8))
        }.padding(12).panel()
        .sheet(isPresented:$expanded) {
            VStack {
                HStack {Text(url.lastPathComponent).lineLimit(1); Spacer();Button("Done"){expanded=false}.keyboardShortcut(.cancelAction)}
                display.frame(maxWidth:.infinity,maxHeight:.infinity)
            }.padding().frame(width:760,height:500).background(MiracleTheme.glass)
        }
        .task(id:url) {
            thumbnail=nil;unavailable=false
            if ContextActionEngine.context(url)=="image" {
                thumbnail=await Task.detached { [url] in try? ImageEngine.load(url,maxDimension:1600) }.value
                unavailable=thumbnail==nil
            }
            info = await Task.detached { [url] in
                guard let bytes = try? url.resourceValues(forKeys:[.fileSizeKey]).fileSize else {return ""}
                var text = ByteCountFormatter.string(fromByteCount:Int64(bytes),countStyle:.file)
                if let src = CGImageSourceCreateWithURL(url as CFURL,nil),
                   let props = CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
                   let width = props[kCGImagePropertyPixelWidth] as? Int,let height = props[kCGImagePropertyPixelHeight] as? Int {
                    text += "  ·  \(width) × \(height)"
                }
                return text
            }.value
        }
    }
}
