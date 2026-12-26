import XCTest
import PDFKit
import SwiftUI
@testable import Miracle

@MainActor final class OptionsTests:XCTestCase {
    func testPagePlanPDFs() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let file=root.appendingPathComponent("input.pdf")
        let doc=PDFDocument()
        for i in 0..<6 {
            let page=PDFPage()
            page.setBounds(CGRect(x:0,y:0,width:200+i,height:350),for:.mediaBox)
            doc.insert(page,at:i)
        }
        XCTAssertTrue(doc.write(to:file))
        XCTAssertEqual(try PagePlan.pages("1-2, 5-",count:6),[1,2,5,6])
        XCTAssertEqual(try PagePlan.pages("2,odd,even",count:6),[2,1,3,5,2,4,6])
        XCTAssertThrowsError(try PagePlan.pages("7",count:6))
        var plan=PagePlan(159)
        plan.mode="Every N";plan.size=2
        XCTAssertEqual(try plan.groups(file,count:6),[[1,2],[3,4],[5,6]])
        plan.mode="Ranges";plan.ranges[file]="1-2,4-,odd"
        let q=JobQueue(journalRoot:root.appendingPathComponent("journal"))
        let action=FileOption(id:"pages",title:"Split",symbol:"doc",kind:.pdfSplit)
        let result=try await q.run(option:action,inputs:[file],parameters:JobParameters(pagePlan:plan)){_ in}
        let zip=try ArchiveEngine.readEntries(XCTUnwrap(result.first))
        XCTAssertEqual(zip.count,3)
        XCTAssertEqual(zip.values.compactMap{PDFDocument(data:$0)?.pageCount}.sorted(),[2,3,3])
        plan.mode="Merge";plan.ranges[file]="6,2-1"
        let outputs=try await q.run(option:action,inputs:[file],parameters:JobParameters(pagePlan:plan)){_ in}
        let merged=try PDFEngine.open(XCTUnwrap(outputs.first))
        XCTAssertEqual(merged.pageCount,3)
        XCTAssertEqual(merged.page(at:0)?.bounds(for:.mediaBox).width,205)
        XCTAssertEqual(try PDFEngine.open(file).pageCount,6)
    }
    func testTextOptions() async throws {
        var opt=EditorOptions(326)
        opt.search="red";opt.replace="blue";opt.fold=true
        XCTAssertEqual(try opt.process(326,"Red red"),"blue blue")
        opt.regex=true;opt.search="([0-9]+)";opt.replace="id=$1"
        XCTAssertEqual(try opt.process(326,"42"),"id=42")
        opt=EditorOptions(356);opt.search="Eswar"
        XCTAssertEqual(try opt.process(356,"Eswar x@example.org"),"████ ████")
        opt=EditorOptions(304);opt.idKind="UUID v7";opt.count=20
        let values=try opt.process(304,"").split(separator:"\n")
        XCTAssertEqual(Set(values).count,20)
        for v in values {XCTAssertEqual(try XCTUnwrap(UUID(uuidString:String(v))).uuid.6>>4,7)}
        opt=EditorOptions(232);opt.key="key";opt.action="HMAC SHA-256"
        XCTAssertEqual(try opt.process(232,"The quick brown fox jumps over the lazy dog"),"f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8")
    }
    func testDataOptions() async throws {
        var opt=EditorOptions(167)
        XCTAssertEqual(try opt.process(167,"a,b\n1, hello\n1,hello\n,\n"),"a,b\n1,hello")
        opt=EditorOptions(196);opt.column="n";opt.descending=true
        XCTAssertEqual(try opt.process(196,"name,n\na,2\nb,10"),"name,n\nb,10\na,2")
        opt=EditorOptions(179);opt.sorted=true;opt.action="Minify";opt.lines=true
        XCTAssertEqual(try opt.process(179,"{\"b\":2,\"a\":1}\n[1, 2]"),"{\"a\":1,\"b\":2}\n[1,2]")
        opt.action="Explore";opt.search="$.foo[1]"
        XCTAssertEqual(try opt.process(183,"{\"foo\":[1,2]}"),"2")
        XCTAssertThrowsError(try opt.process(179,"{oops"))
    }
    func testImageZip() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let files=["a","b"].map{root.appendingPathComponent($0+".png")}
        for file in files {try ImageEngine.write(XCTUnwrap(PictureTools.canvas(64,32).makeImage()),to:file,format:"png",quality:1)}
        let queue=JobQueue(journalRoot:root.appendingPathComponent("journal"))
        let result=try await queue.run(option:FileOption(id:"photos",title:"Photos",symbol:"photo",kind:.image("png")),inputs:files,parameters:JobParameters(imageRecipe:ImageRecipe(id:11),zipImages:true)){_ in}
        XCTAssertEqual(try ArchiveEngine.readEntries(XCTUnwrap(result.first)).count,2)
    }
}

