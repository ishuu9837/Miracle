import Foundation
import CryptoKit
import UniformTypeIdentifiers

enum TextTools {
    static let ids = Set<Int>([203, 204, 206, 207, 209, 210, 213, 215, 222, 223, 224, 225, 227, 229, 230, 232, 233, 234, 237, 238, 244, 249, 251, 254, 255, 258, 259, 261, 262, 264, 265, 266, 267, 268, 270, 271, 272, 274, 275, 276, 277, 278, 279, 281, 287, 288, 289, 290, 292, 293, 294, 296, 297, 298, 299, 300, 302, 303, 304, 306, 307, 308, 310, 311, 312, 313, 314, 316, 318, 319, 320, 321, 322, 323, 324, 325, 326, 328, 329, 330, 331, 332, 334, 335, 337, 338, 339, 340, 341, 342, 343, 344, 345, 346, 347, 349, 350, 351, 352, 353, 354, 355, 356, 357, 359, 376, 377, 478, 480, 483, 485, 487, 488, 489, 490, 493, 494, 495, 496, 499, 503, 506, 514, 515, 516, 517, 518]).union(DataDesk.ids).union(MathTools.hints.keys).union(ExtraTools.ids).union(650...667) // registered
    static func hint(_ n:Int)->String {
        if n>=650 {return ToolEntry.all.first{$0.id==n}?.summary ?? ""}
        if let h = CodeLab.hints[n] {return h}
        if let h = ExtraTools.hints[n] {return h}
        if let h = MathTools.hints[n] {return h}
        switch n {
        case 163...175,192,196:return "Paste CSV including a header. For column tools use the extra field for the separator, filter or table name."
        case 176...191: return "Paste JSON. Use the extra field for comparison JSON, a dot path or table name."
        case 223,332,355:return "Enter the two versions in Input and Extra. Differences are compared by line."
        case 268,270,271:return "Enter text and put the regular expression in Extra."
        case 326,356:return "Enter text. In Extra use find|replace, or just the phrase to redact."
        case 258,266,274,514,515,516,517:return "Optional length in Input. A secure random source is used. Results stay in memory until you leave the tool."
        case 264,303:return "Use one key=value per line. For UTM links, put the base URL in Extra."
        case 287...290,294:return "Enter text to encode. Enter decode in Extra to reverse."
        case 348,350:return "Enter one item per line."
        case 478,480,483,485,487...490,493,494:return "First line is the customer. Add lines of description | quantity | unit price. Extra is the currency label."
        default:return ToolEntry.all.first { $0.id == n }?.summary ?? ""
        }
    }
    static func run(_ n:Int,_ s:String,_ extra:String) throws -> String {
        guard s.utf8.count <= 4000000,extra.utf8.count < 200000 else {throw AppError.input("Use up to 4 MB of input.")}
        if n>=650 {return try DeveloperLab.run(n,s,extra)}
        if MathTools.hints[n] != nil {return try MathTools.run(n,s,extra)}
        if DataDesk.ids.contains(n) {return try DataDesk.run(n,s,extra)}
        let t = s.trimmingCharacters(in:.whitespacesAndNewlines)
        let e = extra.trimmingCharacters(in:.whitespacesAndNewlines)
        let raw = Data(s.utf8)
        let lines = s.replacingOccurrences(of:"\r\n",with:"\n").components(separatedBy:"\n")
        let words = s.split(whereSeparator:{$0.isWhitespace}).map(String.init)
        let bad = AppError.input("Check the input format and options.")
        func matches(_ pattern:String,_ source:String? = nil) throws -> [String] {
            let text = source ?? s
            let rx = try NSRegularExpression(pattern:pattern)
            return rx.matches(in:text,range:NSRange(text.startIndex...,in:text)).compactMap { Range($0.range,in:text).map {String(text[$0])} }
        }
        func encoded(_ value:String)->String {value.addingPercentEncoding(withAllowedCharacters:CharacterSet.alphanumerics.union(CharacterSet(charactersIn:"-._~"))) ?? ""}
        func hex<D:Sequence>(_ data:D)->String where D.Element == UInt8 {data.map {String(format:"%02x",$0)}.joined()}
        func url(_ str:String)throws->URLComponents {
            guard let u = URLComponents(string:str),u.host != nil else {throw bad};return u
        }
        func random(_ charset:String,_ size:Int)->String {
            let chars = Array(charset)
            return String((0..<min(4096,max(1,size))).compactMap { _ in chars.randomElement() })
        }
        let alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
        switch n {
        case 203:return (0...127).map {i in "\(i)\t"+String(format:"%02X",i)+"\t"+(i<32 || i==127 ? "Control" : String(UnicodeScalar(i)!))}.joined(separator:"\n")
        case 204,222,225,244:
            let u = try url(t)
            guard ["https","http"].contains(u.scheme?.lowercased() ?? "") else {throw bad}
            let quoted = String(decoding:try JSONEncoder().encode(t),as:UTF8.self)
            let shell = "'"+t.replacingOccurrences(of:"'",with:"'\\''")+"'"
            if n == 222 {return "curl --url "+shell}
            if n == 244 {return "http GET "+shell}
            return (n == 204 ? "await axios.get(" : "await fetch(")+quoted+")"
        case 206:
            guard let data = Data(base64Encoded:t),let value = String(data:data,encoding:.utf8) else {throw bad};return value
        case 207:return raw.base64EncodedString()
        case 209,213,224,227,251,261,262,278,279,496:
            let parts = s.replacingOccurrences(of:"([a-z0-9])([A-Z])",with:"$1 $2",options:.regularExpression).lowercased().split(whereSeparator:{!$0.isLetter && !$0.isNumber}).map(String.init)
            if n == 209 {return (parts.first ?? "")+parts.dropFirst().map{$0.capitalized}.joined()}
            if n == 261 {return parts.map{$0.capitalized}.joined()}
            if n == 496 {return parts.map{"#"+$0}.joined(separator:" ")}
            let result = parts.joined(separator:[213:"_",224:".",262:"/",279:"_"][n] ?? "-")
            return n == 213 ? result.uppercased() : result
        case 210:
            guard t.count == 3,t.allSatisfy({ "01234567".contains($0) }) else {throw bad}
            return t.compactMap{$0.wholeNumberValue}.map {i in ["---","--x","-w-","-wx","r--","r-x","rw-","rwx"][i]}.joined()
        case 215:return (e.isEmpty ? "feat" : e)+": "+t
        case 223,332,355:
            let other = extra.components(separatedBy:"\n")
            return (0..<max(lines.count,other.count)).compactMap {i -> String? in
                let a = lines.indices.contains(i) ? lines[i] : nil,b = other.indices.contains(i) ? other[i] : nil
                return a == b ? nil : "\(i+1)  − \(a ?? "")\n\(i+1)  + \(b ?? "")"
            }.joined(separator:"\n")
        case 229:
            let u = try url(t), parts = u.path.split(separator:"/")
            guard u.host == "github.com",parts.count>=2 else {throw bad}
            return "Owner: \(parts[0])\nRepository: \(parts[1])\nPath: "+parts.dropFirst(2).joined(separator:"/")
        case 230:
            let patterns = ["swift":[".build/","DerivedData/","xcuserdata/"],"python":["__pycache__/","*.pyc",".venv/"],"node":["node_modules/","dist/"],"java":["target/","*.class"]]
            return ([".DS_Store",".env"]+words.flatMap {patterns[$0.lowercased()] ?? [$0]}).joined(separator:"\n")
        case 232:return "MD5 (legacy)\n"+hex(Insecure.MD5.hash(data:raw))+"\nSHA-1 (legacy)\n"+hex(Insecure.SHA1.hash(data:raw))+"\nSHA-256\n"+hex(SHA256.hash(data:raw))+"\nSHA-384\n"+hex(SHA384.hash(data:raw))+"\nSHA-512\n"+hex(SHA512.hash(data:raw))
        case 233:
            let chars = t.filter{!$0.isWhitespace}
            guard chars.utf8.count%2 == 0,chars.allSatisfy({$0.isASCII && $0.isHexDigit}) else {throw bad}
            var data = Data(),part = ""
            for c in chars {part.append(c);if part.count==2 {guard let b = UInt8(part,radix:16) else {throw bad};data.append(b);part=""}}
            guard let text = String(data:data,encoding:.utf8) else {throw bad};return text
        case 234:return hex(raw)
        case 237:return s.replacingOccurrences(of:"&lt;",with:"<").replacingOccurrences(of:"&gt;",with:">").replacingOccurrences(of:"&quot;",with:"\"").replacingOccurrences(of:"&#39;",with:"'").replacingOccurrences(of:"&amp;",with:"&")
        case 238:return MarkupEngine.escape(s)
        case 249,518:
            let sections = t.split(separator:".",omittingEmptySubsequences:false)
            guard sections.count == 3 else {throw bad}
            let decoded = try sections.prefix(2).map { part -> String in
                var b = part.replacingOccurrences(of:"-",with:"+").replacingOccurrences(of:"_",with:"/")
                b += String(repeating:"=",count:(4-b.count%4)%4)
                guard let d = Data(base64Encoded:b) else {throw bad}
                let obj = try JSONSerialization.jsonObject(with:d)
                return String(decoding:try JSONSerialization.data(withJSONObject:obj,options:[.prettyPrinted,.sortedKeys]),as:UTF8.self)
            }
            var status="Signature not verified"
            if let obj=try JSONSerialization.jsonObject(with:Data(decoded[1].utf8)) as? [String:Any],
               let expires=obj["exp"] as? Double,expires.isFinite,abs(expires)<253402300800 {
                let date=Date(timeIntervalSince1970:expires)
                status+="\n"+(date<Date() ? "Expired ":"Expires ")+date.ISO8601Format()
            }
            return status+"\n"+decoded.joined(separator:"\n")
        case 254:return s.lowercased()
        case 255:
            let known=["image/jpeg":["jpg","jpeg","jpe"],"image/png":["png"],"image/webp":["webp"],"image/svg+xml":["svg"],"application/pdf":["pdf"],"application/json":["json"],"application/zip":["zip"],"text/plain":["txt"],"text/csv":["csv"],"video/mp4":["mp4"],"audio/mpeg":["mp3"]]
            let query=t.lowercased().trimmingCharacters(in:CharacterSet(charactersIn:"."))
            if let extensions=known[query] {return extensions.map{"."+$0}.joined(separator:"\n")}
            if let mime=known.first(where:{$0.value.contains(query)})?.key {return mime}
            if t.contains("/"),let type=UTType(mimeType:t),let names=type.tags[.filenameExtension],!names.isEmpty {
                return names.sorted().map{"."+$0}.joined(separator:"\n")
            }
            guard let u = UTType(filenameExtension:(t as NSString).pathExtension.isEmpty ? t : (t as NSString).pathExtension) else {throw bad}
            return u.preferredMIMEType ?? u.identifier
        case 258,266,274,514,515,516,517:
            let length = max(1,min(Int(t) ?? (n == 515 ? 6 : n == 258 ? 21 : 32),4096))
            if [274,516,517].contains(n) {
                let bytes = Data((0..<length).map{_ in UInt8.random(in:0...255)})
                return n == 517 ? hex(bytes) : bytes.base64EncodedString()
            }
            return random(n == 515 ? "0123456789" : alphabet+(n == 514 ? "!#$%&*+-=?" : "-_"),length)
        case 259:
            guard let v = Int(t,radix:Int(e).flatMap{ (2...36).contains($0) ? $0 : nil } ?? 10) else {throw bad}
            return [2,8,10,16].map{"Base \($0)  "+String(v,radix:$0)}.joined(separator:"\n")
        case 264,303:
            let pairs = try lines.filter{!$0.isEmpty}.map {line -> URLQueryItem in
                let parts = line.split(separator:"=",maxSplits:1,omittingEmptySubsequences:false)
                guard parts.count==2 else {throw bad}
                let key = String(parts[0])
                return URLQueryItem(name:n==303 && !key.hasPrefix("utm_") ? "utm_"+key : key,value:String(parts[1]))
            }
            var components = n == 303 ? try url(e) : URLComponents()
            components.queryItems = (components.queryItems ?? [])+pairs
            return n == 303 ? components.string ?? "" : components.percentEncodedQuery ?? ""
        case 265:
            var u = URLComponents();u.query = nil
            if t.contains("://") {u = try url(t)} else {u = URLComponents(string:"https://example.org/?"+t.trimmingCharacters(in:CharacterSet(charactersIn:"?"))) ?? u}
            return (u.queryItems ?? []).map{"\($0.name) = \($0.value ?? "")"}.joined(separator:"\n")
        case 267:return NSRegularExpression.escapedPattern(for:s)
        case 268,270,271:
            guard !e.isEmpty,s.utf8.count<65536,e.count<=512 else {throw bad}
            if n == 270 {return try NSRegularExpression(pattern:e).stringByReplacingMatches(in:s,range:NSRange(s.startIndex...,in:s),withTemplate:"\n")}
            let values = try matches(e)
            return "\(values.count) matches\n"+values.joined(separator:"\n")
        case 272:return String(s.unicodeScalars.map {u -> Character in
            let v = u.value,a:UInt32 = (65...90).contains(v) ? 65 : 97
            guard v>=a,v<a+26,let result = UnicodeScalar(a+(v-a+13)%26) else {return Character(u)}
            return Character(result)
        })
        case 275,276:
            let parts = t.split(separator:".").compactMap {Int($0)}
            guard parts.count == 3,parts.allSatisfy({$0>=0 && $0<1000000000}) else {throw bad}
            let a=parts[0],b=parts[1],c=parts[2]
            return n == 275 ? "Major \(a+1).0.0\nMinor \(a).\(b+1).0\nPatch \(a).\(b).\(c+1)" : "Major \(a)\nMinor \(b)\nPatch \(c)"
        case 277:return t.prefix(1).uppercased()+t.dropFirst().lowercased()
        case 281:return "IN ("+lines.map{"'"+$0.replacingOccurrences(of:"'",with:"''")+"'"}.joined(separator:", ")+")"
        case 287,288,289,290,294:
            let base = [287:10,288:2,289:8][n] ?? 16
            if e.lowercased()=="decode" {
                let tokens = t.replacingOccurrences(of:"\\u",with:" ").replacingOccurrences(of:"U+",with:" ").split(whereSeparator:{$0.isWhitespace})
                return try tokens.map{v -> String in guard let x = UInt32(v,radix:base),let u = UnicodeScalar(x) else {throw bad};return String(u)}.joined()
            }
            return s.unicodeScalars.map {u in (n == 290 ? "U+" : n == 294 ? "\\u" : "")+String(u.value,radix:base,uppercase:true)}.joined(separator:" ")
        case 292,312:return s.capitalized
        case 293:return s.unicodeScalars.map {String(format:"U+%04X",$0.value)+"  "+($0.properties.name ?? "Unknown")}.joined(separator:"\n")
        case 296:return s.uppercased()
        case 297,302:
            var u = try url(t)
            let clean = u.percentEncodedQuery?.split(separator:"&",omittingEmptySubsequences:false).filter { pair in
                let key = String(pair.prefix{$0 != "="})
                let name = (key.removingPercentEncoding ?? key).lowercased()
                return !name.hasPrefix("utm_") && !["fbclid","gclid","msclkid"].contains(name)
            }.joined(separator:"&")
            u.percentEncodedQuery = e.contains("query") || clean?.isEmpty == true ? nil : clean
            if e.contains("fragment") {u.fragment=nil}
            return u.string ?? ""
        case 298:guard let v = t.removingPercentEncoding else {throw bad};return v
        case 299:return encoded(s)
        case 300:
            let u = try url(t)
            return [u.scheme,u.host,u.path,u.query,u.fragment].compactMap{$0}.joined(separator:"\n")
        case 304:return UUID().uuidString
        case 306:return s.replacingOccurrences(of:" ",with:"·").replacingOccurrences(of:"\t",with:"→").replacingOccurrences(of:"\n",with:"↵\n")
        case 307,308,376,377:
            let xml = try XMLDocument(data:raw,options:[.nodeLoadExternalEntitiesNever])
            if n == 308 {return "Valid XML"}
            if n == 376 {return "Root: "+(xml.rootElement()?.name ?? "")+"\nElements: "+String(try xml.nodes(forXPath:"//*").count)}
            return String(decoding:xml.xmlData(options:n == 377 ? [] : [.nodePrettyPrint]),as:UTF8.self)
        case 310,311,314,324,328:
            let base:UInt32 = [310:0x1D400,311:0x24B6,314:0x1D4D0,324:0x1D670,328:0x1D63C][n] ?? 0x1D400
            return s.unicodeScalars.map {u -> String in
                let x = u.value
                if (65...90).contains(x) || (97...122).contains(x),let char = UnicodeScalar(base+x-(x<97 ? 65 : 71)) {return String(char)}
                return String(u)
            }.joined()
        case 313,503:return "\(s.count) characters · \(s.utf8.count) UTF-8 bytes"
        case 316,344:
            let len = n==316 ? 1 : 2
            guard words.count>=len else {return "No duplicates"}
            var frequency = [String:Int]()
            for i in 0...(words.count-len) {frequency[words[i..<(i+len)].joined(separator:" ").lowercased(),default:0]+=1}
            return frequency.filter{$0.value>1}.sorted{$0.value>$1.value}.map{"\($0.key) × \($0.value)"}.joined(separator:"\n")
        case 318,319,320,321,322,323,335:
            let patterns = [318:"[\\w.+-]+@[\\w.-]+\\.[A-Za-z]{2,}",319:"#[\\w]+",320:"@[\\w.]+",321:"[-+]?\\d+(?:\\.\\d+)?",322:"\\+?\\d[\\d ()-]{6,}\\d",323:"https?://[^\\s<>]+",335:"(?<=\\]\\()[^)]+"]
            return try matches(patterns[n]!).joined(separator:"\n")
        case 325:return s.precomposedStringWithCompatibilityMapping
        case 326,356:
            let parts = extra.components(separatedBy:"|")
            guard !parts[0].isEmpty else {throw bad}
            return s.replacingOccurrences(of:parts[0],with:n==356 ? "████" : parts.dropFirst().joined(separator:"|"))
        case 329:return String(s.isEmpty ? 0 : lines.count)
        case 330:return lines.enumerated().map{"\($0.offset+1). \($0.element)"}.joined(separator:"\n")
        case 331:return Array(repeating:"Lorem ipsum dolor sit amet, consectetur adipiscing elit. Integer vel neque at nibh pellentesque elementum. Donec ut enim vitae lacus luctus posuere.",count:max(1,min(Int(t) ?? 3,100))).joined(separator:"\n\n")
        case 334:return lines.map{$0.trimmingCharacters(in:.whitespaces)}.joined(separator:"\n")
        case 337:return MarkupEngine.html(s,markdown:true)
        case 338:return lines.filter{$0.hasPrefix("#")}.map {line in
            let level = line.prefix{$0=="#"}.count
            let title = String(line.dropFirst(level)).trimmingCharacters(in:.whitespaces)
            return String(repeating:"  ",count:max(0,level-1))+"- [\(title)](#"+title.lowercased().replacingOccurrences(of:" ",with:"-")+")"
        }.joined(separator:"\n")
        case 339:return String(t.isEmpty ? 0 : t.components(separatedBy:"\n\n").filter{!$0.isEmpty}.count)
        case 340:return "\(Int(ceil(Double(words.count)/220))) min at 220 words per minute"
        case 341:var seen = Set<String>();return lines.filter{seen.insert($0).inserted}.joined(separator:"\n")
        case 342:return lines.filter{!$0.trimmingCharacters(in:.whitespaces).isEmpty}.joined(separator:"\n")
        case 343,354,495:return words.joined(separator:" ")
        case 345:return lines.reversed().joined(separator:"\n")
        case 346:return String(s.split(whereSeparator:{".!?".contains($0)}).filter{!$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}.count)
        case 347:return lines.shuffled().joined(separator:"\n")
        case 349:return s.replacingOccurrences(of:"“",with:"\"").replacingOccurrences(of:"”",with:"\"").replacingOccurrences(of:"’",with:"'").replacingOccurrences(of:"‘",with:"'")
        case 350:return lines.sorted{$0.localizedStandardCompare($1) == .orderedAscending}.joined(separator:"\n")
        case 351:return s.map{String($0)+"\u{336}"}.joined()
        case 352:return s.replacingOccurrences(of:"<[^>]+>",with:"",options:.regularExpression)
        case 353:return "\(words.count) words\n\(s.count) characters\n\(lines.count) lines\n\(Set(words.map{$0.lowercased()}).count) distinct words"
        case 357:return t
        case 359:return "\(words.count) words\n\(s.count) characters\n\(s.isEmpty ? 0 : lines.count) lines\nReading time: \(Int(ceil(Double(words.count)/220))) min at 220 words per minute"
        case 478,480,483,485,487,488,489,490,493,494:
            guard lines.count>1 else {throw bad}
            var total=0.0
            var rows = [ToolEntry.all.first{$0.id==n}?.title.uppercased() ?? "",lines[0],Date().formatted(date:.numeric,time:.omitted),""]
            for line in lines.dropFirst() where !line.isEmpty {
                let fields=line.components(separatedBy:"|").map{$0.trimmingCharacters(in:.whitespaces)}
                guard fields.count==3,let a=Double(fields[1]),let b=Double(fields[2]),(a*b).isFinite else {throw bad}
                total+=a*b
                rows.append(fields[0]+"   "+fields[1]+" × "+fields[2]+"   "+String(format:"%.2f",a*b))
            }
            return (rows+["","Total "+e+" "+String(format:"%.2f",total)]).joined(separator:"\n")
        case 499:return lines.joined(separator:"\n\u{200B}\n")
        case 506:
            let width = max(1,min(10000,Int(e) ?? 280))
            var rest = s[...],chunks = [String]()
            while !rest.isEmpty {let chunk = rest.prefix(width);chunks.append(String(chunk));rest = rest.dropFirst(chunk.count)}
            return chunks.joined(separator:"\n\n")
        default:return try ExtraTools.run(n,s,[250,315,317].contains(n) ? extra:e)
        }
    }
}
