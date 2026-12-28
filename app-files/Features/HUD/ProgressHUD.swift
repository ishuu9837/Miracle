import SwiftUI
import AppKit

struct ProgressHUD: View {
    @ObservedObject var model: AppModel
    private func openOutput() {
        guard let output = model.outputs.first else { return }
        NSWorkspace.shared.open(output)
        model.dismissHUD?()
    }
    private func revealOutputs() {
        NSWorkspace.shared.activateFileViewerSelecting(model.outputs)
        model.dismissHUD?()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.spacing) {
            HStack(spacing: 12) {
                Image(systemName: model.running ? "arrow.triangle.2.circlepath" : model.failed ? "exclamationmark.triangle" : "checkmark.circle.fill")
                    .font(.title2).foregroundStyle(model.failed ? .red : model.running ? MiracleTheme.selected : MiracleTheme.text)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.message).font(.headline)
                    if model.failed && model.detail.contains("\n") {
                        ScrollView {
                            Text(model.detail).font(.caption).textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }.frame(height: 96)
                    } else {
                        Text(model.detail).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                    }
                }
                Spacer()
                if model.running { Button("Cancel", action: model.cancel).keyboardShortcut(.cancelAction) }
                else { Button("Done") { model.dismissHUD?() }.keyboardShortcut(.cancelAction) }
            }
            if model.running {
                if model.progress.isFinite { ProgressView(value: model.progress).accessibilityLabel("Job progress") }
                else { ProgressView().controlSize(.small).accessibilityLabel("Converting file") }
            }
            if !model.outputs.isEmpty {
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:6) {
                        ForEach(model.outputs,id:\.self) { OutputRow(url:$0) }
                    }
                }.frame(height:model.outputs.count==1 ? 42:92)
                HStack {
                    if let file=model.outputs.first {Image(nsImage:NSWorkspace.shared.icon(forFile:file.path)).resizable().frame(width:26,height:26)}
                    Text(model.sizeSummary).font(.caption.monospacedDigit()).lineLimit(1)
                    Spacer()
                    Button("Reveal in Finder", action: revealOutputs)
                    Button("Open", action: openOutput)
                }
            }
            if model.failed { Button("Retry", action: model.retry) }
        }.padding(DesignTokens.spacing).frame(width: 420).accessibilityElement(children: .contain)
    }
}

import AVFoundation
import ImageIO
import PDFKit

enum OutputInspection {
    static func describe(_ url:URL) async ->String {
        guard let values=try? url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey]) else {return "Output missing or unreadable. Check Finder and folder permissions."}
        guard values.isRegularFile==true else {return "Output folder"}
        let size=ByteCountFormatter.string(fromByteCount:Int64(values.fileSize ?? 0),countStyle:.file)
        let ext=url.pathExtension.lowercased()
        if ext=="pdf" {
            guard let doc=PDFDocument(url:url),!doc.isLocked,doc.pageCount>0 else {return size+" · PDF unreadable or locked"}
            let pages=doc.pageCount
            let sample=min(pages,20)
            let text=(0..<sample).contains { (doc.page(at:$0)?.numberOfCharacters ?? 0)>0 }
            return size+" · \(pages) pages · "+(text ? "Selectable text detected":"No text detected in first \(sample) pages")
        }
        if ["wav","mp3","m4a","mp4","mov","m4v","aiff","flac","webm","mkv","avi","ogg","opus","wma","wmv"].contains(ext) {
            let asset=AVURLAsset(url:url)
            guard let duration=try? await asset.load(.duration),duration.seconds.isFinite else {return size+" · Duration unavailable"}
            return size+" · "+duration.seconds.formatted(.number.precision(.fractionLength(2)))+" seconds"
        }
        if let source=CGImageSourceCreateWithURL(url as CFURL,nil),
           let info=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
           let w=info[kCGImagePropertyPixelWidth] as? Int,let h=info[kCGImagePropertyPixelHeight] as? Int {
            return size+" · \(w) × \(h) px"
        }
        return size
    }
}

private struct OutputRow:View {
    let url:URL
    @State private var metadata=""
    var body:some View {
        VStack(alignment:.leading,spacing:3) {
            Text(url.path).lineLimit(1).truncationMode(.middle).help(url.path).textSelection(.enabled)
            Text(metadata).foregroundStyle(.secondary)
        }.font(.caption).task(id:url) {
            metadata=await OutputInspection.describe(url)
        }
    }
}
