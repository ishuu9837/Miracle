import WebKit
import XCTest
import SwiftUI
@testable import Miracle

final class InteractionTests: XCTestCase {
    func testNeutralSelectionIgnoresLegacyTint() {
        var style = PresetStyle()
        for legacy in [0xFF5500, 0x4864FF, 0x000000, 0xFFFFFF] {
            style.highlight = legacy
            XCTAssertEqual(style.active, Color(white: 0.94))
            XCTAssertEqual(style.onActive, Color.black)
        }
    }

    func testWheelRequiresNewDragAndFreshPress() {
        for fresh in [false,true] {
            for down in [false,true] {
                for baseline: Int? in [nil,5,6] {
                    XCTAssertEqual(GestureEngine.canOpenWheel(freshShift:fresh, mouseDown:down,
                        baseline:baseline, generation:6), fresh && down && baseline == 5)
                }
            }
        }
        XCTAssertTrue(WheelPreferences().haptic)
    }

    func testWheelIdleSize() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let urls = ["a","b"].map {root.appendingPathComponent($0)}
        for url in urls { try Data(count:1500).write(to:url) }
        XCTAssertEqual(WheelView.sizeLabel(urls),ByteCountFormatter.string(fromByteCount:3000,countStyle:.file))
        XCTAssertEqual(WheelView.sizeLabel([urls[0]]),ByteCountFormatter.string(fromByteCount:1500,countStyle:.file))
        XCTAssertEqual(WheelView.sizeLabel([root]),"")
        XCTAssertEqual(WheelView.sizeLabel([]),"")
    }

    func testShiftShortcutRequiresFreshShiftPress() {
        for key: UInt16 in [56, 60] {
            XCTAssertTrue(GestureEngine.startsShiftShortcut(key, flags: .shift, wasShifted: false))
            XCTAssertFalse(GestureEngine.startsShiftShortcut(key, flags: .shift, wasShifted: true))
            XCTAssertFalse(GestureEngine.startsShiftShortcut(key, flags: [.shift, .command], wasShifted: false))
        }
        XCTAssertFalse(GestureEngine.startsShiftShortcut(55, flags: .shift, wasShifted: false))
    }

    func testDropTargetsFollowPointerForEveryWheelLayout() {
        for count in 1...6 {
            for index in 0..<count {
                let angle = Double(index) / Double(count) * 2 * .pi - .pi / 2
                let point = CGPoint(x: 170 + cos(angle) * 112, y: 170 + sin(angle) * 112)
                XCTAssertEqual(WheelHitTesting.index(at: point, count: count), index)
            }
            XCTAssertNil(WheelHitTesting.index(at: CGPoint(x: 170, y: 170), count: count), "The hub must never trigger an operation")
            XCTAssertNil(WheelHitTesting.index(at: .zero, count: count))
            XCTAssertNil(WheelHitTesting.index(at: CGPoint(x: 500, y: 500), count: count))
        }
    }
    func testWheelTracksAcrossSeamsWithoutDroppingTheHighlight() {
        for count in 2...10 {
            for index in 0..<count {
                let boundary = (Double(index) + 0.5) * 2 * .pi / Double(count) - .pi/2
                for offset in [-0.01, 0.01] {
                    let angle = boundary + offset
                    let point = CGPoint(x: 172 + 103*cos(angle), y: 172 + 103*sin(angle))
                    let expected = offset < 0 ? index : (index + 1) % count
                    XCTAssertEqual(WheelHitTesting.index(at:point,count:count,size:344,hub:42,hover:true),expected)
                }
            }
        }
    }

    func testResizeDropIsNotRotateAndGapsDoNotFallBack() {
        XCTAssertEqual(WheelHitTesting.index(at: CGPoint(x: 170, y: 58), count: 3), 0)
        XCTAssertEqual(WheelHitTesting.index(at: CGPoint(x: 267, y: 226), count: 3), 1)
        XCTAssertEqual(WheelHitTesting.index(at: CGPoint(x: 73, y: 226), count: 3), 2)
        XCTAssertNil(WheelHitTesting.index(at: CGPoint(x: 170, y: 330), count: 3))
    }
    @MainActor func testCompletionWindowDismissesAndNewJobCancelsOldDismissal() async throws {
        _ = NSApplication.shared
        let app = AppDelegate()
        app.resultDismissDelay = .milliseconds(40)
        app.model.running = true
        app.openHUD()
        XCTAssertTrue(app.resultVisible)
        XCTAssertEqual(app.resultWindowLevel, .floating)
        app.model.running = false
        app.completeHUD()
        XCTAssertEqual(app.resultWindowLevel, .normal)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertFalse(app.resultVisible, "A completed result must not stick above other apps")
        app.openHUD(); app.completeHUD()
        app.model.running = true
        app.openHUD()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(app.resultVisible, "An older completion must not dismiss a new job")
        app.dismissHUD()
        XCTAssertFalse(app.resultVisible)
    }
    @MainActor func testJobShowsRunningBeforeHUDAndFinishesOnce() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let input = folder.appendingPathComponent("input.txt")
        try "Fixture paragraph".write(to: input, atomically: true, encoding: .utf8)
        let suite = "miracle-interaction-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = AppModel(historyLocation: folder.appendingPathComponent("history"), settings: SettingsStore(defaults: defaults))
        model.settings.outputFolder = folder
        model.selected = [input]
        var shown = 0, finished = 0
        model.showHUD = { shown += 1; XCTAssertTrue(model.running) }
        model.finishHUD = { finished += 1; XCTAssertFalse(model.running) }
        model.run(.init(id: "document.convert.md", title: "MD", symbol: "doc", kind: .convert(.document, "md")))
        await model.task?.value
        XCTAssertEqual(shown, 1); XCTAssertEqual(finished, 1)
        XCTAssertFalse(model.failed); XCTAssertEqual(model.outputs.count, 1)
        XCTAssertEqual(try String(contentsOf: input, encoding: .utf8), "Fixture paragraph")
        model.selected = [folder.appendingPathComponent("missing.txt")]
        model.run(.init(id: "document.convert.md", title: "MD", symbol: "doc", kind: .convert(.document, "md")))
        await model.task?.value
        XCTAssertEqual(finished, 2); XCTAssertTrue(model.failed)
        XCTAssertTrue(model.outputs.isEmpty, "A failed job must not keep the previous result's Open button")
        model.settings.outputFolder = nil
    }
}

