import XCTest
import PDFKit
@testable import Miracle

final class ContextActionEngineTests: XCTestCase {
    func ids(_ names: String...) -> [String] {
        ContextActionEngine.options(names.map { URL(fileURLWithPath:"/tmp/"+$0) }).map(\.id)
    }
    func testMatrix() {
        XCTAssertEqual(ContextActionEngine.matrix.contexts.count,7)
        XCTAssertTrue(ids().isEmpty)
        var images = ["img_convert","img_compress","img_resize","img_remove_exif","img_remove_bg","img_to_pdf","img_rounded"]
        if #unavailable(macOS 14) {images.removeAll { $0 == "img_remove_bg" }}
        XCTAssertEqual(ids("x.gif","x.JPEG","x.PNG"),images)
        XCTAssertFalse(ids("x.swift").contains("data_minify"))
        XCTAssertFalse(ids("x.pdf").contains("pdf_merge"))
        XCTAssertEqual(ids("one.pdf","two.PDF").first,"pdf_merge")
        XCTAssertEqual(ids("a.png","b.json"),["gen_zip","gen_rename","gen_encrypt","gen_hash","gen_inspect"])
        XCTAssertEqual(ids("unknown.xyz").first,"gen_zip")
        XCTAssertEqual(ids("a.m4v","b.webm").first,"vid_compress")
        XCTAssertEqual(ids("x.aac").first,"aud_convert")
        XCTAssertEqual(ids("x.swift","y.py").first,"data_format")
        XCTAssertEqual(ids("x.rar","x.7z").first,"arc_extract")
        XCTAssertTrue(ids("file.tif").contains("img_resize"))
    }
    func testNativeChoices() {
        let options = ContextActionEngine.options([URL(fileURLWithPath:"/tmp/photo.png")])
        let choices = options.first?.children.map(\.title) ?? []
        XCTAssertTrue(choices.contains("JPG"))
        XCTAssertFalse(choices.contains("PNG"))
        XCTAssertTrue(choices.contains("WebP"))
    }
    func testContextToolsAndCleanup() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? fm.removeItem(at:root) }
        let input = root.appendingPathComponent("abc.txt")
        try Data("abc".utf8).write(to:input)
        let queue = JobQueue(journalRoot:root.appendingPathComponent("journals"))
        func run(_ id:String,_ files:[URL]) async throws -> URL {
            let option = try XCTUnwrap(ContextActionEngine.options(files).first { $0.id == id })
            let outputs = try await queue.run(option:option,inputs:files,parameters:JobParameters(secret:"test passphrase 21")) { _ in }
            return try XCTUnwrap(outputs.first)
        }
        let hash = try await run("data_hash",[input])
        XCTAssertTrue(try String(contentsOf:hash,encoding:.utf8).hasPrefix("ba7816bf8f01cfea414140de5dae2223"))
        let sealed = try await run("data_encrypt",[input])
        let opened = try await run("decrypt",[sealed])
        XCTAssertEqual(try Data(contentsOf:opened),Data("abc".utf8))
        let pdf = root.appendingPathComponent("source.pdf")
        try DocumentEngine.render("Sample",to:pdf)
        let merged = try await run("pdf_merge",[pdf,pdf])
        XCTAssertEqual(PDFDocument(url:merged)?.pageCount,2)
        let zip = try await run("gen_zip",[input,pdf])
        let folder = try await run("arc_extract",[zip])
        XCTAssertEqual(try fm.contentsOfDirectory(atPath:folder.path).count,2)
        XCTAssertEqual(try Data(contentsOf:input),Data("abc".utf8))
    }
}
final class NotchGeometryProviderTests: XCTestCase {
    func testAsymmetricExternalFrame() {
        let frame = CGRect(x:-1728,y:90,width:1728,height:1117)
        let geometry = NotchGeometryProvider(frame:frame,inset:38,left:CGRect(x:-1728,y:1169,width:740,height:38),right:CGRect(x:-780,y:1169,width:780,height:38))
        XCTAssertTrue(geometry.hardware)
        XCTAssertEqual(geometry.rect,CGRect(x:-988,y:1169,width:208,height:38))
        XCTAssertTrue(geometry.near(CGPoint(x:-870,y:1140)))
        XCTAssertFalse(geometry.near(.zero))
    }
    func testMissingOrInvalidHardware() {
        let frame = CGRect(x:20,y:-900,width:1440,height:900)
        for inset in [0.0,32] {
            let g = NotchGeometryProvider(frame:frame,inset:inset,left:nil,right:nil)
            XCTAssertFalse(g.hardware)
            XCTAssertEqual(g.rect.midX,frame.midX)
            XCTAssertEqual(g.rect.maxY,frame.maxY-4)
        }
        XCTAssertFalse(NotchGeometryProvider(frame:frame,inset:30,left:frame,right:frame).hardware)
    }
    func testTopAttachmentAcrossScales() {
        let screen = CGRect(x:-1512,y:100,width:1512,height:982)
        let g = NotchGeometryProvider(frame:screen,inset:32,left:CGRect(x:-1512,y:1050,width:676,height:32),right:CGRect(x:-676,y:1050,width:676,height:32))
        for scale in [0.75,1.0,1.25] {
            let f = g.expandedFrame(content:CGSize(width:400*scale,height:260*scale),shadow:30)
            XCTAssertEqual(f.maxY,screen.maxY)
            XCTAssertEqual(f.midX,g.rect.midX)
            XCTAssertEqual(f.minY+30+260*scale,g.rect.minY)
        }
        let pill = NotchGeometryProvider(frame:screen,inset:0,left:nil,right:nil)
        XCTAssertEqual(pill.expandedFrame(content:CGSize(width:400,height:260),shadow:30).maxY-30,pill.rect.minY-4)
    }
    func testStudioSectors() {
        for count in 4...8 {
            for i in 0..<count {
                let a = Double(i)*2 * .pi/Double(count)
                let p = CGPoint(x:188+110*sin(a),y:188-110*cos(a))
                XCTAssertEqual(WheelHitTesting.index(at:p,count:count,size:376,hub:62),i)
            }
            XCTAssertNil(WheelHitTesting.index(at:CGPoint(x:188,y:132),count:count,size:376,hub:62))
        }
    }
    @MainActor func testStudioRoundTrip() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let url = root.appendingPathComponent("presets.json")
        let store = PresetStore(file:url)
        var style = PresetStyle()
        XCTAssertEqual(style.highlight,0x4864FF)
        style.highlight = 0xABCD11; style.slots = 8
        for preset in InteractionPreset.allCases { store.save(style,for:preset) }
        XCTAssertEqual(PresetStore(file:url).style(.bar),style)
        XCTAssertLessThan(try Data(contentsOf:url).count,50000)
        style.scale = -1
        store.save(style,for:.wheel)
        XCTAssertNotNil(store.error)
        XCTAssertEqual(store.style(.wheel).scale,1)
    }
}

