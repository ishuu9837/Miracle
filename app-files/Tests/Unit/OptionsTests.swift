import XCTest
import SQLite3
import CryptoKit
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
        XCTAssertEqual(OptionProfile.all.count,608)
        XCTAssertEqual(Set(OptionProfile.all.map(\.id)).count,608)
        XCTAssertEqual(Set(OptionProfile.byTool.keys),Set(ToolEntry.all.map(\.id)))
        for entry in ToolEntry.all {
            let profiles = try XCTUnwrap(OptionProfile.byTool[entry.id])
            XCTAssertEqual(profiles.count,1)
            XCTAssertEqual(profiles.first?.title,entry.title)
            XCTAssertFalse(profiles[0].options.isEmpty)
        }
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
        XCTAssertEqual(layoutCount,ToolEntry.available.count)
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

extension OptionsTests {
    func testAuditSamples() async throws {
        XCTAssertNil(FileControls.issue(703,"0.25 2"))
        XCTAssertNotNil(FileControls.issue(703,"0 -1"))
        XCTAssertNotNil(FileControls.issue(702,"0 0 10 0"))
        XCTAssertNotNil(FileControls.issue(605,"513"))
        XCTAssertNil(FileControls.issue(605,"10"))
        XCTAssertNotNil(FileControls.issue(610,"xyz"))
        XCTAssertEqual(try TextTools.run(359,"One two\nthree",""),"3 words\n13 characters\n2 lines\nReading time: 1 min at 220 words per minute")
        for id in MathTools.hints.keys.sorted() where ToolEntry.all.contains(where:{$0.id==id}) {
            let result=try MathTools.run(id,"6 8 2 4","")
            XCTAssertFalse(result.isEmpty,"Tool \(id)")
            XCTAssertFalse(result.lowercased().contains("undefined"),"Tool \(id)")
            print("NUMERIC SAMPLE",id)
        }
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".pdf")
        defer {try? FileManager.default.removeItem(at:file)}
        try DocumentEngine.render("Output inspection",to:file)
        let report=await OutputInspection.describe(file)
        XCTAssertTrue(report.contains("Selectable text detected"),report)
    }
}

extension OptionsTests {
    func testAuditImageRecipes() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let file=root.appendingPathComponent("input.png")
        let ctx=try PictureTools.canvas(320,240)
        ctx.setFillColor(CGColor(gray:0.45,alpha:1));ctx.fill(CGRect(x:0,y:0,width:320,height:240))
        ctx.setFillColor(CGColor(gray:1,alpha:1));ctx.fillEllipse(in:CGRect(x:20,y:50,width:60,height:120))
        try ImageEngine.write(XCTUnwrap(ctx.makeImage()),to:file,format:"png",quality:1)
        XCTAssertTrue(Set(ImageRecipe.ids).isSubset(of:Set(ToolEntry.all.map(\.id))))
        for id in ImageRecipe.ids.sorted() {
            do {
                let recipe=ImageRecipe(id:id)
                let dest=root.appendingPathComponent("sample-\(id)."+recipe.format)
                try recipe.render(file,to:dest)
                let image=try ImageEngine.load(dest)
                XCTAssertGreaterThan(image.width,0)
                XCTAssertGreaterThan(image.height,0)
                print("IMAGE SAMPLE",id)
            } catch {XCTFail("Image recipe \(id): \(error)")}
        }
    }

    func testAuditTextOutputs() throws {
        let cases:[(Int,String,String)] = [
            (206,"YQ==","a"),(207,"a","YQ=="),(209,"hello world","helloWorld"),
            (213,"hello world","HELLO_WORLD"),(224,"hello world","hello.world"),
            (227,"hello world","hello-world"),(251,"hello world","hello-world"),
            (261,"hello world","HelloWorld"),(262,"hello world","hello/world"),
            (278,"hello world","hello-world"),(279,"hello world","hello_world"),
            (496,"hello world","#hello #world"),(234,"A","41"),(237,"&lt;","<"),(238,"<","&lt;"),
            (254,"ABC","abc"),(277,"HELLO","Hello"),(292,"hello world","Hello World"),
            (293,"A","U+0041  LATIN CAPITAL LETTER A"),(296,"abc","ABC"),(298,"a%20b","a b"),(299,"a b","a%20b"),
            (306,"a b","a·b"),(308,"<sample/>","Valid XML"),(312,"hello world","Hello World"),
            (318,"Test a@example.org","a@example.org"),(319,"Test #a","#a"),(320,"Test @a","@a"),
            (321,"Cost 12.50","12.50"),(322,"Tel +1234567890","+1234567890"),
            (323,"See https://example.org","https://example.org"),(329,"a\nb","2"),
            (330,"a\nb","1. a\n2. b"),(334," a \n b ","a\nb"),(335,"[a](url)","url"),
            (339,"a\n\nb","2"),(341,"a\na","a"),(342,"a\n\nb","a\nb"),(343,"a  b","a b"),
            (345,"a\nb","b\na"),(346,"A! B?","2"),(349,"“hello”","\"hello\""),
            (350,"b\na","a\nb"),(352,"<b>a</b>","a"),(354,"a  b","a b"),(357," a ","a"),(495,"a  b","a b")]
        for (id,input,expected) in cases {
            let result=try TextTools.run(id,input,"")
            XCTAssertEqual(result,expected,"Tool \(id)")
            if result==expected {print("TEXT SAMPLE",id)}
        }
    }
}