extension InteractionTests {
    @MainActor func testPresetSelectionPersistsAndPreservesActions() throws {
        let suite = "Miracle.Presets." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SettingsStore(defaults: defaults)
        XCTAssertEqual(settings.preset, .wheel)
        let model = AppModel(historyLocation: FileManager.default.temporaryDirectory.appendingPathComponent(suite), settings: settings)
        model.selected = [URL(fileURLWithPath: "/tmp/sample.png")]
        let actions = model.options.map(\.id)
        XCTAssertFalse(actions.isEmpty)
        XCTAssertEqual(InteractionPreset.allCases.count, 6)
        for preset in InteractionPreset.allCases {
            settings.preset = preset
            XCTAssertEqual(SettingsStore(defaults: defaults).preset, preset)
            XCTAssertEqual(model.options.map(\.id), actions)
        }
        defaults.set("unknown", forKey: "interaction.preset")
        XCTAssertEqual(SettingsStore(defaults: defaults).preset, .wheel)
    }
}

extension InteractionTests {
    func testXSWheelGeometryAndFileActions() {
        for count in 1...10 {
            for i in 0..<count {
                let angle = CGFloat(i)*2 * .pi/CGFloat(count) - .pi/2
                let point = CGPoint(x:112+73*cos(angle),y:112+73*sin(angle))
                let logical = WheelHitTesting.logical(point, side:224)
                XCTAssertEqual(WheelHitTesting.index(at:logical,count:count,size:300),i)
                let seam = angle + .pi/CGFloat(count)
                XCTAssertNil(WheelHitTesting.index(at:CGPoint(x:150+73*cos(seam),y:150+73*sin(seam)),count:count,size:300))
            }
        }
        let tools = ContextActionEngine.options([URL(fileURLWithPath:"/Example.png")],mode:.tools)
        XCTAssertEqual(tools.map(\.wheelItem.title),MiracleTool.allCases.map(\.rawValue))
    }

