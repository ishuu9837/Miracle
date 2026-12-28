import XCTest
import SwiftUI
import PDFKit
import AVFoundation
import ImageIO
@testable import Miracle

@MainActor final class RemainingTests:XCTestCase {
    func testLiveCapture() async throws {
        guard let ids=ProcessInfo.processInfo.environment["MIRACLE_LIVE_CAPTURE_IDS"] else {throw XCTSkip("Requires explicit local recording consent")}
        _=NSApplication.shared
        for id in ids.split(separator:",").compactMap({Int($0)}) {
            do {try await capture(id)} catch {XCTFail("Capture \(id) failed: \(error)")}
        }
    }
    private func capture(_ id:Int) async throws {
        let c=CaptureController()
        let ext=try XCTUnwrap([98:"jpg",543:"mov",551:"m4a",553:"mov",640:"gif"][id])
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+"."+ext)
        defer {c.shutdown();try? FileManager.default.removeItem(at:file)}
        if id==98 || id==553 {
            await c.preview()
            XCTAssertTrue(c.cameraSession?.isRunning==true)
        }
        c.start(id,mic:false,destination:file)
        for _ in 0..<600 where c.busy && !c.active {try await Task.sleep(for:.milliseconds(100))}
        if c.active {
            try await Task.sleep(for:.seconds(2))
            c.stop()
        }
        for _ in 0..<300 where c.busy {try await Task.sleep(for:.milliseconds(100))}
        guard !c.busy,FileManager.default.fileExists(atPath:file.path) else {throw AppError.input(c.message)}
        if id==98 || id==640 {
            let source=try XCTUnwrap(CGImageSourceCreateWithURL(file as CFURL,nil))
            let count=CGImageSourceGetCount(source)
            guard count >= (id==640 ? 2:1),CGImageSourceCreateImageAtIndex(source,count-1,nil) != nil else {throw AppError.input("Frame decode failed")}
            print("LIVE",id,ext,count,"frames")
        } else {
            let asset=AVURLAsset(url:file)
            let duration=try await asset.load(.duration).seconds
            let tracks=try await asset.loadTracks(withMediaType:id==551 ? .audio:.video)
            guard duration>0.15,let track=tracks.first else {throw AppError.input("No recording")}
            let reader=try AVAssetReader(asset:asset)
            let settings:[String:Any] = id==551 ? [AVFormatIDKey:kAudioFormatLinearPCM] : [kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA]
            let output=AVAssetReaderTrackOutput(track:track,outputSettings:settings)
            reader.add(output)
            guard reader.startReading(),output.copyNextSampleBuffer() != nil else {throw AppError.input("Media decode failed")}
            reader.cancelReading()
            print("LIVE",id,ext,duration,"seconds decoded")
        }
        if id==98 || id==553 {
            XCTAssertTrue(c.cameraSession?.isRunning==true)
            XCTAssertTrue(c.cameraSession?.outputs.isEmpty==true)
        }
        try FileManager.default.removeItem(at:file)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }
}

