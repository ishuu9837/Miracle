import Foundation
enum Tables {
    static let bad=AppError.input("Check column names, table shape and input size.")
    static func write(_ rows:[[String]],_ target:URL)throws->URL {
        guard !rows.isEmpty,rows.count<=100000,rows.allSatisfy({$0.count<=16384}) else {throw bad}
        let root=target.appendingPathExtension("package")
        defer {try? FileManager.default.removeItem(at:root)}
        func put(_ name:String,_ s:String)throws {
            let url=root.appendingPathComponent(name)
            try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
            try s.write(to:url,atomically:true,encoding:.utf8)
        }
        let rel="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let ns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        try put("[Content_Types].xml","<Types xmlns='http://schemas.openxmlformats.org/package/2006/content-types'><Default Extension='rels' ContentType='application/vnd.openxmlformats-package.relationships+xml'/><Override PartName='/xl/workbook.xml' ContentType='application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml'/><Override PartName='/xl/worksheets/sheet1.xml' ContentType='application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml'/></Types>")
        for (path,kind,to) in [("_rels/.rels","officeDocument","xl/workbook.xml"),("xl/_rels/workbook.xml.rels","worksheet","worksheets/sheet1.xml")] {
            try put(path,"<Relationships xmlns='http://schemas.openxmlformats.org/package/2006/relationships'><Relationship Id='rId1' Type='\(rel)/\(kind)' Target='\(to)'/></Relationships>")
        }
        try put("xl/workbook.xml","<workbook xmlns='\(ns)' xmlns:r='\(rel)'><sheets><sheet name='Data' sheetId='1' r:id='rId1'/></sheets></workbook>")
        var xml="<worksheet xmlns='\(ns)'><sheetData>"
        for (i,row) in rows.enumerated() {
            xml+="<row r='\(i+1)'>"
            for cell in row {
                guard cell.utf16.count<=32767 else {throw bad}
                xml+="<c t='inlineStr'><is><t xml:space='preserve'>\(MarkupEngine.escape(cell))</t></is></c>"
            }
            guard xml.utf8.count<64000000 else {throw bad}
            xml+="</row>"
        }
        try put("xl/worksheets/sheet1.xml",xml+"</sheetData></worksheet>")
        let output=target.appendingPathExtension("xlsx")
        try ArchiveEngine.zipDirectory(root,to:output)
        return output
    }
    static func read(_ url:URL)throws->[[String]] {
        let entries=try ArchiveEngine.readEntries(url)
        func nodes(_ data:Data,_ tag:String)throws->[XMLNode] {
            try XMLDocument(data:data,options:.nodeLoadExternalEntitiesNever).nodes(forXPath:"//*[local-name()='\(tag)']")
        }
        let strings=try entries["xl/sharedStrings.xml"].map {try nodes($0,"si").map{$0.stringValue ?? ""}} ?? []
        guard let data=entries["xl/worksheets/sheet1.xml"] else {throw bad}
        var result=[[String]](),count=0
        for row in try nodes(data,"row") {
            var fields=[String]()
            for case let c as XMLElement in row.children ?? [] where c.localName=="c" {
                if let ref=c.attribute(forName:"r")?.stringValue {
                    var column=0
                    for b in ref.utf8.prefix(while:{(65...90).contains($0)}) {column=column*26+Int(b)-64;guard column<=16384 else {throw bad}}
                    while fields.count+1<column {fields.append("")}
                }
                let val=c.children?.first(where:{$0.localName=="v" || $0.localName=="is"})?.stringValue ?? ""
                if c.attribute(forName:"t")?.stringValue=="s",let i=Int(val),strings.indices.contains(i) {fields.append(strings[i])}
                else {fields.append(val)}
            }
            count+=fields.count;guard count<2000000 else {throw bad}
            result.append(fields)
        }
        return result
    }
    static func run(_ n:Int,_ files:[URL],_ value:String,_ target:URL)throws->URL {
        func parse(_ f:URL)throws->[[String]] {
            let rows=try DataTools.parse(String(decoding:NativeTools.bounded(f),as:UTF8.self),separator:",")
            guard let first=rows.first,!first.isEmpty,rows.allSatisfy({$0.count==first.count}) else {throw bad}
            return rows
        }
        var rows=n==619 ? try read(files[0]):try parse(files[0])
        guard let header=rows.first else {throw bad}
        if n==614 {return try write(rows,target)}
        if n==618 {
            let url=target.appendingPathExtension("txt")
            let empty=rows.dropFirst().reduce(0){$0+$1.filter(\.isEmpty).count}
            try "Rows \(rows.count-1)\nColumns \(header.count)\nEmpty cells \(empty)".write(to:url,atomically:true,encoding:.utf8)
            return url
        }
        if n==615 || n==616 {
            guard let key=header.firstIndex(of:value) else {throw bad}
            if n==615 {
                var seen=Set<String>()
                rows=[header]+rows.dropFirst().filter{seen.insert($0[key]).inserted}
            } else {
                guard files.count==2 else {throw bad}
                let right=try parse(files[1])
                guard let j=right[0].firstIndex(of:value) else {throw bad}
                let map=Dictionary(grouping:right.dropFirst(),by:{$0[j]})
                var output=[header+right[0]]
                for row in rows.dropFirst() {
                    for other in map[row[key]] ?? [] {
                        guard output.count<200000 && output.count*output[0].count<2000000 else {throw bad}
                        output.append(row+other)
                    }
                }
                rows=output
            }
        } else if n==617 {
            let keys=value.components(separatedBy:",").map{$0.trimmingCharacters(in:.whitespaces)}
            guard keys.count==2,let x=header.firstIndex(of:keys[0]),let y=header.firstIndex(of:keys[1]) else {throw bad}
            let cols=Set(rows.dropFirst().map{$0[y]}).sorted()
            let by=Dictionary(grouping:rows.dropFirst(),by:{$0[x]})
            guard cols.count*by.count<1000000 else {throw bad}
            rows=[[keys[0]]+cols]
            for k in by.keys.sorted() {
                let counts=Dictionary(grouping:by[k] ?? [],by:{$0[y]})
                rows.append([k]+cols.map{String(counts[$0]?.count ?? 0)})
            }
        }
        let url=target.appendingPathExtension("csv")
        try rows.map{$0.map{DataTools.quote($0,separator:",")}.joined(separator:",")}.joined(separator:"\n").write(to:url,atomically:true,encoding:.utf8)
        return url
    }
}
