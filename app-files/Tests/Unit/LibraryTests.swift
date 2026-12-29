import SwiftUI
import XCTest
@testable import Miracle
final class LibraryTests:XCTestCase {
    func testCatalog() {
        let ids = Set(ToolEntry.all.map(\.id))
        XCTAssertEqual(ids.count,ToolEntry.all.count)
        XCTAssertTrue(ids.isDisjoint(with:[208,236,241,248,77,406,449,482,511,512,82]))
        XCTAssertEqual(ToolEntry.categories.count,12)
        XCTAssertTrue(ToolEntry.all.allSatisfy{!$0.title.isEmpty})
        XCTAssertTrue(FileTools.ids.isDisjoint(with:TextTools.ids))
        XCTAssertTrue(ToolEntry.all.allSatisfy(\.ready))
        print("CATALOG",FileTools.ids.count,TextTools.ids.count,ToolEntry.all.filter{!$0.ready}.map(\.id))
    }
    func testSidebarAccountsForEveryTool() {
        let results = LibraryResults(query:"", favorites:nil)
        let rows = ToolEntry.categories.flatMap { results.entries(in:$0) }
        XCTAssertEqual(rows.count,608)
        XCTAssertEqual(Set(rows.map(\.id)),Set(ToolEntry.available.map(\.id)))
        XCTAssertEqual(results.counts["Security"],10)
        XCTAssertEqual(results.counts["Media"],49)
    }
    func testCountsFollowSearchAndFavorites() {
        let all = LibraryResults(query:"", favorites:nil)
        XCTAssertGreaterThan(all.counts["Developer"] ?? 0,105)
        XCTAssertGreaterThan(all.counts["Images"] ?? 0,100)
        XCTAssertEqual(all.counts[LibraryResults.everything],ToolEntry.available.count)
        for group in ToolEntry.categories {
            XCTAssertEqual(all.counts[group],all.entries(in:group).count)
        }
        let saved = LibraryResults(query:"",favorites:[1,2,208,236,241,248,110])
        XCTAssertEqual(saved.tools.count,3)
        XCTAssertEqual(saved.counts["Images"],2)
        XCTAssertEqual(saved.counts["PDF"],1)
        let result = LibraryResults(query:"  IMAGES  ",favorites:[1,208])
        XCTAssertEqual(result.tools.map(\.id),[1])
        XCTAssertTrue(result.entries(in:"Developer").isEmpty)
        XCTAssertTrue(LibraryResults(query:"",favorites:[]).tools.isEmpty)
    }
    @MainActor func testHomeMergeIconAndShortDescriptions() throws {
        let merge = try XCTUnwrap(ToolEntry.available.first { $0.id == 121 })
        XCTAssertEqual(merge.icon,"doc.on.doc")
        XCTAssertNotNil(NSImage(systemSymbolName:merge.icon,accessibilityDescription:nil))
        for entry in ToolEntry.available where entry.compactSummary != entry.summary {
            let width = (entry.compactSummary as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:13)]).width
            XCTAssertLessThanOrEqual(width,250-32,entry.title)
        }
    }
    func testText() throws {
        XCTAssertEqual(try TextTools.run(209,"hello WORLD",""),"helloWorld")
        XCTAssertEqual(try TextTools.run(318,"me user@example.org",""),"user@example.org")
        XCTAssertEqual(try TextTools.run(206,TextTools.run(207,"నమస్తే",""),""),"నమస్తే")
        XCTAssertEqual(try TextTools.run(341,"a\nb\na",""),"a\nb")
        XCTAssertEqual(try TextTools.run(180,"{ \"a\": 1 }",""),"{\"a\":1}")
        XCTAssertEqual(try TextTools.run(360,"1920 1080",""),"16:9")
        XCTAssertEqual(try TextTools.run(414,"9 2",""),"Power 81\nRoot 3")
    }
}

import ImageIO
extension LibraryTests {
    func testNativeWebP() throws {
        let c=try PictureTools.canvas(37,23)
        c.setFillColor(CGColor(red:1,green:0.5,blue:0,alpha:1))
        c.fill(CGRect(x:0,y:0,width:30,height:20))
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".webp")
        defer {try? FileManager.default.removeItem(at:url)}
        try ImageEngine.write(XCTUnwrap(c.makeImage()),to:url,format:"webp",quality:1)
        let src=try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL,nil))
        let image=try XCTUnwrap(CGImageSourceCreateImageAtIndex(src,0,nil))
        XCTAssertEqual(image.width,37)
        let decoded=try PictureTools.canvas(37,23)
        decoded.draw(image,in:CGRect(x:0,y:0,width:37,height:23))
        XCTAssertEqual(memcmp(c.data,decoded.data,37*23*4),0)
    }
}