    func testClockwiseDragFormats() {
        let expected = ["jpg":"PNG WEBP HEIC TIFF AVIF BMP PDF","mov":"MP4 MKV WEBM AVI WMV GIF MP3","mp3":"M4A WAV FLAC OGG OPUS AIFF WMA","pdf":"DOCX PAGES PPTX XLSX JPG PNG SVG EPUB TXT MD","docx":"PAGES PDF TXT MD HTML EPUB PNG JPG","pptx":"JPG PNG PDF","xlsx":"ODS CSV TSV PDF","epub":"PDF DOCX PAGES TXT MD HTML","srt":"VTT TXT","zip":"TAR GZIP","vtt":"SRT TXT","mp4":"MOV MKV WEBM AVI WMV GIF MP3","png":"JPG WEBP HEIC TIFF AVIF BMP PDF","wav":"M4A MP3 FLAC OGG OPUS AIFF WMA"]
        for (ext,names) in expected {
            let choices = CapabilityRegistry.shiftWheel([URL(fileURLWithPath:"/tmp/file."+ext)])
            XCTAssertEqual(choices.map(\.title).joined(separator:" "),names)
            for i in choices.indices {
                let angle = 2 * Double.pi * Double(i)/Double(choices.count) - Double.pi/2
                XCTAssertEqual(WheelHitTesting.index(at:CGPoint(x:170+110*cos(angle),y:170+110*sin(angle)),count:choices.count),i)
            }
        }
    }
}

#if DEBUG
// Optional visual review. Capture only this fixture window with synthetic backdrops.
@MainActor private final class WheelFixture: ObservableObject {
    @Published var hovered: String?
    @Published var busy = false
    @Published var backdrop = Color.black
    let options = CapabilityRegistry.shiftWheel([URL(fileURLWithPath: "/Sample.png")])
}

private struct WheelReview: View {
    @ObservedObject var fixture: WheelFixture
    var body: some View {
        ZStack {
            fixture.backdrop
            if fixture.busy {
                Canvas { context, size in
                    for i in 0..<52 {
                        let rect = CGRect(x: Double(i*16-230), y: 0, width: 16, height: size.height*2)
                        context.fill(Path(rect).applying(CGAffineTransform(rotationAngle: -0.38)),
                                     with: .color([Color.indigo, .white, .black, .orange, .cyan][i%5]))
                    }
                }
            }
            WheelView(options: fixture.options, hovered: $fixture.hovered,
                      active: fixture.hovered, select: { _ in }, drop: { _, _ in }, hub: {}, hubText: "Back")
            Button {} label: { Label("Back", systemImage: "chevron.backward") }
                .glassControl().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding()
        }.frame(width: 580, height: 440).environment(\.colorScheme, .dark)
    }
}

