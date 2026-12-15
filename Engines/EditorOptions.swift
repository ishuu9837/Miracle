import Foundation
import CryptoKit

struct EditorOptions:Equatable,Sendable {
    static let csvIDs:Set<Int>=[167,168,169,170,175,196]
    static let jsonIDs:Set<Int>=[179,180,182,183,189,190]
    static let specific=csvIDs.union(jsonIDs).union([232,304,313,326,340,341,350,353,356,514,515,516,517])
    var action="",separator="Comma",indent="2 spaces",search="",replace="",column="",rename="",key=""
    var idKind="UUID v4",encoding="Base64"
    var sorted=false,lines=false,trim=false,dedup=false,empty=false,quote=false,crlf=false
    var descending=false,fold=false,regex=false,whole=false,addresses=true,phones=true,cards=true
    var uppercase=false,plain=false,braces=false
    var count=1,length=21,speed=220
    init(_ id:Int) {
        action=[167:"Clean",175:"Duplicates",196:"Sort",179:"Format",180:"Minify",182:"Format",183:"Format",189:"Validate",190:"Explore",232:"Hashes"][id] ?? "Format"
        sorted=id==182
        trim=id==167;dedup=id==167;empty=id==167
        if id==168 {separator="Semicolon"}
        if id==515 {length=6}
        if [514,516,517].contains(id) {length=32}
        if id==517 {encoding="Hex"}
    }
    func process(_ id:Int,_ input:String,_ extra:String="")throws->String {
        guard input.utf8.count<=4000000 else {throw AppError.input("Use up to 4 MB of text.")}
        if Self.jsonIDs.contains(id) {return try json(input)}
        if Self.csvIDs.contains(id) {return try csv(input)}
        switch id {
        case 304:
            if idKind=="Inspect" {
                guard let uuid=UUID(uuidString:input.trimmingCharacters(in:.whitespacesAndNewlines)) else {throw AppError.input("Enter a hyphenated UUID.")}
                return "\(uuid.uuidString)\nVersion \(uuid.uuid.6 >> 4)"
            }
            return (0..<min(10000,max(count,1))).map{_ in
                if idKind=="Nano ID" {
                    let alphabet=Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-")
                    return String((0..<max(4,min(64,length))).map{_ in alphabet[Int.random(in:0..<64)]})
                }
                var value=UUID().uuidString.lowercased()
                if idKind=="UUID v7" {
                    let stamp=String(format:"%012llx",UInt64(Date().timeIntervalSince1970*1000))
                    value=String(stamp.prefix(8))+"-"+String(stamp.suffix(4))+"-7"+String(value.dropFirst(15))
                }
                if uppercase {value=value.uppercased()}
                if plain {value=value.replacingOccurrences(of:"-",with:"")}
                return braces ? "{"+value+"}":value
            }.joined(separator:"\n")
        case 514,515,516,517:
            if id==514 || id==515 {return try TextTools.run(id,String(length),"")}
            let bytes=Data((0..<min(4096,max(1,length))).map{_ in UInt8.random(in:0...255)})
            if encoding=="Hex" {return bytes.map{String(format:"%02x",$0)}.joined()}
            let base=bytes.base64EncodedString()
            return encoding=="Base64" ? base:base.replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"=",with:"")
        case 232:
            if action=="Hashes" {return try TextTools.run(232,input,"")}
            guard !key.isEmpty else {throw AppError.input("Enter the HMAC key.")}
            let data=Data(input.utf8),secret=SymmetricKey(data:Data(key.utf8))
            let bytes:Data
            switch action {
            case "HMAC SHA-512":bytes=Data(HMAC<SHA512>.authenticationCode(for:data,using:secret))
            case "HMAC SHA-384":bytes=Data(HMAC<SHA384>.authenticationCode(for:data,using:secret))
            default:bytes=Data(HMAC<SHA256>.authenticationCode(for:data,using:secret))
            }
            return bytes.map{String(format:"%02x",$0)}.joined()
        case 313:return "\(input.count) characters\n\(input.filter{!$0.isWhitespace}.count) excluding whitespace\n\(input.utf8.count) UTF-8 bytes"
        case 340,353:
            let n=input.split(whereSeparator:\.isWhitespace).count
            let read=Int(ceil(Double(n)*60/Double(max(speed,1)))),speak=Int(ceil(Double(n)*60/140))
            let prefix=id==353 ? try TextTools.run(353,input,"")+"\n"+TextTools.run(346,input,"")+" sentences\n"+TextTools.run(339,input,"")+" paragraphs\n":""
            return prefix+"Reading  \(read/60)m \(read%60)s\nSpeaking  \(speak/60)m \(speak%60)s"
        case 341,350:
            let rows=input.components(separatedBy:"\n").map{trim ? $0.trimmingCharacters(in:.whitespaces):$0}
            var seen=Set<String>()
            if id==341 {return rows.filter{seen.insert(fold ? $0.lowercased():$0).inserted}.joined(separator:"\n")}
            return rows.sorted{a,b in a.localizedStandardCompare(b)==(descending ? .orderedDescending:.orderedAscending)}.joined(separator:"\n")
        case 326:return try replacement(input)
        case 356:
            var result=input
            for (enabled,pattern) in [(addresses,#"[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}"#),(cards,#"\b(?:\d[ -]?){12,18}\d\b"#),(phones,#"\+?\d[\d ()-]{6,}\d"#)] where enabled {
                result=result.replacingOccurrences(of:pattern,with:"████",options:.regularExpression)
            }
            for name in search.split(separator:",").map({$0.trimmingCharacters(in:.whitespaces)}) where !name.isEmpty {
                result=result.replacingOccurrences(of:name,with:"████",options:.caseInsensitive)
            }
            return result
        default:return try TextTools.run(id,input,extra)
        }
    }
    private func replacement(_ text:String)throws->String {
        guard !search.isEmpty else {return text}
        let pattern=regex ? search:NSRegularExpression.escapedPattern(for:search)
        let rx=try NSRegularExpression(pattern:whole ? "^(?:"+pattern+")$":pattern,options:fold ? [.caseInsensitive]:[])
        let range=NSRange(text.startIndex...,in:text)
        let template=regex ? replace:NSRegularExpression.escapedTemplate(for:replace)
        var output="",offset=text.startIndex
        var overflow=false
        rx.enumerateMatches(in:text,range:range){match,_,stop in
            guard let match,let r=Range(match.range,in:text) else {return}
            output+=text[offset..<r.lowerBound]
            output+=rx.replacementString(for:match,in:text,offset:0,template:template)
            offset=r.upperBound
            if output.utf8.count>8000000 {overflow=true;stop.pointee=true}
        }
        guard !overflow else {throw AppError.input("Reduce replacement size.")}
        return output+text[offset...]
    }
    private func json(_ text:String)throws->String {
        let items=lines ? text.split(whereSeparator:\.isNewline).map(String.init):[text]
        guard !items.isEmpty else {throw AppError.input("Enter JSON.")}
        return try items.enumerated().map{index,part in
            let obj:Any
            do {obj=try JSONSerialization.jsonObject(with:Data(part.utf8),options:.fragmentsAllowed)}
            catch {
                let reason=(error as NSError).userInfo[NSDebugDescriptionErrorKey] as? String ?? error.localizedDescription
                throw AppError.input((lines ? "Record \(index+1). ":"")+reason)
            }
            if action=="Validate" {return "Valid JSON"}
            if action=="Explore" && !search.isEmpty {return try TextTools.run(191,part,search)}
            if action=="Convert" {return try TextTools.run(178,part,"")}
            var opts:JSONSerialization.WritingOptions=[.fragmentsAllowed,.withoutEscapingSlashes]
            if sorted {opts.insert(.sortedKeys)}
            if action != "Minify" {opts.insert(.prettyPrinted)}
            let raw=String(decoding:try JSONSerialization.data(withJSONObject:obj,options:opts),as:UTF8.self)
            if indent=="2 spaces" {return raw}
            return raw.components(separatedBy:"\n").map { row in
                let n=row.prefix(while:{$0==" "}).count
                return String(repeating:indent=="Tabs" ? "\t":"    ",count:n/2)+row.dropFirst(n)
            }.joined(separator:"\n")
        }.joined(separator:"\n")
    }
    private func csv(_ text:String)throws->String {
        var rows=try DataTools.parse(text,separator:",")
        guard !rows.isEmpty else {return ""}
        if trim {rows=rows.map{$0.map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}}}
        if empty {rows=rows.filter{!$0.allSatisfy(\.isEmpty)}}
        guard !rows.isEmpty else {return ""}
        var header=rows.removeFirst()
        let col=header.firstIndex(of:column)
        if !column.isEmpty && col==nil {throw AppError.input("Enter an exact column name.")}
        if let col,!rename.isEmpty {header[col]=rename}
        if action=="Clean" && !search.isEmpty {
            rows=try rows.map{row in try row.enumerated().map{i,v in col==nil || col==i ? try replacement(v):v}}
        } else if !search.isEmpty {
            rows=rows.filter{row in row.enumerated().contains{ i,v in (col==nil || col==i) && v.localizedCaseInsensitiveContains(search)}}
        }
        if dedup || action=="Duplicates" {
            var seen=Set<[String]>(),duplicates=Set<[String]>()
            rows=rows.filter{row in
                let fresh=seen.insert(row).inserted
                return action=="Duplicates" ? (!fresh && duplicates.insert(row).inserted):fresh
            }
        }
        if action=="Sort" {
            let i=col ?? 0
            rows.sort {a,b in
                let x=a.indices.contains(i) ? a[i]:"",y=b.indices.contains(i) ? b[i]:""
                return x.localizedStandardCompare(y)==(descending ? .orderedDescending:.orderedAscending)
            }
        }
        let delimiter:Character=separator=="Tab" ? "\t":separator=="Semicolon" ? ";":separator=="Pipe" ? "|":","
        return ([header]+rows).map{$0.map{DataTools.quote($0,separator:delimiter,force:quote)}.joined(separator:String(delimiter))}.joined(separator:crlf ? "\r\n":"\n")
    }
}