extension LibraryTests {
    func testArithmeticAndUnits() throws {
        XCTAssertEqual(try TextTools.run(449,"-2^2+sqrt(16)+2^3^2",""),"512")
        XCTAssertEqual(try TextTools.run(450,"sin(90)","deg"),"1")
        XCTAssertThrowsError(try TextTools.run(449,"1/0",""))
        XCTAssertEqual(try TextTools.run(461,"32 F C",""),"0 C")
        XCTAssertEqual(try TextTools.run(461,"1 mi m",""),"1609.344 m")
    }
    func testAddressMath() throws {
        XCTAssertEqual(try TextTools.run(246,"0.0.0.0 255.255.255.255",""),"0.0.0.0/0")
        XCTAssertEqual(try TextTools.run(286,"192.168.0.4/24","25"),"192.168.0.0/25\n192.168.0.128/25")
        XCTAssertTrue(try TextTools.run(247,"2001:db8::1/64","").hasPrefix("2001:db8::/64"))
        XCTAssertThrowsError(try TextTools.run(286,"0.0.0.0/0","32"))
    }
    func testBarcode() throws {
        let (bits,label)=try RetailCode.bars("400638133393",upc:false)
        XCTAssertEqual(label,"4006381333931")
        XCTAssertEqual(bits.count,95)
        XCTAssertThrowsError(try RetailCode.bars("4006381333933",upc:false))
    }
    func testTextProtection() throws {
        let password="  twelve characters  "
        let locked=try TextTools.run(317,"hello 🌈",password)
        XCTAssertEqual(try TextTools.run(315,locked,password),"hello 🌈")
        XCTAssertThrowsError(try TextTools.run(315,locked,"twelve characters"))
    }
    func testPDFEmbeddedImage() throws {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false)
        defer {try? FileManager.default.removeItem(at:folder)}
        let url=folder.appendingPathComponent("sample.pdf")
        var box=CGRect(x:0,y:0,width:120,height:120)
        let c=try PictureTools.canvas(120,120)
        c.setFillColor(CGColor(red:1,green:0,blue:0,alpha:1));c.fill(box)
        let context=try XCTUnwrap(CGContext(url as CFURL,mediaBox:&box,nil))
        context.beginPDFPage(nil);context.draw(try XCTUnwrap(c.makeImage()),in:box);context.endPDFPage();context.closePDF()
        let out=try PaperLab.run(29,url,"",folder.appendingPathComponent("out"))
        let contents=try FileManager.default.contentsOfDirectory(at:out,includingPropertiesForKeys:nil)
        let image=try XCTUnwrap(contents.first{$0.pathExtension != "txt"})
        let src=try XCTUnwrap(CGImageSourceCreateWithURL(image as CFURL,nil))
        XCTAssertEqual(CGImageSourceCreateImageAtIndex(src,0,nil)?.width,120)
    }
}

import AppKit
import PDFKit

