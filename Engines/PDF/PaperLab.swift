import PDFKit
import AppKit

enum PaperLab {
    static let info:[Int:String] = [
        29:"Extract page image objects (JPEG, JPEG 2000 and 8-bit RGB or grayscale). Inline images and masks are omitted.",
        125:"Export embedded name-tree files as numbered binary files. Check the manifest for original names.",
        113:"XLSX to text PDF, first worksheet, cached values only.",
        117:"HTML to a text PDF. Scripts, graphics and external resources are omitted.",
        122:"Two pages per landscape sheet.",
        124:"Text annotation on every page. Enter note text.",
        126:"Booklet imposition in duplex print order, padded to a multiple of four pages.",
        127:"List named page color space resources.",
        128:"Add visible text on every page. Enter x y followed by text, in PDF points.",
        129:"Inspect page font resources and base names.",
        135:"PNG of a single page. Enter a page number, starting at 1.",
        137:"List page dictionary entries.",
        138:"Choose rotate, reverse, duplicate, clean or flatten.",
        147:"PPTX slide text exported to a reflowed PDF. Layout and images are omitted.",
        149:"Black out a rectangle on every page and rasterize to a new image-only PDF. Enter x y width height in PDF points from bottom left. Verify before sharing.",
        152:"Remove watermark annotations only. Embedded page content is unchanged.",
        155:"Enter an owner password (12 characters minimum). Requests viewer restrictions on copying and printing.",
        158:"Type a name for a visible signature annotation. No digital certificate."
    ]
    static func run(_ n:Int,_ input:URL,_ text:String,_ target:URL)throws->URL {
        let out=target.appendingPathExtension("pdf")
        if n==29 || n==125 {return try PDFStreams.extract(input,target,images:n==29)}
        let bad=AppError.input("Check your source document and options.")
        if n==117 {
            let html=String(decoding:try NativeTools.bounded(input),as:UTF8.self)
            let content=html.replacingOccurrences(of:"(?is)<(script|style).*?</\\1>",with:"",options:.regularExpression)
            try DocumentEngine.render(TextTools.run(237,TextTools.run(352,content,""),""),to:out)
            return out
        }
        if [113,147].contains(n) {
            let entries=try ArchiveEngine.readEntries(input)
            var lines=[String]()
            if n==147 {
                for k in entries.keys.filter({$0.hasPrefix("ppt/slides/slide") && $0.hasSuffix(".xml")}).sorted(by:{$0.localizedStandardCompare($1) == .orderedAscending}) {
                    if let data=entries[k] { lines.append(try MarkupEngine.plainXML(data)) }
                }
            } else {
                func nodes(_ data:Data,_ tag:String)throws->[XMLNode] {
                    try XMLDocument(data:data,options:.nodeLoadExternalEntitiesNever).nodes(forXPath:"//*[local-name()='\(tag)']")
                }
                let strings=try entries["xl/sharedStrings.xml"].map { try nodes($0,"si").map{$0.stringValue ?? ""} } ?? []
                guard let data=entries["xl/worksheets/sheet1.xml"] else {throw bad}
                for row in try nodes(data,"row") {
                    let values = (row.children ?? []).compactMap { node -> String? in
                        guard let cell=node as? XMLElement else {return nil}
                        let value=cell.stringValue ?? ""
                        if cell.attribute(forName:"t")?.stringValue=="s",let i=Int(value),strings.indices.contains(i) {return strings[i]}
                        return value
                    }
                    lines.append(values.joined(separator:"    "))
                }
            }
            guard !lines.isEmpty else {throw bad};try DocumentEngine.render(lines.joined(separator:"\n"),to:out);return out
        }
        let doc=try PDFEngine.open(input)
        let count=doc.pageCount
        let tokens=text.split(separator:" ")
        if n==135 {
            guard let i=Int(text.isEmpty ? "1" : text),i>0,i<=count,let page=doc.page(at:i-1) else {throw bad}
            let png=target.appendingPathExtension("png")
            try ImageEngine.write(PDFEngine.render(page),to:png,format:"png",quality:1);return png
        }
        if [127,129,137].contains(n) {
            var result=[String]()
            for i in 0..<count {
                guard let dictionary=doc.page(at:i)?.pageRef?.dictionary else {continue}
                var resources:CGPDFDictionaryRef?,values:CGPDFDictionaryRef?
                if n==137 {values=dictionary}
                else if CGPDFDictionaryGetDictionary(dictionary,"Resources",&resources),let resources {
                    CGPDFDictionaryGetDictionary(resources,n==127 ? "ColorSpace" : "Font",&values)
                }
                var names=[String]()
                if let values {
                    CGPDFDictionaryApplyBlock(values,{key,obj,_ in
                        var name=String(cString:key)
                        var item:CGPDFDictionaryRef?,label:UnsafePointer<CChar>?
                        if CGPDFObjectGetValue(obj,.dictionary,&item),let item,CGPDFDictionaryGetName(item,"BaseFont",&label),let label {name+=" "+String(cString:label)}
                        names.append(name)
                        return true
                    },nil)
                }
                result.append("Page \(i+1): "+(names.isEmpty ? "No direct entries" : names.sorted().joined(separator:", ")))
            }
            let url=target.appendingPathExtension("txt")
            try result.joined(separator:"\n").write(to:url,atomically:true,encoding:.utf8);return url
        }
        if n==122 || n==126 {
            var box=CGRect(x:0,y:0,width:842,height:595)
            guard let ctx=CGContext(out as CFURL,mediaBox:&box,nil) else {throw bad}
            defer {ctx.closePDF()}
            let padded = n==122 ? (count+1)/2*2 : (count+3)/4*4
            for side in 0..<(padded/2) {
                try Task.checkCancellation()
                ctx.beginPDFPage(nil)
                let pair = n==122 ? [side*2,side*2+1] : side%2==0 ? [padded-1-side,side] : [side,padded-1-side]
                for (slot,i) in pair.enumerated() where i<count {
                    guard let page=doc.page(at:i)?.pageRef else {throw bad}
                    ctx.saveGState()
                    let area=CGRect(x:slot*421,y:0,width:421,height:595)
                    ctx.clip(to:area)
                    ctx.concatenate(page.getDrawingTransform(.mediaBox,rect:area,rotate:0,preserveAspectRatio:true))
                    ctx.drawPDFPage(page);ctx.restoreGState()
                }
                ctx.endPDFPage()
            }
            return out
        }
        if n==138 {
            let actions=["rotate":157,"reverse":156,"clean":151,"flatten":116,"duplicate":112]
            guard let action=actions[text.lowercased()] else {throw bad}
            if action==157 || action==151 {return try modify(doc,rotate:action==157,out:out)}
            return try PageTools.run(action,input,[input],"1-\(count)",target)
        }
        if n==149 {
            let numbers=tokens.compactMap{Double($0)}
            guard numbers.count==4,numbers.allSatisfy({$0.isFinite && $0>=0}),numbers[2]>0,numbers[3]>0 else {throw bad}
            let mask=CGRect(x:numbers[0],y:numbers[1],width:numbers[2],height:numbers[3])
            guard let writer=CGContext(out as CFURL,mediaBox:nil,nil) else {throw bad}
            defer {writer.closePDF()}
            for i in 0..<count {
                try Task.checkCancellation()
                guard let page=doc.page(at:i),page.rotation==0 else {throw AppError.input("Use unrotated pages.")}
                let bounds=page.bounds(for:.mediaBox)
                var box=CGRect(origin:.zero,size:bounds.size)
                guard box.contains(mask) else {throw bad}
                let img=try PDFEngine.render(page)
                let c=try PictureTools.canvas(img.width,img.height)
                c.scaleBy(x:CGFloat(img.width)/box.width,y:CGFloat(img.height)/box.height)
                c.draw(img,in:box);c.setFillColor(CGColor(gray:0,alpha:1));c.fill(mask.insetBy(dx:-1,dy:-1))
                guard let flat=c.makeImage() else {throw bad}
                let bytes=Data(bytes:&box,count:MemoryLayout<CGRect>.size)
                writer.beginPDFPage([kCGPDFContextMediaBox:bytes] as CFDictionary);writer.draw(flat,in:box);writer.endPDFPage()
            }
            return out
        }
        var settings=[PDFDocumentWriteOption:Any]()
        if n==155 {
            guard text.count>=12 else {throw bad}
            settings[.ownerPasswordOption]=text;settings[.userPasswordOption]=""
            settings[.accessPermissionsOption]=0
        } else {
            for i in 0..<count {
                guard let page=doc.page(at:i) else {throw bad}
                if n==152 {
                    for a in page.annotations where a.type?.lowercased().contains("watermark")==true {page.removeAnnotation(a)}
                    continue
                }
                guard !text.isEmpty else {throw bad}
                var x=36.0,y=36.0,label=text
                if n==128 {
                    guard tokens.count>=3,let a=Double(tokens[0]),let b=Double(tokens[1]),a.isFinite,b.isFinite else {throw bad}
                    x=a;y=b;label=tokens.dropFirst(2).joined(separator:" ")
                }
                let mark=PDFAnnotation(bounds:CGRect(x:x,y:y,width:300,height:44),forType:n==124 ? .text : .freeText,withProperties:nil)
                mark.contents=label
                if n != 124 {mark.color = .clear;mark.font=NSFont(name:n==158 ? "Snell Roundhand":"Helvetica",size:22) ?? .systemFont(ofSize:22);mark.fontColor = .black}
                page.addAnnotation(mark)
            }
        }
        guard doc.write(to:out,withOptions:settings) else {throw bad}
        return out
    }
    static func modify(_ pdf:PDFDocument,rotate:Bool,out:URL)throws->URL {
        if rotate {for i in 0..<pdf.pageCount {pdf.page(at:i)?.rotation+=90}}
        else {pdf.documentAttributes=[:]}
        guard pdf.write(to:out) else {throw AppError.engine("PDF could not be saved.")};return out
    }
}
