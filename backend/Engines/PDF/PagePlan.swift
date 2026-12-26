import PDFKit

struct PagePlan:Sendable,Equatable {
    static let modes=[111:"Remove",112:"Duplicate",114:"Pick",115:"Pick",121:"Merge",123:"Arrange",150:"Remove",153:"Arrange",156:"Reverse",157:"Rotate",159:"Each"]
    var mode:String
    var ranges:[URL:String]=[:]
    var size=2,angle=90
    var archive=true
    init(_ id:Int) {mode=Self.modes[id] ?? "Pick"}
    static func pages(_ value:String,count:Int)throws->[Int] {
        let s=value.lowercased().filter{!$0.isWhitespace}
        guard count>0,count<=20000,s.count<=100000 else {throw AppError.input("Use 1–20,000 pages.")}
        var list=[Int]()
        for token in s.split(separator:",",omittingEmptySubsequences:false) {
            switch token {
            case "none":break
            case "all","":list.append(contentsOf:1...count)
            case "odd","even":list.append(contentsOf:stride(from:token=="odd" ? 1:2,through:count,by:2))
            default:
                let bounds=token.split(separator:"-",omittingEmptySubsequences:false)
                guard bounds.count<=2,let a=Int(bounds[0]),a>=1,a<=count else {throw AppError.input("Invalid page \(token). Use 1–\(count).")}
                let b=bounds.count==1 ? a:bounds[1].isEmpty ? count:Int(bounds[1]) ?? 0
                guard (1...count).contains(b) else {throw AppError.input("Invalid last page \(b).")}
                list.append(contentsOf:stride(from:a,through:b,by:b<a ? -1:1))
            }
            guard list.count<=20000 else {throw AppError.input("Select up to 20,000 pages.")}
        }
        return list
    }
    func groups(_ file:URL,count:Int)throws->[[Int]] {
        let raw=ranges[file] ?? ""
        let pages=try Self.pages(raw,count:count)
        let set=Set(pages)
        let all=Array(1...count)
        switch mode {
        case "Remove":return [all.filter{!set.contains($0)}]
        case "Duplicate":return [all.flatMap{set.contains($0) ? [$0,$0]:[$0]}]
        case "Rotate":return [all]
        case "Reverse":return [pages.reversed()]
        case "Each":return pages.map{[$0]}
        case "Every N":
            guard size>0,size<=20000 else {throw AppError.input("Choose a positive group size.")}
            return stride(from:0,to:pages.count,by:size).map{Array(pages[$0..<min($0+size,pages.count)])}
        case "Ranges":return try raw.components(separatedBy:",").map{try Self.pages($0,count:count)}
        default:return [pages]
        }
    }
    func write(_ inputs:[URL],root:URL)throws->[URL] {
        let folder=root.appendingPathComponent("Pages")
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let combined=PDFDocument()
        var urls=[URL]()
        func save(_ document:PDFDocument,_ name:String)throws {
            let url=folder.appendingPathComponent(name+".pdf")
            guard document.pageCount>0,document.write(to:url) else {throw AppError.input("Keep at least one page in each output.")}
            urls.append(url)
        }
        for (i,file) in inputs.enumerated() {
            let doc=try PDFEngine.open(file)
            let sets=try groups(file,count:doc.pageCount)
            let rotated=try Set(Self.pages(ranges[file] ?? "",count:doc.pageCount))
            guard !sets.isEmpty else {throw AppError.input("Choose pages to export.")}
            for (j,group) in sets.enumerated() {
                let result=mode=="Merge" ? combined:PDFDocument()
                for index in group {
                    try Task.checkCancellation()
                    guard let page=doc.page(at:index-1)?.copy() as? PDFPage else {throw AppError.input("Cannot copy page \(index).")}
                    if mode=="Rotate",rotated.contains(index) {page.rotation=(page.rotation+angle+360)%360}
                    result.insert(page,at:result.pageCount)
                }
                if mode != "Merge" {try save(result,"\(i+1)-"+file.deletingPathExtension().lastPathComponent+"-"+String(format:"%04d",j+1))}
            }
        }
        if mode=="Merge" {try save(combined,"merged")}
        if urls.count>1 && archive {
            let zip=root.appendingPathComponent("Pages.zip")
            try ArchiveEngine.zipDirectory(folder,to:zip)
            return [zip]
        }
        return urls
    }
}