@MainActor final class UpdateTests:XCTestCase {
    func testActivationAndHome() {
        XCTAssertEqual(WheelController.presentation(.wheel,shiftRequested:false),.bento)
        XCTAssertEqual(WheelController.presentation(.wheel,shiftRequested:true),.wheel)
        XCTAssertEqual(WheelController.presentation(.notch,shiftRequested:false),.notch)
        XCTAssertFalse(GestureEngine.events.contains(.leftMouseDragged))
        XCTAssertTrue(GestureEngine.events.contains(.flagsChanged))
        let pdf=ToolEntry.relevant([URL(fileURLWithPath:"/tmp/sample.pdf")]).map(\.id)
        XCTAssertTrue(pdf.contains(600) && pdf.contains(601))
        let window=LibraryWindow(model:AppModel(),settings:{},history:{})
        XCTAssertTrue(window.styleMask.contains(.titled))
        XCTAssertTrue(window.collectionBehavior.contains(.fullScreenPrimary))
        XCTAssertTrue(window.styleMask.contains(.fullSizeContentView))
        XCTAssertEqual(window.titleVisibility,.hidden)
    }
    func testLocalTools() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:root)}
        func url(_ name:String)->URL {root.appendingPathComponent(name)}
        let csv=url("sample.csv")
        try "Name,City\nA,Hyd\nA,NY\nB,LA".write(to:csv,atomically:true,encoding:.utf8)
        let xlsx=try Tables.run(614,[csv],"",url("one"))
        let round=try Tables.run(619,[xlsx],"",url("two"))
        XCTAssertEqual(try Data(contentsOf:csv),try Data(contentsOf:round))
        let dedupe=try Tables.run(615,[csv],"Name",url("three"))
        XCTAssertFalse(try String(contentsOf:dedupe,encoding:.utf8).contains("NY"))
        let pdf=url("text.pdf")
        try DocumentEngine.render("Hello Miracle",to:pdf)
        let word=try await LocalLab.run(601,pdf,[pdf],"",url("word"))
        XCTAssertNotNil(try ArchiveEngine.readEntries(word)["word/document.xml"])
        let clean=try await LocalLab.run(603,pdf,[pdf],"",url("clean"))
        XCTAssertEqual(PDFDocument(url:clean)?.pageCount,1)
        let parts=try await LocalLab.run(623,csv,[csv],"1",url("parts"))
        XCTAssertEqual(try Data(contentsOf:parts.appendingPathComponent("part-00000001")),try Data(contentsOf:csv))
        let dir=url("source")
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        try "Hello".write(to:dir.appendingPathComponent("main.tex"),atomically:true,encoding:.utf8)
        try "Other".write(to:dir.appendingPathComponent("chapter.tex"),atomically:true,encoding:.utf8)
        try ArchiveEngine.zipDirectory(dir,to:url("source.zip"))
        let project=try SourceDesk.loadProject(url("source.zip"))
        XCTAssertEqual(project["main.tex"],"Hello")
        XCTAssertEqual(project.count,2)
        XCTAssertEqual(try TextTools.run(650,"","").count,26)
        XCTAssertEqual(try TextTools.run(652,"A=foo\n---\nA=bar",""),"~ A")
        XCTAssertEqual(try TextTools.run(651,"The quick brown fox jumps over the lazy dog","key"),"f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8")
    }
}

extension UpdateTests {
    func testImagePipelineAndMetadata() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let input=root.appendingPathComponent("test.png")
        let c=try PictureTools.canvas(80,60)
        c.setFillColor(CGColor(red:1,green:0.5,blue:0.2,alpha:1))
        c.fill(CGRect(x:0,y:0,width:80,height:60))
        try ImageEngine.write(XCTUnwrap(c.makeImage()),to:input,format:"png",quality:1)
        let pipeline=try await LocalLab.run(611,input,[input],"40 85",root.appendingPathComponent("result"))
        XCTAssertEqual(try ImageEngine.load(pipeline).width,40)
        let hidden=try await LocalLab.run(635,input,[input],"hello",root.appendingPathComponent("hidden"))
        let result=try await LocalLab.run(635,hidden,[hidden],"",root.appendingPathComponent("decoded"))
        XCTAssertEqual(try String(contentsOf:result,encoding:.utf8),"hello")
        let icon=try await ConversionEngine.run(input:input,category:.image,format:"icns",directory:root)
        XCTAssertEqual(try ImageEngine.load(XCTUnwrap(icon.first)).width,512)
    }
}

extension UpdateTests {
    func testPaletteMigrationAndReportOrder() throws {
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:file)}
        var old=PresetStyle()
        old.highlight=0xFFA94D;old.tint=0x141418;old.scale=1.2
        let store=PresetStore(file:file)
        store.save(old,for:.notch)
        old.highlight=0xD97757
        store.save(old,for:.wheel)
        XCTAssertEqual(PresetStore(file:file).style(.wheel).highlight,0x4864FF)
        let loaded=PresetStore(file:file).style(.notch)
        XCTAssertEqual(loaded.highlight,0x4864FF)
        XCTAssertEqual(loaded.tint,0x101010)
        XCTAssertEqual(loaded.scale,1.2)
        XCTAssertEqual(ToolEntry.all.prefix(5).map(\.id),[74,88,43,44,52])
        XCTAssertEqual(ToolEntry.all.count,608)
    }
    func testSocialSizes() throws {
        XCTAssertEqual(SocialCanvas.formats.count,13)
        XCTAssertEqual(SocialCanvas.backgrounds.count,14)
        for f in SocialCanvas.formats {
            let view=SocialCanvas(selected:f.id,round:false,initial:nil)
            let image=try XCTUnwrap(ImageRenderer(content:view.artwork).cgImage)
            XCTAssertEqual(image.width,Int(f.width))
            XCTAssertEqual(image.height,Int(f.height))
        }
    }
    func testCleanLinksAndHashes() throws {
        let input="https://example.com/p?a=%2F&UTM_source=web&fbclid=x#top"
        XCTAssertEqual(try TextTools.run(297,input,""),"https://example.com/p?a=%2F#top")
        XCTAssertEqual(try TextTools.run(302,input,"queryfragment"),"https://example.com/p")
        XCTAssertTrue(try TextTools.run(232,"abc","").contains("900150983cd24fb0d6963f7d28e17f72"))
    }
}

