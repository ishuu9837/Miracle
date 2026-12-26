import PDFKit

enum PageTools {
    static let ids:Set<Int> = [102,103,104,105,106,107,108,110,111,112,114,115,116,120,123,130,131,132,133,136,139,144,146,150,153,154,156,161]
    static func run(_ n:Int,_ file:URL,_ files:[URL],_ value:String,_ target:URL) throws -> URL {
        guard let doc = PDFDocument(url:file) else {throw AppError.input("Select a PDF.")}
        let passwords = value.components(separatedBy:"|")
        if doc.isLocked {
            guard [107,161].contains(n),!value.isEmpty,doc.unlock(withPassword:passwords[0]) else {throw AppError.input("Enter the current password.")}
        }
        let count = doc.pageCount
        guard count>0 else {throw AppError.input("Empty PDF.")}
        let url = target.appendingPathExtension("pdf")
        func report(_ s:String) throws -> URL {
            let dest = target.appendingPathExtension(n == 139 ? "html" : "txt")
            try s.write(to:dest,atomically:true,encoding:.utf8);return dest
        }
        switch n {
        case 108:
            guard files.count==2 else {throw AppError.input("Choose two PDFs to compare their text.")}
            let other = try PDFEngine.open(files[1])
            let changes = (0..<max(count,other.pageCount)).filter { i in
                i>=count || i>=other.pageCount || doc.page(at:i)?.string != other.page(at:i)?.string
            }
            return try report("Pages with different extracted text or page count: "+changes.map{String($0+1)}.joined(separator:", "))
        case 131:return try report(String(describing:doc.documentAttributes ?? [:]))
        case 132:return try report("\(count) pages")
        case 133:return try report((0..<count).compactMap { i -> String? in
            guard let bounds = doc.page(at:i)?.bounds(for:.mediaBox) else { return nil }
            return "\(i+1) · \(bounds.width) × \(bounds.height) pt · "+(bounds.width>bounds.height ? "Landscape" : "Portrait")
        }.joined(separator:"\n"))
        case 136:return try report("Bytes: \(try file.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0)\nPages: \(count)\nImages and fonts included in total")
        case 139:return try report(MarkupEngine.html(try PDFExportEngine.texts(doc).joined(separator:"\n")))
        case 144:return try report("PDF \(doc.majorVersion).\(doc.minorVersion)")
        case 146:return try report("\((doc.string ?? "").split(whereSeparator:{$0.isWhitespace}).count) words")
        default:break
        }
        let result = PDFDocument()
        var order = Array(0..<count)
        if [111,112,115,123,150,153].contains(n) {
            var pages:[Int] = []
            for part in value.split(separator:",") {
                let a = part.split(separator:"-",omittingEmptySubsequences:false).compactMap { Int($0.trimmingCharacters(in:.whitespaces)) }
                guard let first = a.first, let last = a.last,first>=1,first<=last,last<=count,last-first<10000,pages.count+last-first<10000 else {throw AppError.input("Invalid page range.")}
                pages += Array(first-1..<last)
            }
            guard !pages.isEmpty else {throw AppError.input("Enter pages.")}
            let chosen = Set(pages)
            if n == 112 {order = order.flatMap { chosen.contains($0) ? [$0,$0] : [$0] }}
            else if n == 111 || n == 150 {order.removeAll {chosen.contains($0)}}
            else {order = pages}
        }
        if n == 114 {order = order.filter {($0+1).isMultiple(of:2) == (value.lowercased() == "even")}}
        if n == 156 {order.reverse()}
        if n == 120 {
            guard files.count == 2 else {throw AppError.input("Choose front and back scans.")}
            let second = try PDFEngine.open(files[1])
            for i in 0..<max(count,second.pageCount) {
                if i<count,let page = doc.page(at:i) {result.insert(page,at:result.pageCount)}
                if i<second.pageCount,let page = second.page(at:i) {result.insert(page,at:result.pageCount)}
            }
        } else if [103,116,154].contains(n) {
            let nums = value.split(separator:" ").compactMap{Double($0)}
            guard let c = CGContext(url as CFURL,mediaBox:nil,nil) else {throw AppError.engine("Cannot create PDF.")}
            defer {c.closePDF()}
            for i in order {
                try Task.checkCancellation()
                guard let page = doc.page(at:i) else {throw AppError.input("Unreadable page.")}
                let source = page.bounds(for:.mediaBox)
                let margin = n == 103 ? (nums.first ?? 24) : 0
                let w = n == 154 && nums.count==2 ? nums[0] : source.width+2*margin
                let h = n == 154 && nums.count==2 ? nums[1] : source.height+2*margin
                guard w>0,h>0,w<30000,h<30000,margin>=0,source.width>0,source.height>0 else {throw AppError.input("Invalid dimensions.")}
                var box = CGRect(x:0,y:0,width:w,height:h)
                let data = Data(bytes:&box,count:MemoryLayout<CGRect>.size)
                c.beginPDFPage([kCGPDFContextMediaBox:data] as CFDictionary)
                let scale = min((w-2*margin)/source.width,(h-2*margin)/source.height)
                c.translateBy(x:(w-source.width*scale)/2,y:(h-source.height*scale)/2)
                c.scaleBy(x:scale,y:scale);c.translateBy(x:-source.minX,y:-source.minY)
                page.draw(with:.mediaBox,to:c);c.endPDFPage()
            }
            return url
        } else {
            for i in order {
                try Task.checkCancellation()
                guard let page = doc.page(at:i)?.copy() as? PDFPage else {throw AppError.input("Unreadable page.")}
                let box = page.bounds(for:.mediaBox)
                if n == 110 {
                    let margin = Double(value) ?? 18
                    guard margin>0,2*margin<min(box.width,box.height) else {throw AppError.input("Invalid inset.")}
                    page.setBounds(box.insetBy(dx:margin,dy:margin),for:.cropBox)
                }
                if [102,104,105,106,130].contains(n) {
                    let y = n == 105 ? box.midY : n == 130 ? box.maxY-42 : box.minY+12
                    let mark = PDFAnnotation(bounds:CGRect(x:box.minX+12,y:y,width:box.width-24,height:32),forType:.freeText,withProperties:nil)
                    mark.contents = value + (n == 102 ? Date().formatted(date:.numeric,time:.omitted) : n == 104 ? String(i+1) : n == 106 ? String(format:"%06d",i+1) : "")
                    mark.font = NSFont.systemFont(ofSize:n == 105 ? 24 : 12)
                    mark.fontColor = n == 105 ? .gray : .black
                    mark.color = .clear;mark.alignment = .center;page.addAnnotation(mark)
                }
                result.insert(page,at:result.pageCount)
            }
        }
        var settings:[PDFDocumentWriteOption:Any] = [:]
        if n == 107 {
            guard passwords.count == 2,passwords[1].count>=12 else {throw AppError.input("Use a new password of at least 12 characters.")}
            settings[.userPasswordOption] = passwords[1];settings[.ownerPasswordOption] = passwords[1]
        }
        guard result.pageCount>0,result.write(to:url,withOptions:settings) else {throw AppError.engine("No PDF pages could be saved.")}
        if n == 107 && PDFDocument(url:url)?.isLocked != true { throw AppError.engine("Password could not be applied.") }
        return url
    }
}
