import Foundation
import CryptoKit

enum DeveloperLab {
    static func run(_ n:Int,_ s:String,_ extra:String)throws->String {
        let lines=s.components(separatedBy:.newlines)
        let bad=AppError.input("Check the format and required options.")
        func quote(_ x:String)throws->String {String(decoding:try JSONEncoder().encode(x),as:UTF8.self)}
        switch n {
        case 650:
            let chars=Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
            var ms=Int(Date().timeIntervalSince1970*1000)
            var output=""
            for _ in 0..<10 {output.insert(chars[ms%32],at:output.startIndex);ms/=32}
            return output+String((0..<16).map{_ in chars[Int.random(in:0..<32)]})
        case 651:
            guard !extra.isEmpty else {throw bad}
            return HMAC<SHA256>.authenticationCode(for:Data(s.utf8),using:SymmetricKey(data:Data(extra.utf8))).map{String(format:"%02x",$0)}.joined()
        case 652:
            let halves=s.replacingOccurrences(of:"\r\n",with:"\n").components(separatedBy:"\n---\n")
            guard halves.count==2 else {throw bad}
            func env(_ text:String)->[String:String] {
                var dict=[String:String]()
                for line in text.split(whereSeparator:\.isNewline) where !line.hasPrefix("#") {
                    let pair=line.split(separator:"=",maxSplits:1,omittingEmptySubsequences:false)
                    if pair.count==2 {dict[pair[0].trimmingCharacters(in:.whitespaces)]=String(pair[1])}
                }
                return dict
            }
            let a=env(halves[0]),b=env(halves[1])
            return Set(a.keys).union(b.keys).sorted().filter{a[$0] != b[$0]}.map{(a[$0]==nil ? "+ ":b[$0]==nil ? "- ":"~ ")+$0}.joined(separator:"\n")
        case 653:
            let commands=lines.map{$0.trimmingCharacters(in:.whitespaces).uppercased()}
            var report=[String]()
            if !commands.contains(where:{$0.hasPrefix("FROM ")}) {report.append("Missing FROM")}
            if !commands.contains(where:{$0.hasPrefix("USER ") && $0 != "USER ROOT"}) {report.append("No explicit non-root user")}
            for (i,line) in commands.enumerated() {
                if line.hasPrefix("FROM ") && line.contains(":LATEST") {report.append("Line \(i+1): pin the base image version")}
                if line.hasPrefix("ADD ") {report.append("Line \(i+1): consider COPY for local files")}
            }
            return report.isEmpty ? "No basic lint findings.":report.joined(separator:"\n")
        case 654...657,661:
            let json=try JSONSerialization.jsonObject(with:Data(s.utf8))
            func render(_ x:Any)throws->String {
                if let d=x as? [String:Any] {
                    let fields=try d.keys.sorted().map{ k -> String in
                        let value=try render(d[k]!)
                        return n==654 ? "<field><name>\(MarkupEngine.escape(k))</name>\(value)</field>" : try quote(k)+": "+value
                    }
                    return n==654 ? "<object>"+fields.joined()+"</object>":"{"+fields.joined(separator:", ")+"}"
                }
                if let a=x as? [Any] {
                    let list=try a.map(render)
                    return n==654 ? "<array>"+list.joined()+"</array>":"["+list.joined(separator:", ")+"]"
                }
                if let value=x as? String {return n==654 ? "<string>"+MarkupEngine.escape(value)+"</string>":try quote(value)}
                if x is NSNull {return n==654 ? "<null/>":"None"}
                guard let number=x as? NSNumber else {throw bad}
                if CFGetTypeID(number)==CFBooleanGetTypeID() {return n==654 ? "<boolean>\(number.boolValue)</boolean>":number.boolValue ? "True":"False"}
                return n==654 ? "<number>\(number)</number>":number.stringValue
            }
            if n==654 || n==655 {return try render(json)}
            guard let dict=json as? [String:Any] else {throw bad}
            if n==661 {
                guard let paths=dict["paths"] as? [String:[String:Any]] else {throw bad}
                return paths.keys.sorted().flatMap{ key in paths[key]!.keys.sorted().filter{["get","post","put","delete","patch","head","options","trace"].contains($0)}.map{$0.uppercased()+" "+key}}.joined(separator:"\n")
            }
            let swift=n==656
            var rows=[String]()
            for key in dict.keys.sorted() {
                guard key.range(of:"^[a-zA-Z][a-zA-Z0-9_]*$",options:.regularExpression) != nil else {throw bad}
                let type:String
                if dict[key] is String {type=swift ? "String":"string"}
                else if let num=dict[key] as? NSNumber {type=CFGetTypeID(num)==CFBooleanGetTypeID() ? (swift ? "Bool":"bool"):(swift ? "Double":"float64")}
                else {throw bad}
                rows.append(swift ? "    let \u{60}\(key)\u{60}: \(type)" : "    \(key.prefix(1).uppercased()+key.dropFirst()) \(type) \u{60}json:\"\(key)\"\u{60}")
            }
            return (swift ? "struct Model: Codable {":"type Model struct {")+"\n"+rows.joined(separator:"\n")+"\n}"
        case 658:
            let counts=Dictionary(grouping:lines,by:{$0})
            let levels=["ERROR","WARN","INFO","DEBUG","FATAL"].map{ key in "\(key) \(lines.filter{$0.uppercased().contains(key)}.count)"}
            return (levels+counts.sorted{$0.value.count>$1.value.count}.prefix(10).map{"\($0.value.count) × \($0.key)"}).joined(separator:"\n")
        case 659,660:
            let terms=n==659 ? ["type","input","enum","query","mutation","interface","subscription","scalar","union"]:["message","enum","service","rpc","package"]
            return lines.filter{terms.contains(String($0.split(whereSeparator:\.isWhitespace).first ?? ""))}.joined(separator:"\n")
        case 662:
            let unique=Set(s).count
            return "Length \(s.count) • Distinct characters \(unique)\n"+(s.count<12 || unique<6 ? "Weak pattern":s.count<16 ? "Consider a longer passphrase":"Length check passed. Reuse and known leaks are unchecked.")
        case 663:
            let ext=extra.lowercased()
            guard ["srt","vtt"].contains(ext) else {throw bad}
            let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false)
            defer {try? FileManager.default.removeItem(at:dir)}
            let input=dir.appendingPathComponent(s.hasPrefix("WEBVTT") ? "in.vtt":"in.srt"),out=dir.appendingPathComponent("out."+ext)
            try s.write(to:input,atomically:true,encoding:.utf8)
            try SubtitleEngine.convert(input,to:out,format:ext)
            return try String(contentsOf:out,encoding:.utf8)
        case 664:
            guard s.trimmingCharacters(in:.whitespacesAndNewlines).hasPrefix("<svg") else {throw bad}
            var source=s
            for (from,to) in ["class=":"className=","stroke-width=":"strokeWidth=","fill-rule=":"fillRule=","clip-path=":"clipPath=","stroke-linecap=":"strokeLinecap="] {source=source.replacingOccurrences(of:from,with:to)}
            return "export default function Icon() {\n  return (\(source));\n}"
        case 665:
            let groups=["block","flex","grid","w-","h-","m","p","gap","text","font","bg","border","rounded","hover:"]
            func rank(_ s:Substring)->Int {groups.firstIndex(where:{s.hasPrefix($0)}) ?? groups.count}
            return s.split(whereSeparator:\.isWhitespace).sorted{rank($0)<rank($1)}.joined(separator:" ")
        case 666,667:
            guard !s.contains("\u{60}"),!s.contains("/*"),!s.contains("\\\n") else {throw bad}
            var depth=0,output=[String]()
            for line in lines {
                let body=line.trimmingCharacters(in:.whitespacesAndNewlines)
                if body.isEmpty || (n==667 && body.hasPrefix("//")) {continue}
                let indent=body.hasPrefix("}") ? max(0,depth-1):depth
                output.append((n==666 ? String(repeating:"  ",count:indent):"")+body)
                if body.hasPrefix("}") {depth=max(0,depth-1)}
                if body.hasSuffix("{") {depth=min(40,depth+1)}
            }
            return output.joined(separator:"\n")
        default:throw bad
        }
    }
}