extension InteractionTests {
    @MainActor func testWheelReview() async throws {
        let fixture = WheelFixture()
        XCTAssertEqual(fixture.options.count, 7)
        guard fixture.options.count == 7 else { return }
        guard let path = ProcessInfo.processInfo.environment["MIRACLE_GLASS_REVIEW"] else { return }
        let panel = FloatingHUDPanel()
        defer { panel.close() }
        panel.contentView = NSHostingView(rootView: WheelReview(fixture: fixture))
        panel.setContentSize(NSSize(width: 580, height: 440))
        // Keep the real cursor out of this scripted window-only capture.
        if let screen = NSScreen.main {
            let area = screen.visibleFrame
            let x = NSEvent.mouseLocation.x < area.midX ? area.maxX - panel.frame.width : area.minX
            panel.setFrameOrigin(NSPoint(x: x, y: area.midY - panel.frame.height/2))
        }
        panel.orderFrontRegardless()
        func capture(_ name: String, movie: Bool = false) throws -> Process {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            task.arguments = ["-x", "-o", "-l", String(panel.windowNumber)] + (movie ? ["-V", "9"] : []) + [path+"/"+name]
            try task.run()
            return task
        }
        fixture.hovered = fixture.options[2].id
        for (name, color) in [("Dark", Color.black), ("Light", Color.white)] {
            fixture.backdrop = color
            try await Task.sleep(for: .milliseconds(550))
            let task = try capture(name+".png")
            task.waitUntilExit()
            XCTAssertEqual(task.terminationStatus, 0)
        }
        fixture.busy = true
        try await Task.sleep(for: .milliseconds(400))
        try capture("Busy.png").waitUntilExit()
        fixture.busy = false
        fixture.hovered = nil
        fixture.backdrop = .white
        let recording = try capture("Hover-"+UUID().uuidString+".mov", movie: true)
        let size: CGFloat = 300
        let radius: CGFloat = 73
        let count = fixture.options.count
        for background in [Color.white, Color.black] {
            fixture.backdrop = background
            try await Task.sleep(for: .milliseconds(440))
            for i in fixture.options.indices {
                let angle = 2 * Double.pi * Double(i) / Double(count)
                let point = CGPoint(x: size/2 + radius*sin(angle), y: size/2 - radius*cos(angle))
                let hit = try XCTUnwrap(WheelHitTesting.index(at: point, count: count, size: size))
                XCTAssertEqual(hit, i)
                fixture.hovered = fixture.options[hit].id
                try await Task.sleep(for: .milliseconds(475))
            }
            fixture.hovered = nil
            try await Task.sleep(for: .milliseconds(360))
        }
        while recording.isRunning { try await Task.sleep(for: .milliseconds(150)) }
        XCTAssertEqual(recording.terminationStatus, 0)
        let model = AppModel(historyLocation: URL(fileURLWithPath: path+"/review-history"))
        model.showIntro = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.backgroundColor = .darkGray
        panel.contentView = NSHostingView(rootView: SettingsView(model: model, settings: model.settings, done: {}))
        panel.setContentSize(NSSize(width: 460, height: 560))
        panel.center()
        try await Task.sleep(for: .milliseconds(600))
        try capture("Settings.png").waitUntilExit()
        panel.contentView = NSHostingView(rootView: ToolLibrary(model: model, settings: {}, history: {}, close: {}, minimize: {}))
        panel.setContentSize(NSSize(width: 1140, height: 730))
        panel.center()
        try await Task.sleep(for: .milliseconds(900))
        try capture("Home.png").waitUntilExit()
        panel.setContentSize(NSSize(width: 780, height: 550))
        try await Task.sleep(for: .milliseconds(450))
        try capture("Compact.png").waitUntilExit()
    }
}
#endif