import SwiftUI
final class SurfaceTests: XCTestCase {
    @MainActor func testEveryLayoutFits() throws {
        _ = NSApplication.shared
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model = AppModel(historyLocation:root.appendingPathComponent("history"))
        for preset in InteractionPreset.allCases {
            let view = PresetPanel(model:model,preset:preset,style:PresetStyle(),sample:true,dismiss:{})
            let size = NSHostingView(rootView:view.fixedSize()).fittingSize
            print("LAYOUT",preset.rawValue,size)
            XCTAssertTrue((100...800).contains(size.width))
            XCTAssertTrue((50...600).contains(size.height))
        }
        let window = FloatingHUDPanel()
        var notch = PresetPanel(model:model,preset:.notch,style:PresetStyle(),sample:true,hardware:true,dismiss:{})
        let base = NSHostingView(rootView:notch.fixedSize()).fittingSize
        notch.cameraClearance = 32
        let expanded = NSHostingView(rootView:notch.fixedSize()).fittingSize
        XCTAssertEqual(expanded.height,base.height + 32)
        XCTAssertEqual(expanded.width,base.width)
        window.pinsToDisplayTop = true
        let top = NSRect(x:300,y:640,width:460,height:340)
        XCTAssertEqual(window.constrainFrameRect(top,to:nil),top)
        if let path = ProcessInfo.processInfo.environment["PRESET_IMAGE"] {
            let host = NSHostingView(rootView:notch.fixedSize())
            window.contentView = host
            window.setContentSize(expanded)
            host.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
            host.cacheDisplay(in:host.bounds,to:bitmap)
            let bytes = try XCTUnwrap(bitmap.representation(using:.png,properties:[:]))
            try bytes.write(to:URL(fileURLWithPath:path))
        }
        XCTAssertFalse(window.isOpaque)
        XCTAssertFalse(window.hasShadow)
        XCTAssertFalse(window.styleMask.contains(.titled))
    }
}