extension UpdateTests {
    @MainActor func testEditorOutputAndPreview() async throws {
        _ = NSApplication.shared
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let url=root.appendingPathComponent("Horizon.png")
        let canvas=try PictureTools.canvas(1260,762)
        let colors=[CGColor(srgbRed:0.03,green:0.05,blue:0.19,alpha:1),CGColor(srgbRed:0.98,green:0.37,blue:0.27,alpha:1)]
        let gradient=try XCTUnwrap(CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),colors:colors as CFArray,locations:nil))
        canvas.drawLinearGradient(gradient,start:CGPoint(x:0,y:762),end:CGPoint(x:0,y:0),options:[])
        canvas.setFillColor(CGColor(red:1,green:0.8,blue:0.54,alpha:1))
        canvas.fillEllipse(in:CGRect(x:660,y:190,width:326,height:326))
        for i in 0...4 {
            canvas.setFillColor(CGColor(red:0.28-CGFloat(i)*0.06,green:0.11,blue:0.24,alpha:1))
            canvas.move(to:.zero)
            for x in stride(from:0,through:1260,by:10) {
                let y=300-50*Double(i)+75*sin(Double(x)/190+Double(i))+17*sin(Double(x)/45)
                canvas.addLine(to:CGPoint(x:Double(x),y:y))
            }
            canvas.addLine(to:CGPoint(x:1260,y:0));canvas.fillPath()
        }
        try ImageEngine.write(XCTUnwrap(canvas.makeImage()),to:url,format:"png",quality:1)
        let original=try Data(contentsOf:url)
        var recipe=ImageRecipe(id:74)
        recipe.format="jpeg";recipe.effect="Sepia";recipe.caption="Horizon";recipe.crop="1:1"
        recipe.sizing="Exact";recipe.width=400;recipe.flipX=true;recipe.rotation=90
        let tool=try XCTUnwrap(ToolEntry.available.first{$0.id==74})
        let action=FileTools.action(tool,format:"jpeg")
        let parameters=JobParameters(imageRecipe:recipe)
        var preview:PreviewOutput?=try await PreviewOutput.render(action,inputs:[url],parameters:parameters)
        let result=try XCTUnwrap(preview?.url)
        let image=try ImageEngine.load(result)
        XCTAssertEqual(image.width,400);XCTAssertEqual(image.height,400)
        let output=try await JobQueue(journalRoot:root.appendingPathComponent("journal")).run(option:action,inputs:[url],parameters:parameters){_ in}
        XCTAssertEqual(try Data(contentsOf:result),try Data(contentsOf:XCTUnwrap(output.first)))
        XCTAssertEqual(try Data(contentsOf:url),original)
        preview=nil
        XCTAssertFalse(FileManager.default.fileExists(atPath:result.path))
        for effect in ImageRecipe.effects {
            recipe.effect=effect
            try recipe.render(url,to:root.appendingPathComponent(effect+".jpg"))
        }
        if let path=ProcessInfo.processInfo.environment["LIBRARY_PREVIEW"] {
            let model=AppModel(historyLocation:root.appendingPathComponent("db"))
            let window=FloatingHUDPanel()
            var settings=ImageRecipe(id:74)
            settings.format="jpeg";settings.effect="Noir";settings.strength=75
            let editor=ImageEditor(tool:tool,model:model,files:.constant([url]),recipe:settings)
            let host=NSHostingView(rootView:editor.padding(20).background(Color.black).foregroundStyle(MiracleTheme.text).tint(MiracleTheme.selected).environment(\.colorScheme,.dark))
            window.contentView=host;window.setContentSize(NSSize(width:1150,height:650))
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for:.seconds(1))
            host.layoutSubtreeIfNeeded()
            let bitmap=try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
            host.cacheDisplay(in:host.bounds,to:bitmap)
            try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:URL(fileURLWithPath:path+"ImageEditor.png"))
        }
    }
}