extension InteractionTests {
    // Opt in only. Capture the composited region so the backing window is visible.
    @MainActor func testLibraryReadability() async throws {
        guard let path = ProcessInfo.processInfo.environment["MIRACLE_READABILITY"] else {
            throw XCTSkip("Set MIRACLE_READABILITY to a screenshot directory for a visual review.")
        }
        let screen = try XCTUnwrap(NSScreen.screens.first)
        let area = screen.visibleFrame
        guard area.width >= 1260, area.height >= 804 else { throw XCTSkip("Display too small") }
        let frame = NSRect(x: floor(area.midX-630), y: floor(area.midY-402), width:1260, height:804)
        let backing = NSWindow(contentRect:frame,styleMask:.borderless,backing:.buffered,defer:false)
        backing.isReleasedWhenClosed = false
        backing.backgroundColor = .white
        backing.level = .floating
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName:suite))
        defer { defaults.removePersistentDomain(forName:suite) }
        let model = AppModel(historyLocation:FileManager.default.temporaryDirectory.appendingPathComponent(suite),
                             settings:SettingsStore(defaults:defaults))
        model.showIntro = false
        model.showChanges = false
        // Populate two rows of recents without touching the user's saved history.
        defaults.set("704,435,121,128,60",forKey:"library.recents")
        let library = LibraryWindow(model:model,settings:{},history:{})
        let host = NSHostingView(rootView:ToolLibrary(model:model,settings:{},history:{},close:{},minimize:{})
            .defaultAppStorage(defaults).frame(minWidth:780,minHeight:550).ignoresSafeArea())
        if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
        library.contentView = host
        defer { library.close(); backing.close() }
        library.setFrame(frame.insetBy(dx:72,dy:48), display:true)
        library.level = NSWindow.Level(rawValue:backing.level.rawValue+1)
        let web = WKWebView(frame:NSRect(origin:.zero,size:frame.size))
        let article = "<section><h2>Designing for the desktop</h2>Navigation, materials and controls<br>Readability across backgrounds. Check the contrast of labels, icons and text fields against the window.<p><a href='#'>Explore the examples →</a></p></section>"
        web.loadHTMLString("<style>body{margin:0;font:17px system-ui;background:white;display:grid;grid-template-columns:repeat(4,1fr)}section{padding:12px;border:1px solid #777}h2{margin:0}</style>"+String(repeating:article,count:28),baseURL:nil)
        let wallpaper = NSImageView()
        wallpaper.image = try XCTUnwrap(NSImage(contentsOfFile:"/System/Library/Desktop Pictures/.thumbnails/Motion Blue Dark.heic"))
        wallpaper.imageScaling = .scaleAxesIndependently
        let mode = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ? "on" : "off"
        func capture(_ name: String, movie: Bool = false) throws -> Process {
            let task = Process()
            task.executableURL = URL(fileURLWithPath:"/usr/sbin/screencapture")
            let region = "-R\(Int(frame.minX)),\(Int(screen.frame.maxY-frame.maxY)),1260,804"
            let file = "\(path)/\(name)-\(mode)." + (movie ? "\(UUID().uuidString).mov" : "png")
            task.arguments = ["-x",region] + (movie ? ["-V","7"] : []) + [file]
            try task.run()
            if !movie { task.waitUntilExit(); XCTAssertEqual(task.terminationStatus,0) }
            return task
        }
        for (name,view) in [("web",web as NSView), ("white",NSHostingView(rootView: Color.white)), ("dark",wallpaper)] {
            view.frame = NSRect(origin:.zero,size:frame.size)
            backing.contentView = view
            backing.orderFrontRegardless()
            library.orderFrontRegardless()
            try await Task.sleep(for:.milliseconds(1400))
            if name == "web" { XCTAssertFalse(web.isLoading) }
            _ = try capture(name)
        }

        library.setFrame(NSRect(x:frame.midX-600,y:frame.midY-366,width:1200,height:732),display:true)
        try await Task.sleep(for:.milliseconds(550))
        _ = try capture("default")
        let original = library.frame
        library.setFrame(NSRect(x:frame.midX-390,y:frame.midY-275,width:780,height:550),display:true)
        try await Task.sleep(for:.milliseconds(600))
        XCTAssertEqual(library.frame.size, library.minSize)
        _ = try capture("minimum")
        library.setFrame(original,display:true)
        try await Task.sleep(for:.milliseconds(700))

        #if DEBUG
        // Drive the card's normal hover state without moving the user's pointer.
        let card = try XCTUnwrap(ToolEntry.all.first { $0.title == "Sign PDF" })
        NotificationCenter.default.post(name:ToolCard.previewHover,object:card.id)
        try await Task.sleep(for:.milliseconds(400))
        _ = try capture("hover")
        NotificationCenter.default.post(name:ToolCard.previewHover,object:nil)
        #endif
        let settings = FloatingHUDPanel()
        defer { settings.close() }
        settings.host(SettingsView(model:model,settings:model.settings,done:{}),closeButton:false)
        settings.level = NSWindow.Level(rawValue:library.level.rawValue+1)
        settings.setFrameOrigin(NSPoint(x:frame.midX-settings.frame.width/2,y:frame.midY-settings.frame.height/2))
        settings.orderFrontRegardless()
        try await Task.sleep(for:.milliseconds(650))
        _ = try capture("settings")
        settings.orderOut(nil)
        library.orderOut(nil)
        let wheel = FloatingHUDPanel()
        defer { wheel.close() }
        let options = CapabilityRegistry.shiftWheel([URL(fileURLWithPath:"/Sample.png")])
        let active = try XCTUnwrap(options.first { $0.title == "HEIC" }).id
        wheel.contentView = NSHostingView(rootView: WheelView(options:options,
            hovered:.constant(active),active:active,select:{ _ in },drop:{ _,_ in },hub:{},hubText:"Back")
            .environment(\.colorScheme,.dark))
        let side = WheelView.side
        wheel.setFrame(NSRect(x:frame.midX-side/2,y:frame.midY-side/2,width:side,height:side),display:true)
        wheel.level = settings.level
        wheel.orderFrontRegardless()
        try await Task.sleep(for:.milliseconds(500))
        _ = try capture("wheel")
        wheel.orderOut(nil)
        library.setFrame(NSRect(x:frame.midX-390,y:frame.midY-275,width:780,height:550),display:true)
        library.orderFrontRegardless()
        try await Task.sleep(for:.milliseconds(650))
        func scrollViews(_ view: NSView) -> [NSScrollView] {
            if let scroll = view as? NSScrollView { return [scroll] }
            return view.subviews.flatMap { scrollViews($0) }
        }
        let sidebar = try XCTUnwrap(scrollViews(host).first { abs($0.frame.width-204) < 2 })
        let sidebarClip = sidebar.contentView
        sidebarClip.scroll(to:NSPoint(x:0,y:sidebarClip.documentRect.height-sidebarClip.bounds.height))
        sidebar.reflectScrolledClipView(sidebarClip)
        try await Task.sleep(for:.milliseconds(450))
        _ = try capture("workspace")
        let scroll = try XCTUnwrap(scrollViews(try XCTUnwrap(library.contentView)).max { $0.frame.width < $1.frame.width })
        let clip = scroll.contentView
        let distance = min(1100,clip.documentRect.height-clip.bounds.height)
        print("SCROLL",scroll.frame,distance)
        guard distance > 100 else { return XCTFail("No scrollable tool cards") }
        let recording = try capture("scroll",movie:true)
        try await Task.sleep(for:.milliseconds(900))
        let start = CACurrentMediaTime()
        while true {
            let elapsed = CACurrentMediaTime()-start
            let fraction = max(0,min(1,elapsed/2.3,(5.1-elapsed)/2.3))
            clip.scroll(to:NSPoint(x:0,y:distance*(1-cos(fraction * .pi))/2))
            scroll.reflectScrolledClipView(clip)
            if elapsed >= 5.1 { break }
            try await Task.sleep(for:.milliseconds(8))
        }
        recording.waitUntilExit()
        XCTAssertEqual(recording.terminationStatus,0)
    }
}