extension ContextActionEngineTests {
    func testDocumentProtectionAndRotation() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let input = root.appendingPathComponent("sample.pdf")
        try DocumentEngine.render("Confidential",to:input)
        let params = JobParameters(secret:"local test only 21")
        let locked = try await NativeTools.run("pdf_protect",input:input,all:[input],parameters:params,root:root)
        let doc = try XCTUnwrap(PDFDocument(url:locked))
        XCTAssertTrue(doc.isLocked)
        XCTAssertTrue(doc.unlock(withPassword:params.secret))
        let rotated = try await NativeTools.run("pdf_rotate",input:input,all:[input],parameters:params,root:root)
        XCTAssertEqual(PDFDocument(url:rotated)?.page(at:0)?.rotation,90)
        XCTAssertEqual(PDFDocument(url:input)?.page(at:0)?.rotation,0)
    }
    func testTabularConversion() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let file = root.appendingPathComponent("sample.csv")
        try "city,note\r\nHyderabad,\"one,two\"\r\n".write(to:file,atomically:true,encoding:.utf8)
        let json = try DataTools.run("data_json",input:file,target:root.appendingPathComponent("output"))
        let value = try JSONDecoder().decode([[String:String]].self,from:Data(contentsOf:json))
        XCTAssertEqual(value,[["city":"Hyderabad","note":"one,two"]])
    }
    func testImageExports() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let source = root.appendingPathComponent("sample.svg")
        try #"<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128"><rect width="128" height="128" fill="red"/></svg>"#.write(to:source,atomically:true,encoding:.utf8)
        for id in ["img_rounded","img_remove_exif"] {
            let result = try await NativeTools.run(id,input:source,all:[source],parameters:JobParameters(),root:root)
            XCTAssertEqual(try ImageEngine.load(result).width,128)
        }
        let icon = try await ConversionEngine.run(input:source,category:.image,format:"ico",directory:root)
        XCTAssertEqual(try ImageEngine.load(XCTUnwrap(icon.first)).width,128)
    }
}

extension SurfaceTests {
    @MainActor func testLibrarySurfaces() throws {
        AppDelegate.registerFonts()
        _ = NSApplication.shared
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model = AppModel(historyLocation:root.appendingPathComponent("history"))
        for tab in ["Home","All Tools","Quick Actions","Presets","Favorites","Studios"] {
            let window = FloatingHUDPanel()
            let view = ToolLibrary(model:model,settings:{},history:{},close:{},minimize:{},tab:tab)
            let host = NSHostingView(rootView:view)
            window.contentView = host
            window.setContentSize(NSSize(width:1200,height:732))
            host.layoutSubtreeIfNeeded()
            XCTAssertLessThanOrEqual(host.fittingSize.width,780,tab)
            if let path = ProcessInfo.processInfo.environment["LIBRARY_PREVIEW"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
                host.cacheDisplay(in:host.bounds,to:bitmap)
                let bytes = try XCTUnwrap(bitmap.representation(using:.png,properties:[:]))
                try bytes.write(to:URL(fileURLWithPath:path+tab.replacingOccurrences(of:" ",with:"")+".png"))
            }
        }
    }
}

extension SurfaceTests {
    @MainActor func testNotchModeClicks() throws {
        _ = NSApplication.shared
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let model = AppModel(historyLocation:root.appendingPathComponent("history"))
        model.selected = [root.appendingPathComponent("Invoice.pdf")]
        let panel = FloatingHUDPanel()
        panel.routesPresetKeys = true
        panel.pinsToDisplayTop = true
        let view = PresetPanel(model:model,preset:.notch,style:PresetStyle(),hardware:true,cameraClearance:32,dismiss:{})
        let host = PresetHostingView(rootView:view.fixedSize().frame(width:400,height:292,alignment:.top).padding([.horizontal,.bottom],30))
        host.focusRingType = .none
        host.sizingOptions = []
        panel.contentView = host
        panel.setContentSize(CGSize(width:460,height:322))
        XCTAssertTrue(host.focusRingMaskBounds.isEmpty)
        XCTAssertTrue(host.acceptsFirstMouse(for:nil))
        func controls(_ v:NSView)->[ModeButton] {
            if let button = v as? ModeButton {return [button]}
            return v.subviews.flatMap { controls($0) }
        }
        let original = model.options.map(\.id)
        for mode in [WheelMode.tools,.actions,.convert] {
            host.layoutSubtreeIfNeeded()
            let buttons = controls(host)
            XCTAssertEqual(buttons.count,3)
            let b = try XCTUnwrap(buttons.first { $0.mode == mode })
            XCTAssertTrue(b.acceptsFirstMouse(for:nil))
            XCTAssertEqual(b.focusRingType,.none)
            XCTAssertGreaterThanOrEqual(b.bounds.height,27)
            let center = b.convert(CGPoint(x:b.bounds.midX,y:b.bounds.midY),to:host.superview)
            XCTAssertTrue(host.hitTest(center) === b)
            XCTAssertGreaterThan(center.y,30)
            XCTAssertLessThan(center.y,110)
            b.performClick(nil)
            XCTAssertEqual(model.mode,mode)
            let ids = model.options.map(\.id)
            switch mode {
            case .convert:XCTAssertEqual(ids,original)
            case .tools:XCTAssertTrue(ids.contains("pdf.split")); XCTAssertNotEqual(ids,original)
            case .actions:XCTAssertTrue(ids.contains("action.copy")); XCTAssertNotEqual(ids,original)
            }
        }
    }
}