#if DEBUG
extension RemainingTests {
    private func mount<V:View>(_ view:V) async throws -> NSWindow {
        _=NSApplication.shared
        let window=NSWindow(contentRect:NSRect(x:-12000,y:0,width:920,height:540),styleMask:[.titled],backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        window.title="Miracle"
        window.contentView=NSHostingView(rootView:view)
        window.orderBack(nil)
        window.contentView?.layoutSubtreeIfNeeded()
        try await Task.sleep(for:.milliseconds(120))
        return window
    }
    func testTimersAndKeyboard() async throws {
        for id in [405,426,432,455,253] {
            var mounted:LiveDesk?
            let w=try await mount(LiveDesk(id:id,onMounted:{mounted=$0}))
            defer {w.contentView=nil;w.close();mounted=nil}
            let desk=try XCTUnwrap(mounted)
            if id==253 {
                let key=try XCTUnwrap(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:w.windowNumber,context:nil,characters:"a",charactersIgnoringModifiers:"a",isARepeat:false,keyCode:0))
                NSApp.sendEvent(key)
                XCTAssertTrue(desk.testReadout.2.isEmpty)
                desk.focusInspector()
                NSApp.sendEvent(key)
                XCTAssertEqual(desk.testReadout.2,"Key code 0 · a")
            } else {
                desk.setTestInput(id==405 ? ISO8601DateFormatter().string(from:Date().addingTimeInterval(30)):"60")
                try await Task.sleep(for:.milliseconds(80))
                desk.start()
                try await Task.sleep(for:.milliseconds(170))
                let first=desk.testReadout
                try await Task.sleep(for:.milliseconds(id==426 ? 1080:400))
                let second=desk.testReadout
                XCTAssertTrue(first.1 && second.1)
                if id==455 || id==426 {XCTAssertGreaterThan(second.0,first.0)}
                else {XCTAssertLessThan(second.0,first.0)}
                desk.stop()
                try await Task.sleep(for:.milliseconds(300))
                XCTAssertEqual(second.0,desk.testReadout.0)
                desk.start()
                try await Task.sleep(for:.milliseconds(90))
                XCTAssertTrue(desk.testReadout.1)
                desk.reset()
                XCTAssertEqual(desk.testReadout.0,0)
                XCTAssertFalse(desk.testReadout.1)
            }
            print("DESK",id)
        }
    }
    private func snapshot(_ window:NSWindow)throws->NSBitmapImageRep {
        let view=try XCTUnwrap(window.contentView)
        view.layoutSubtreeIfNeeded()
        let image=try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
        view.cacheDisplay(in:view.bounds,to:image)
        return image
    }
    func testCreativeWorkflows() async throws {
        for id in [42,58,134,145,212,333,336,378] {
            let tool=try XCTUnwrap(ToolEntry.all.first{$0.id==id})
            var mounted:CreativeDesk?
            let w=try await mount(CreativeDesk(tool:tool,onMounted:{mounted=$0}))
            defer {w.contentView=nil;w.close();mounted=nil}
            let desk=try XCTUnwrap(mounted)
            func tile(_ color:NSColor)->NSImage {
                NSImage(size:NSSize(width:120,height:90),flipped:false){rect in color.setFill();rect.fill();return true}
            }
            func findPDF(_ view:NSView)->PDFView? {
                if let pdf=view as? PDFView {return pdf}
                for child in view.subviews {if let pdf=findPDF(child){return pdf}}
                return nil
            }
            if id==42 || id==58 {
                desk.setPictures(tile(.red),second:id==42 ? tile(.blue):nil)
                try await Task.sleep(for:.milliseconds(150))
                let bitmap=try snapshot(w)
                let red=try XCTUnwrap(bitmap.colorAt(x:bitmap.pixelsWide/(id==42 ? 4:2),y:bitmap.pixelsHigh/2)?.usingColorSpace(.sRGB))
                XCTAssertGreaterThan(red.redComponent,0.85)
                XCTAssertLessThan(red.blueComponent,0.2)
                if id==42 {
                    let blue=try XCTUnwrap(bitmap.colorAt(x:3*bitmap.pixelsWide/4,y:bitmap.pixelsHigh/2)?.usingColorSpace(.sRGB))
                    XCTAssertGreaterThan(blue.blueComponent,0.85)
                    XCTAssertLessThan(blue.redComponent,0.2)
                }
            } else if id==134 || id==145 {
                let doc=PDFDocument()
                for color in [NSColor.red,.blue] {doc.insert(try XCTUnwrap(PDFPage(image:tile(color))),at:doc.pageCount)}
                desk.setPDF(doc)
                try await Task.sleep(for:.milliseconds(150))
                let pdf=try XCTUnwrap(findPDF(try XCTUnwrap(w.contentView)))
                XCTAssertEqual(pdf.document?.pageCount,2)
                XCTAssertEqual(pdf.displayMode,id==134 ? .singlePage:.singlePageContinuous)
                pdf.goToLastPage(nil)
                XCTAssertTrue(pdf.currentPage===doc.page(at:1))
                pdf.goToFirstPage(nil)
                XCTAssertTrue(pdf.currentPage===doc.page(at:0))
            } else if id==333 || id==336 {
                let sample="# Example\n**Miracle**"
                let before=try snapshot(w).tiffRepresentation
                desk.setSource(sample)
                try await Task.sleep(for:.milliseconds(150))
                XCTAssertTrue(before != (try snapshot(w)).tiffRepresentation)
                XCTAssertEqual(String(CreativeDesk.markdown("**Miracle**").characters),"Miracle")
                if id==333 {
                    let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".md")
                    defer {try? FileManager.default.removeItem(at:file)}
                    try desk.saveMarkdown(file)
                    XCTAssertEqual(try String(contentsOf:file,encoding:.utf8),sample)
                }
            } else {
                if id==378 {desk.setSource(#"<svg xmlns="http://www.w3.org/2000/svg" width="96" height="64"><rect width="96" height="64" fill="red"/></svg>"#)}
                else {desk.setColor(.red)}
                try await Task.sleep(for:.milliseconds(100))
                desk.render()
                let rendered=try XCTUnwrap(desk.renderedImage)
                XCTAssertNotNil(rendered.tiffRepresentation)
                if id==378 {XCTAssertEqual(rendered.size.width/rendered.size.height,1.5,accuracy:0.01)}
                else {
                    desk.setColor(.green)
                    try await Task.sleep(for:.milliseconds(100))
                    desk.render()
                    XCTAssertTrue(rendered.tiffRepresentation != desk.renderedImage?.tiffRepresentation)
                }
            }
            print("DESK",id)
        }
    }
}
#endif

#if DEBUG
extension RemainingTests {
    func testCameraPreview() async throws {
        guard ProcessInfo.processInfo.environment["MIRACLE_TEST_PREVIEW"]=="1" else {throw XCTSkip("Opt in to local camera preview")}
        func layer(_ v:NSView)->AVCaptureVideoPreviewLayer? {
            if let l=v.layer as? AVCaptureVideoPreviewLayer {return l}
            for child in v.subviews {if let l=layer(child) {return l}}
            return nil
        }
        for id in [98,553] {
            var desk:CaptureDesk?
            let window=try await mount(CaptureDesk(id:id,onMounted:{desk=$0}))
            defer {desk?.expandedWindow?.close();window.close();desk?.previewController.shutdown();desk=nil}
            let current=try XCTUnwrap(desk)
            for _ in 0..<100 where current.previewController.cameraSession==nil {try await Task.sleep(for:.milliseconds(100))}
            let session=try XCTUnwrap(current.previewController.cameraSession)
            try await Task.sleep(for:.milliseconds(350))
            XCTAssertTrue(layer(try XCTUnwrap(window.contentView))?.session===session)
            current.expand()
            try await Task.sleep(for:.milliseconds(600))
            let full=try XCTUnwrap(current.expandedWindow)
            let feed=try XCTUnwrap(layer(try XCTUnwrap(full.contentView)))
            XCTAssertTrue(feed.session===session)
            XCTAssertTrue(feed.connection?.isActive == true)
            XCTAssertEqual(full.frame.size,full.screen?.frame.size)
            XCTAssertEqual(feed.bounds.size,full.frame.size)
            XCTAssertFalse(current.previewController.busy)
            full.cancelOperation(nil)
            try await Task.sleep(for:.milliseconds(200))
            XCTAssertNil(current.expandedWindow)
            XCTAssertTrue(session.isRunning)
            window.contentView=nil
            try await Task.sleep(for:.milliseconds(350))
            XCTAssertFalse(session.isRunning)
        }
    }
}
#endif

extension RemainingTests {
    func testDucking() async throws {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:folder)}
        func fixture(_ name:String,_ hz:Double,_ channels:AVAudioChannelCount)throws->URL {
            let url=folder.appendingPathComponent(name+".wav")
            let format=try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate:hz,channels:channels))
            let file=try AVAudioFile(forWriting:url,settings:format.settings)
            let buf=try XCTUnwrap(AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(hz*2)))
            buf.frameLength=buf.frameCapacity
            for ch in 0..<Int(channels) {
                for i in 0..<Int(buf.frameLength) {
                    let t=Double(i)/hz
                    buf.floatChannelData![ch][i]=channels==1 ? (t>0.4 && t<0.9 ? Float(sin(440*2*Double.pi*t))*0.08:0) : (ch==0 ? 0.4:0.2)
                }
            }
            try file.write(from:buf)
            return url
        }
        let bed=try fixture("music",48000,2),voice=try fixture("voice",44100,1)
        XCTAssertNotNil(AudioDucking.issue([bed]))
        XCTAssertNotNil(AudioDucking.issue([bed,bed]))
        XCTAssertNil(AudioDucking.issue([bed,voice]))
        let output=try await AudioDucking.mix([bed,voice],folder.appendingPathComponent("mixed"))
        let audio=try AVAudioFile(forReading:output)
        XCTAssertEqual(audio.processingFormat.channelCount,2)
        let buffer=try XCTUnwrap(AVAudioPCMBuffer(pcmFormat:audio.processingFormat,frameCapacity:96000))
        try audio.read(into:buffer)
        guard buffer.frameLength==96000 else {return XCTFail("Unexpected length")}
        let x=try XCTUnwrap(buffer.floatChannelData)
        XCTAssertEqual(x[0][1000],0.4,accuracy:0.01)
        XCTAssertEqual(x[1][1000],0.2,accuracy:0.01)
        XCTAssertLessThan(x[0][30000],0.18)
        XCTAssertGreaterThan(x[0][90000],0.38)
        if let path=ProcessInfo.processInfo.environment["MIRACLE_DUCK_VIDEO"] {
            let url=URL(fileURLWithPath:path)
            let action=FileTools.action(try XCTUnwrap(ToolEntry.all.first{$0.id==642}),format:"")
            let outputs=try await JobQueue(journalRoot:folder.appendingPathComponent("journal")).run(option:action,inputs:[url,voice],parameters:JobParameters(outputFolder:folder)){_ in}
            let movie=AVURLAsset(url:try XCTUnwrap(outputs.first))
            let videos=try await movie.loadTracks(withMediaType:.video)
            let sounds=try await movie.loadTracks(withMediaType:.audio)
            let duration=try await movie.load(.duration)
            let original=try await AVURLAsset(url:url).load(.duration)
            XCTAssertEqual(duration.seconds,original.seconds,accuracy:0.1)
            XCTAssertEqual(videos.count,1)
            XCTAssertEqual(sounds.count,1)
            print("DUCK MOVIE",duration.seconds)
        }
    }
}