extension InteractionTests {
    @MainActor func testXSFileFamilies() async throws {
        let sources = ["jpg","mov","mp3","pdf","docx","pptx","xlsx","epub","srt","zip"]
        let rows = sources.flatMap { ext -> [[FileOption]] in
            let input = [URL(fileURLWithPath: "/Sample." + ext)]
            return [CapabilityRegistry.shiftWheel(input), ContextActionEngine.options(input, mode: .tools),
                    ContextActionEngine.options(input, mode: .actions)]
        }
        for options in rows {
            for start in stride(from: 0, to: options.count, by: 10) {
                let page = Array(options.dropFirst(start).prefix(10))
                XCTAssertEqual(Set(page.map(\.id)).count, page.count)
                for (i, option) in page.enumerated() {
                    let angle = Double(i) * 2 * .pi / Double(page.count) - .pi/2
                    let radius = option.wheelItem.artwork.radius
                    let location = CGPoint(x:150+cos(angle)*radius, y:150+sin(angle)*radius)
                    XCTAssertEqual(WheelHitTesting.index(at:location,count:page.count,size:300),i)
                    XCTAssertNotNil(NSImage(systemSymbolName:option.wheelItem.artwork.symbol,accessibilityDescription:nil), option.title)
                }
            }
        }
        guard let dir = ProcessInfo.processInfo.environment["MIRACLE_XS_REVIEW"] else { return }
        let panel = FloatingHUDPanel()
        defer { panel.close() }
        let samples = (0..<10).map { $0 * 3 } + [1,28]
        let labels = sources.map { $0.uppercased() } + ["Image tools","Archive tools"]
        let grid = Grid(horizontalSpacing: 12,verticalSpacing: 12) {
            ForEach(0..<3, id: \.self) { row in
                GridRow {
                    ForEach(0..<4, id: \.self) { column in
                        let i = row * 4 + column
                        VStack {
                            Text(labels[i]).font(.headline)
                            WheelView(options:rows[samples[i]],hovered:.constant(nil),active:nil,
                                      select:{_ in},drop:{_,_ in},hub:{},hubText:"Cancel")
                        }
                    }
                }
            }
        }.padding().background(LinearGradient(colors:[.indigo,.black],startPoint:.topLeading,endPoint:.bottomTrailing))
            .environment(\.colorScheme,.dark)
        let host = NSHostingView(rootView:grid)
        panel.contentView = host
        panel.setContentSize(host.fittingSize)
        panel.center()
        panel.orderFrontRegardless()
        try await Task.sleep(for:.milliseconds(750))
        let capture = Process()
        capture.executableURL = URL(fileURLWithPath:"/usr/sbin/screencapture")
        capture.arguments = ["-x","-o","-l",String(panel.windowNumber),dir+"/Families.png"]
        try capture.run()
        capture.waitUntilExit()
        XCTAssertEqual(capture.terminationStatus,0)
    }
}