extension SurfaceTests {
    @MainActor func testModeSwitchesAcrossPresets() throws {
        _ = NSApplication.shared
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let model = AppModel(historyLocation:root.appendingPathComponent("history"))
        model.selected = [root.appendingPathComponent("Invoice.pdf")]
        XCTAssertEqual(WheelMode.allCases,[.convert,.tools,.actions])
        for preset in InteractionPreset.allCases {
            model.mode = .convert
            let panel = PresetPanel(model:model,preset:preset,style:PresetStyle(),dismiss:{})
            let original = panel.options.map(\.id)
            let cases:[(UInt16,NSEvent.ModifierFlags,WheelMode)] = [
                (55,[.shift,.command],.tools),(59,[.shift,.control],.actions),(56,.shift,.convert),
                (54,.command,.tools),(62,.control,.actions),(60,.shift,.convert)]
            for (code,flags,expected) in cases {
                model.mode = try XCTUnwrap(GestureEngine.modeForPress(code,flags:flags))
                XCTAssertEqual(panel.mode,expected)
                XCTAssertEqual(panel.options.map(\.id) == original,expected == .convert)
                XCTAssertNil(GestureEngine.modeForPress(code,flags:[]))
            }
        }
    }
}

extension SurfaceTests {
    func testPresetSizeLevels() {
        var style=PresetStyle()
        for level in -6...6 {
            style.sizeLevel=Double(level)
            let expected=Double(min(5,max(-5,level)))
            XCTAssertEqual(style.sizeLevel,expected)
            XCTAssertEqual(style.scale,1+expected/20)
            XCTAssertTrue(style.valid)
        }
    }
    @MainActor func testWheelPersistenceAndFileDrops() throws {
        let suite=UUID().uuidString
        let defaults=try XCTUnwrap(UserDefaults(suiteName:suite))
        defer {defaults.removePersistentDomain(forName:suite)}
        let store=SettingsStore(defaults:defaults)
        XCTAssertFalse(store.wheel.replace)
        XCTAssertFalse(store.wheel.assign(.command,to:.convert))
        XCTAssertEqual(store.wheel.key(.convert),.shift)
        XCTAssertTrue(store.wheel.assign(.option,to:.convert))
        store.wheel.scale=1.5
        store.wheel.menu=false
        store.wheel.folders["image"]=FileManager.default.temporaryDirectory
        for family in WheelPreferences.families {
            let titles=WheelPreferences.defaults(family)
            store.wheel.orders[family]=Array(titles.reversed())
            store.wheel.hidden[family]=[try XCTUnwrap(titles.first)]
        }
        XCTAssertEqual(SettingsStore(defaults:defaults).wheel,store.wheel)
        let board=NSPasteboard.withUniqueName()
        defer {board.releaseGlobally()}
        let urls=["a.png","b.pdf"].map{URL(fileURLWithPath:"/tmp/"+$0)}
        XCTAssertTrue(board.writeObjects(urls as [NSURL]))
        XCTAssertEqual(MenuFileDrop.files(board),urls)
        let icon=AppDelegate.templateIcon()
        XCTAssertTrue(icon.isTemplate)
        XCTAssertEqual(icon.size,NSSize(width:18,height:18))
        XCTAssertEqual(icon.representations.map{$0.pixelsWide}.sorted(),[18,36])
    }