extension OptionsTests {
    func testDockPersistenceAndInputCoverage() async throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName:name))
        defer { defaults.removePersistentDomain(forName:name) }
        let settings = SettingsStore(defaults:defaults)
        for visible in [false,true,false] {
            settings.showInDock = visible
            XCTAssertEqual(SettingsStore(defaults:defaults).showInDock,visible)
            XCTAssertTrue(settings.wheel.menu)
        }
        XCTAssertEqual(ToolEntry.all.count,608)
        for t in ToolEntry.all {
            XCTAssertFalse(t.acceptedInput.isEmpty)
            print("INPUTBAR",t.id,t.acceptedInput)
            fflush(stdout)
        }
    }

    func testCatalogProbe() async throws {
        guard let path=ProcessInfo.processInfo.environment["MIRACLE_PROBE"] else {throw XCTSkip("Set MIRACLE_PROBE to the generated formats directory")}
        let source=URL(fileURLWithPath:path)
        let filter=Set((ProcessInfo.processInfo.environment["PROBE_IDS"] ?? "").split(separator:",").compactMap{Int($0)})
        let catalogIDs = Set(ToolEntry.all.map(\.id))
        XCTAssertTrue(filter.isSubset(of:catalogIDs),"Unknown tool IDs in probe selection")
        var visited = Set<Int>()
        defer { XCTAssertEqual(visited,filter.isEmpty ? catalogIDs : filter) }
        for t in ToolEntry.all.sorted(by:{$0.id<$1.id}) where filter.isEmpty || filter.contains(t.id) {
            XCTAssertTrue(visited.insert(t.id).inserted,"Duplicate catalog ID")
            let n=t.id
            do {
                let evidence=try await probeTool(t,source)
                print("PROBE",n,"OUTPUT",evidence)
            } catch {
                // Separate suites verify recipes, capture devices, TeX and keyboard input.
                let delegated = ImageRecipe.ids.contains(n) || [98,118,253,543,551,553,640].contains(n)
                if !delegated { XCTFail("Unexpected probe failure for \(n): \(error)") }
                print("PROBE",n,"REVIEW",error.localizedDescription.prefix(140))
            }
            fflush(stdout)
        }
    }

    private func probeTool(_ t:ToolEntry,_ source:URL) async throws -> String {
        let n=t.id
        let fm=FileManager.default
        let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        defer {try? fm.removeItem(at:root)}
        if MathTools.hints[n] != nil {
            let result=try MathTools.run(n,"6 8 2 4","")
            guard !result.isEmpty else {throw AppError.input("empty")}
            return "calculator"
        }
        if BillDraft.ids.contains(n) {
            var bill=BillDraft()
            bill.rows=[.init(label:"Design",quantity:"2",rate:"125")]
            let output=root.appendingPathComponent("form.pdf")
            try DocumentEngine.render(bill.document(t),to:output)
            guard PDFDocument(url:output)?.string?.contains("Design")==true else {throw AppError.input("missing entry")}
            return "form PDF readback"
        }
        if SocialCanvas.ids.contains(n) {
            let canvas=SocialCanvas(selected:n,round:n==502,initial:nil)
            guard let image=ImageRenderer(content:canvas.artwork).cgImage,image.width>0 else {throw AppError.input("render")}
            return "canvas render"
        }
        if [460,469,525,532,534].contains(n) {
            let wav=root.appendingPathComponent("tone.wav")
            try AudioLab.tone(n,n==532 ? "123":n==469 ? "pink":"440 450 1",wav)
            guard try Data(contentsOf:wav).count>44 else {throw AppError.input("empty tone")}
            return "tone WAV"
        }
        if [7,65,68,71,78,211,260,367].contains(n) {
            guard ImageRenderer(content:CreativeDesk(tool:t).artwork).cgImage != nil else {throw AppError.input("no artwork")}
            return "artwork render"
        }
        if [411,463].contains(n) {
            let result=try RetailCode.render(n==411 ? "400638133393":"03600029145",upc:n==463)
            guard result.0.width>0 else {throw AppError.input("barcode")}
            return "barcode render"
        }
        if [69,398,404,435,470].contains(n) {
            let data=[404:"Example\n123456\nhello@example.com",470:"Example\nSampleOnly"][n] ?? "Miracle"
            let image=try CreativeDesk(tool:t).generatedImage(data)
            guard image.width>0,image.height>0 else {throw AppError.input("empty code")}
            return "generated image"
        }
        if n==333 || n==336 {
            guard String(CreativeDesk.markdown("##**Sample**").characters)=="Sample" else {throw AppError.input("markdown")}
            return "Markdown parser"
        }
        if [405,426,432,455].contains(n) {
            let sample=n==405 ? "1970-01-01T00:01:00Z":"60"
            guard let (seconds,up)=LiveDesk.timerSettings(n,sample,now:Date(timeIntervalSince1970:0)),seconds==(n==432 ? 3600:60),up==[426,455].contains(n) else {throw AppError.input("timing")}
            return "timer settings only"
        }
        if n==212 {
            guard Color(rgb:0x224466).rgb==0x224466 else {throw AppError.input("colour roundtrip")}
            return "colour value only"
        }
        if n==220 {
            guard ImageRenderer(content:SourceDesk(tex:false).sample(["font-size":"22px","color":"#223344"])).cgImage != nil else {throw AppError.input("CSS preview")}
            return "CSS sample render"
        }
        if [134,145].contains(n) {
            let doc=try XCTUnwrap(PDFDocument(url:source.appendingPathComponent("sample.pdf")))
            let host=NSHostingView(rootView:PDFPane(document:doc,presentation:n==134))
            host.frame=CGRect(x:0,y:0,width:640,height:480);host.layoutSubtreeIfNeeded()
            guard doc.pageCount>0 else {throw AppError.input("PDF pane")}
            return "PDF pane with sample · layout only"
        }
        if [42,58].contains(n) {
            let desk=CreativeDesk(tool:t)
            let image=try XCTUnwrap(NSImage(contentsOf:source.appendingPathComponent("sample.png")))
            let host=NSHostingView(rootView:desk.viewer(.constant(image)))
            host.frame=CGRect(x:0,y:0,width:640,height:480);host.layoutSubtreeIfNeeded()
            return "image pane with sample · layout only"
        }
        if n==378 {
            let image=try ImageEngine.load(source.appendingPathComponent("sample.svg"))
            guard image.width>0 else {throw AppError.input("SVG")}
            return "SVG decode"
        }
        if CaptureDesk.ids.contains(n) || CreativeDesk.ids.contains(n) || LiveDesk.ids.contains(n) || n==118 {throw AppError.input("interactive or device")}
        if ImageRecipe.ids.contains(n) {throw AppError.input("see recipe tests")}
        if !FileTools.ids.contains(n) && PagePlan.modes[n]==nil {
            let csv="name,qty\nAda,12\nBen,14\nAda,12"
            let json="{\"name\":\"Ada\",\"qty\":12}"
            let svg="<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"30\" height=\"20\"><rect width=\"10\" height=\"10\"/></svg>"
            let password="MiracleSampleOnly1234567890123456789"
            let specific:[Int:(String,String)]=[
                187:("\"Hello\"",""),318:("test@example.com",""),320:("@example",""),210:("755",""),214:("#123456 #ffffff",""),221:("curl https://example.com",""),229:("https://github.com/example/repo",""),246:("192.0.2.1 192.0.2.8",""),247:("2001:db8::/64",""),250:(json,password),259:("42","10"),275:("1.2.3","patch"),276:("1.2.3",""),285:("192.0.2.0/24",""),286:("192.0.2.0/24","26"),303:("utm_source=test","https://example.com"),317:("Hello",password),335:("[Hello](https://example.com)",""),458:("2024-01-01T00:00:00Z","Asia/Kolkata"),461:("10 m cm",""),652:("A=1\n---\nA=2",""),659:("type Query { title: String }",""),660:("message Example { string title = 1; }",""),661:(#"{"paths":{"/example":{"get":{}}}}"#,"")]
            if n==315 || n==249 || n==518 {
                let token=try TextTools.run(n==315 ? 317:250,n==315 ? "Hello":json,password)
                let value=try EditorOptions(n).process(n,token,password)
                guard !value.isEmpty,n != 315 || value=="Hello" else {throw AppError.input("roundtrip")}
                return "generated sample readback"
            }
            if let pair=specific[n],let out=try? EditorOptions(n).process(n,pair.0,pair.1),!out.isEmpty {return "tool-specific text sample"}
            let values=[("Hello world\nHello world\nMiracle","world"),(csv,"name"),(json,"name"),("["+json+"]","items"),("2024-01-01","2024-01-05"),("https://example.com/path?q=1",""),("12","2"),("#112233","#ffffff"),("SGVsbG8=",""),(svg,""),("body { color: red; }",""),("2024-01-01T00:00:00Z",""),("JBSWY3DPEHPK3PXP",""),("const x = 1;",""),("1\n00:00:00,000 --> 00:00:01,000\nHello","vtt"),("","")]
            for (index,pair) in values.enumerated() {
                if let out=try? EditorOptions(n).process(n,pair.0,pair.1), !out.isEmpty {return "editor fixture \(index) · \(out.utf8.count) bytes"}
            }
            throw AppError.input("specific input needed")
        }
        var ext = t.category=="PDF" ? "pdf" : "png"
        if t.acceptedInput.hasPrefix("Video") {ext="mp4"}
        if n==642 || t.acceptedInput.hasPrefix("Audio") {ext="wav"}
        let types=[29:"pdf",184:"json",117:"html",600:"pdf",5:"avif",6:"avif",17:"bmp",33:"gif",35:"gif",39:"heic",62:"jpg",63:"jpg",72:"pdf",96:"svg",99:"webp",100:"webp",113:"xlsx",119:"md",147:"pptx",160:"txt",162:"docx",171:"csv",173:"csv",199:"tsv",381:"zip",392:"zip",613:"tiff",619:"xlsx",641:"gif"]
        ext=types[n] ?? ext
        if (601...606).contains(n) {ext="pdf"}
        if (614...618).contains(n) {ext="csv"}
        if n==630 {ext="sqlite"}
        if n==631 {ext="pem"}
        if n==125 || n==637 {ext="pdf"}
        if n==636 || n==638 {ext="txt"}
        if n==639 {ext="aiff"}
        let file=root.appendingPathComponent("a."+ext)
        if [125,607,639].contains(n) {
            try fm.copyItem(at:source.appendingPathComponent(n==125 ? "attachment.pdf":n==607 ? "subject.png":"speech.aiff"),to:file)
        } else if n==630 {
            var db:OpaquePointer?
            guard sqlite3_open(file.path,&db)==SQLITE_OK else {throw AppError.input("SQLite")}
            sqlite3_exec(db,"CREATE TABLE sample(name TEXT);INSERT INTO sample VALUES('Hello');",nil,nil,nil)
            sqlite3_close(db)
        } else if n==184 || n==117 {
            try (n==184 ? "[{\"name\":\"Ada\"}]" : "<p>Hello</p>").write(to:file,atomically:true,encoding:.utf8)
        } else {try fm.copyItem(at:source.appendingPathComponent("sample."+ext),to:file)}
        if n != 125,ext=="pdf",let pdf=PDFDocument(url:file),let page=pdf.page(at:0)?.copy() as? PDFPage {pdf.insert(page,at:1);_ = pdf.write(to:file)}
        if [420,609].contains(n),let qr=CIFilter(name:"CIQRCodeGenerator",parameters:["inputMessage":Data("Miracle".utf8)])?.outputImage {
            let scaled=qr.transformed(by:CGAffineTransform(scaleX:12,y:12))
            let bitmap=try XCTUnwrap(CIContext().createCGImage(scaled,from:scaled.extent))
            try ImageEngine.write(bitmap,to:file,format:"png",quality:1)
        }
        if n==29 {
            let doc=PDFDocument()
            doc.insert(try XCTUnwrap(PDFPage(image:try XCTUnwrap(NSImage(contentsOf:source.appendingPathComponent("sample.png"))))),at:0)
            _=doc.write(to:file)
        }
        if n==602,let doc=PDFDocument(url:file),let page=doc.page(at:0) {
            let field=PDFAnnotation(bounds:CGRect(x:40,y:50,width:160,height:30),forType:.widget,withProperties:nil)
            field.widgetFieldType = .text;field.fieldName="Name";page.addAnnotation(field);_ = doc.write(to:file)
        }
        var inputs=[file]
        if n==383 {
            let enc=try XCTUnwrap(ToolEntry.all.first{$0.id==385})
            inputs=try await JobQueue(journalRoot:root.appendingPathComponent("journal")).run(option:FileTools.action(enc,format:""),inputs:[file],parameters:JobParameters(secret:"Sample12345678!")){_ in}
        }
        if [390,620,621,622].contains(n) {
            let dir=root.appendingPathComponent("folder")
            try fm.createDirectory(at:dir.appendingPathComponent("empty"),withIntermediateDirectories:true)
            try fm.moveItem(at:file,to:dir.appendingPathComponent("photo.png"));inputs=[dir]
        }
        if n==634 {
            let lut=root.appendingPathComponent("identity.cube")
            try "LUT_3D_SIZE 2\n0 0 0\n1 0 0\n0 1 0\n1 1 0\n0 0 1\n1 0 1\n0 1 1\n1 1 1".write(to:lut,atomically:true,encoding:.utf8)
            inputs.append(lut)
        }
        if [24,34,41,93,94,95,108,120,121,384,386,521,535,604,612,616,624,626,642].contains(n) {
            let other=root.appendingPathComponent("b."+ext)
            try fm.copyItem(at:file,to:other);inputs.append(other)
        }
        let params=[637:"What name appears in the sample?",638:"en es",15:"1 1 20 20",83:"255 0 0 20",84:"10 10 10 10",107:"|SampleNewPassword",124:"Test",128:"25 50 Test",138:"reverse",149:"10 20 30 40",155:"SampleNewPassword",158:"Example",529:"1.5",531:"0 0 64 48",540:"64 48",542:"90",602:"Name=Test",621:"type",615:"Miracle",616:"Miracle",633:"0 0 90 0 90 60 0 60",635:"hello",643:"Example|Test",54:"2 2",67:"Sample",102:"Test",105:"Test",130:"Test",605:"1",608:"2",611:"80 80",617:"Miracle,42",623:"1",701:"1",702:"0 0 30 30",703:"0.1 0.5"]
        var p=JobParameters(secret:"Sample12345678!",duration:0.5,toolValue:params[n] ?? "")
        if n==610 {p.toolValue=SHA256.hash(data:try Data(contentsOf:file)).map{String(format:"%02x",$0)}.joined()}
        if PagePlan.modes[n] != nil {
            var plan=PagePlan(n);plan.ranges[file]="1";p.pagePlan=plan
        }
        let action=FileTools.action(t,format:FileTools.choices[n]?.first ?? "png")
        let outputs=try await JobQueue(journalRoot:root.appendingPathComponent("journal")).run(option:action,inputs:inputs,parameters:p){_ in}
        if let dir=outputs.first,(try dir.resourceValues(forKeys:[.isDirectoryKey]).isDirectory)==true, !inputs.contains(dir),let items=fm.enumerator(at:dir,includingPropertiesForKeys:[.fileSizeKey]),items.contains(where:{ item in
            guard let url=item as? URL,!url.hasDirectoryPath else {return false}
            return ((try? url.resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0)>0
        }) {return "folder with content"}
        guard let out=outputs.first, !inputs.contains(out), (try out.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0)>0 else {throw AppError.input("missing output")}
        if n==57 {
            let original=try ImageEngine.load(file)
            let side=min(256,max(original.width,original.height))
            guard let icon=NSImage(contentsOf:out),icon.size.width==CGFloat(side),icon.size.height==CGFloat(side) else {throw AppError.input("ICO decode")}
        }
        if out.pathExtension=="pdf" && (PDFDocument(url:out)?.pageCount ?? 0)==0 {throw AppError.input("invalid PDF")}
        if ["png","jpg","jpeg","tiff","gif"].contains(out.pathExtension), NSImage(contentsOf:out)==nil {throw AppError.input("invalid image")}
        return "queue \(ext) -> \(out.pathExtension)"
    }
}

extension OptionsTests {
    func testAllToolCards() async throws {
        _ = NSApplication.shared
        AppDelegate.registerFonts()
        let entries=ToolEntry.all
        XCTAssertEqual(entries.count,608)
        for entry in entries {
            try autoreleasepool {
                let card=ToolCard(entry:entry,pinned:false,open:{},pin:{})
                    .frame(width:307).environment(\.colorScheme,.dark)
                let bitmap=try XCTUnwrap(ImageRenderer(content:card).cgImage,entry.title)
                XCTAssertEqual(bitmap.width,307)
                XCTAssertEqual(bitmap.height,264)
            }
        }
        if let output=ProcessInfo.processInfo.environment["CARD_PREVIEW"] {
            let sample=[9,1,158,435,326].compactMap{ id in entries.first{$0.id==id} }
            let grid=LazyVGrid(columns:ToolCard.columns,spacing:14) {
                ForEach(sample) { entry in ToolCard(entry:entry,pinned:false,open:{},pin:{}) }
            }.frame(width:950).padding(2).background(Color(rgb:0x060710)).environment(\.colorScheme,.dark)
            let renderer=ImageRenderer(content:grid)
            renderer.scale=2
            let bitmap=try XCTUnwrap(renderer.cgImage)
            try ImageEngine.write(bitmap,to:URL(fileURLWithPath:output),format:"png",quality:1)
        }
    }
}