extension OptionsTests {
    func testOptionProfilesAndNativeSurfaces() async throws {
        _=NSApplication.shared
        XCTAssertEqual(OptionProfile.all.count,549)
        XCTAssertEqual(OptionProfile.all.map(\.id),Array(1...549))
        XCTAssertEqual(OptionProfile.all.filter(\.listing).count,130)
        XCTAssertEqual(OptionProfile.all.filter{$0.options.isEmpty}.count,64)
        XCTAssertEqual(OptionProfile.all.flatMap(\.options).count,2587)
        XCTAssertEqual(OptionProfile.byTool.count,542)
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let model=AppModel(historyLocation:root.appendingPathComponent("history"))
        let tools=Dictionary(uniqueKeysWithValues:ToolEntry.all.map{($0.id,$0)})
        var layoutCount=0
        for id in OptionProfile.byTool.keys.sorted() {
            let tool=try XCTUnwrap(tools[id])
            XCTAssertTrue(tool.ready,tool.title)
            guard ToolEntry.available.contains(where:{$0.id==id}) else {continue}
            try autoreleasepool {
                let panel=FloatingHUDPanel()
                let view=ToolWorkspace(tool:tool,model:model,back:{},openRelated:{_ in})
                    .environment(\.colorScheme,.dark).foregroundStyle(MiracleTheme.text).background(MiracleTheme.canvas).tint(MiracleTheme.selected)
                let host=NSHostingView(rootView:view)
                panel.contentView=host
                panel.setContentSize(CGSize(width:1180,height:634))
                host.layoutSubtreeIfNeeded()
                XCTAssertGreaterThan(host.bounds.height,0,tool.title)
                if let path=ProcessInfo.processInfo.environment["LIBRARY_PREVIEW"],[159,170,179,304,519,483,403].contains(id) {
                    let rep=try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
                    host.cacheDisplay(in:host.bounds,to:rep)
                    try XCTUnwrap(rep.representation(using:.png,properties:[:])).write(to:URL(fileURLWithPath:path+"Tool\(id).png"))
                }
                panel.contentView=nil
                layoutCount+=1
            }
            if layoutCount%25==0 {await Task.yield()}
        }
        print("OPTIONS SURFACES",layoutCount)
    }
    func testPhotoControls() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let file=root.appendingPathComponent("test.png")
        let ctx=try PictureTools.canvas(180,120)
        ctx.setFillColor(CGColor(gray:0.45,alpha:1));ctx.fill(CGRect(x:0,y:0,width:180,height:120))
        try ImageEngine.write(XCTUnwrap(ctx.makeImage()),to:file,format:"png",quality:1)
        var recipe=ImageRecipe(id:74)
        recipe.straighten=7
        recipe.tone.exposure=20;recipe.tone.vibrance=25;recipe.tone.grain=50
        recipe.layers=[PhotoLayer(file:file)]
        recipe.marks=[PhotoMark(kind:"Arrow",points:[CGPoint(x:0.1,y:0.5),CGPoint(x:0.9,y:0.5)],rgb:0xC51E3A,weight:5)]
        let url=root.appendingPathComponent("marked.png")
        try recipe.render(file,to:url)
        XCTAssertNotEqual(try Data(contentsOf:file),try Data(contentsOf:url))
        XCTAssertEqual(try ImageEngine.load(url).width,180)
    }
}

extension OptionsTests {
    func testBusinessOptions() async throws {
        var bill=BillDraft()
        bill.rows=[.init(label:"Design",quantity:"2",rate:"125.25")]
        bill.tax="10";bill.discount="20"
        let invoice=try bill.document(XCTUnwrap(ToolEntry.all.first{$0.id==483}))
        XCTAssertTrue(invoice.contains("Total   INR 220.44"))
        let slip=try bill.document(XCTUnwrap(ToolEntry.all.first{$0.id==485}))
        XCTAssertFalse(slip.contains("125.25"))
        XCTAssertFalse(slip.contains("INR"))
        XCTAssertEqual(try MathTools.run(474,"1000 5 200",""),"Commission 50\nTotal earnings 250")
        XCTAssertTrue(try MathTools.run(484,"200 10","").contains("Selling price 220"))
        XCTAssertTrue(try MathTools.run(491,"100 10 10 2","").contains("Projected revenue 1210"))
        XCTAssertTrue(try TextTools.run(255,"image/jpeg","").contains(".jpg"))
        let out=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".pdf")
        defer {try? FileManager.default.removeItem(at:out)}
        try DocumentEngine.render(invoice,to:out)
        XCTAssertTrue(try PDFEngine.open(out).string?.contains("220.44")==true)
    }
}