    @MainActor func testSetupAndPreferences() throws {
        _=NSApplication.shared
        AppDelegate.registerFonts()
        let model=AppModel(historyLocation:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        for name in ["General","Formats","Compatibility","Folders","About","0","1","2","Compact"] {
            let window=FloatingHUDPanel()
            let view:AnyView
            if let step=Int(name) {
                let manifest=try ProcessInfo.processInfo.environment["MIRACLE_PACK_TEST"].map { path in
                    try JSONDecoder().decode(OfficePack.self,from:Data(contentsOf:URL(fileURLWithPath:path).appendingPathComponent("Office.json")))
                }
                view=AnyView(Entrance(done:{},manifest:manifest,step:step,appeared:true))
            }
            else if name=="Compact" {view=AnyView(ToolLibrary(model:model,settings:{},history:{},close:{},minimize:{},tab:"Home"))}
            else {view=AnyView(SettingsView(model:model,settings:model.settings,pane:name))}
            let host=NSHostingView(rootView:view)
            window.contentView=host
            let size=Int(name) != nil || name=="Compact" ? NSSize(width:780,height:620):NSSize(width:460,height:560)
            window.setContentSize(size)
            host.layoutSubtreeIfNeeded()
            XCTAssertLessThanOrEqual(host.fittingSize.width,size.width,name)
            let bitmap=try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
            host.cacheDisplay(in:host.bounds,to:bitmap)
            if let path=ProcessInfo.processInfo.environment["LIBRARY_PREVIEW"] {
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:URL(fileURLWithPath:path+name+".png"))
            }
        }
    }
}

extension SurfaceTests {
    @MainActor func testDropRoutingAndWheelOrder() throws {
        func files(_ ext:String)->[URL] { ["first","second"].map {URL(fileURLWithPath:"/tmp/"+$0+"."+ext)} }
        for (ext,id) in [("mov",704),("png",43),("pdf",109),("mp3",524),("zip",392),("xlsx",113),("pptx",147),("docx",162)] {
            let entry=try XCTUnwrap(ToolEntry.available.first{$0.id==id})
            XCTAssertTrue(entry.matchesDrop(files(ext)),entry.title)
            XCTAssertFalse(entry.matchesDrop(files("unknown")),entry.title)
        }
        var preferences=WheelPreferences()
        let options=CapabilityRegistry.shiftWheel(files("jpg"))
        preferences.orders["image"]=["PDF","BMP","JPG","PNG"]
        preferences.hidden["image"]=["BMP"]
        let titles=preferences.ordered(options,family:"image").map(\.title)
        XCTAssertEqual(Array(titles.prefix(2)),["PDF","PNG"])
        XCTAssertFalse(titles.contains("JPG"))
        XCTAssertFalse(titles.contains("BMP"))
    }

    func testReplacementRejectsCorruptOutput() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let source=root.appendingPathComponent("original.jpg")
        let result=root.appendingPathComponent("result.png")
        try Data("original".utf8).write(to:source)
        try Data("not an image".utf8).write(to:result)
        let action=try XCTUnwrap(CapabilityRegistry.shiftWheel([source]).first{$0.title=="PNG"})
        let snapshot=await OriginalPolicy.snapshot([source],option:action,enabled:true)
        let policy=try XCTUnwrap(snapshot)
        let removed=await policy.retire(after:[result])
        XCTAssertFalse(removed)
        XCTAssertEqual(try Data(contentsOf:source),Data("original".utf8))
    }
}

extension SurfaceTests {
    @MainActor func testEntranceReturnKey() async throws {
        _=NSApplication.shared
        var finished=false
        let window=NSWindow(contentRect:NSRect(x:0,y:0,width:780,height:550),styleMask:.titled,backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        defer {window.close()}
        window.contentView=NSHostingView(rootView:Entrance(done:{finished=true}))
        window.alphaValue=0
        window.makeKeyAndOrderFront(nil)
        func pressReturn() throws {
            let event=try XCTUnwrap(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:window.windowNumber,context:nil,characters:"\r",charactersIgnoringModifiers:"\r",isARepeat:false,keyCode:36))
            if !window.performKeyEquivalent(with:event) {window.sendEvent(event)}
        }
        try await Task.sleep(for:.milliseconds(250))
        try pressReturn()
        try await Task.sleep(for:.milliseconds(2400))
        XCTAssertFalse(finished)
        try pressReturn()
        try await Task.sleep(for:.milliseconds(300))
        XCTAssertTrue(finished)
    }
}
