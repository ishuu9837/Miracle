import Foundation

enum DataDesk {
    static let ids = Set<Int>([163, 164, 165, 166, 167, 168, 169, 170, 172, 174, 175, 176, 177, 178, 179, 180, 181, 182, 183, 185, 186, 187, 188, 189, 190, 191, 192, 193, 194, 196, 256, 282]) // registered
    static func run(_ n:Int,_ s:String,_ e:String)throws ->String {
        let bad = AppError.input("Check the data format and column names.")
        func encode(_ o:Any,_ compact:Bool=false)throws->String {
            String(decoding:try JSONSerialization.data(withJSONObject:o,options:compact ? [.fragmentsAllowed,.sortedKeys] : [.fragmentsAllowed,.prettyPrinted,.sortedKeys]),as:UTF8.self)
        }
        func json(_ str:String)throws->Any {try JSONSerialization.jsonObject(with:Data(str.utf8),options:.fragmentsAllowed)}
        func csv(_ rows:[[String]],_ sep:Character=",")->String {
            rows.map{$0.map{DataTools.quote($0,separator:sep)}.joined(separator:String(sep))}.joined(separator:"\n")
        }
        func sql(_ rows:[[String]])throws->String {
            guard let header = rows.first else {throw bad}
            func identifier(_ str:String)->String {"\""+str.replacingOccurrences(of:"\"",with:"\"\"")+"\""}
            let prefix = "INSERT INTO "+identifier(e.isEmpty ? "records":e)+" ("+header.map(identifier).joined(separator:", ")+") VALUES ("
            return rows.dropFirst().map {r in prefix+r.map{"'"+$0.replacingOccurrences(of:"'",with:"''")+"'"}.joined(separator:", ")+");"}.joined(separator:"\n")
        }
        func kind(_ value:Any)->String {
            if value is NSNull {return "null"}
            if value is [Any] {return "array"}
            if value is [String:Any] {return "object"}
            if let a = value as? NSNumber {return CFGetTypeID(a) == CFBooleanGetTypeID() ? "boolean" : "number"}
            return "string"
        }
        func nested(_ value:Any,_ parts:ArraySlice<String>,_ replacement:Any)throws->Any {
            guard let key = parts.first else {return replacement}
            guard var dict = value as? [String:Any] else {throw bad}
            dict[key] = try nested(dict[key] ?? [String:Any](),parts.dropFirst(),replacement)
            return dict
        }
        switch n {
        case 163,164,165,166,167,168,169,170,172,174,175,192,196,282:
            let rows = try DataTools.parse(s,separator:",")
            guard let header=rows.first,header.count>0 else {throw bad}
            if n==174 {return rows.allSatisfy{$0.count==header.count} ? "Valid CSV" : "Inconsistent column counts"}
            guard rows.allSatisfy({$0.count==header.count}) else {throw bad}
            let body=Array(rows.dropFirst())
            switch n {
            case 163:return csv(rows.map{[$0.joined(separator:e.isEmpty ? " " : e)]})
            case 164:return csv(rows.map{$0.flatMap{$0.components(separatedBy:e.isEmpty ? "|" : e)}})
            case 166:
                let values = body.compactMap{Double($0.last ?? "")}.filter{$0.isFinite}
                let scale = values.map{abs($0)}.max() ?? 1
                return body.map { row in
                    let x = Double(row.last ?? "") ?? 0
                    let bars = x.isFinite && scale>0 ? Int(abs(x)/scale*32) : 0
                    return row[0]+"  "+String(repeating:"▇",count:bars)+" "+(row.last ?? "")
                }.joined(separator:"\n")
            case 167:var seen = Set<[String]>();return csv(rows.map{$0.map{$0.trimmingCharacters(in:.whitespaces)}}.filter{seen.insert($0).inserted})
            case 168:return csv(rows,e.first ?? ";")
            case 169:return csv(rows)
            case 172,282:return try sql(rows)
            case 175:var seen = Set<[String]>();return csv([header]+body.filter{ !seen.insert($0).inserted })
            case 196:return csv([header]+body.filter{row in e.isEmpty || row.contains{$0.localizedCaseInsensitiveContains(e)}}.sorted{$0[0]<$1[0]})
            default:
                let info = header.indices.map {i in header[i]+": "+String(body.filter{$0[i].isEmpty}.count)+" missing"}
                return "\(body.count) rows · \(header.count) columns\n"+info.joined(separator:"\n")
            }
        case 176:return try TextTools.run(355,encode(json(s)),encode(json(e)))
        case 177:return try encode(s,true)
        case 178:
            var flat = [String:Any]()
            func walk(_ o:Any,_ path:String)throws {
                if let items = o as? [String:Any],!items.isEmpty {
                    for (k,v) in items {guard !k.contains(".") else {throw bad};try walk(v,path.isEmpty ? k:path+"."+k)}
                } else { flat[path]=o }
            }
            try walk(json(s),"");return try encode(flat)
        case 179,180,182,183,190:return try encode(json(s),n==180)
        case 181,186:
            let raw = try json(s)
            guard let dict = (raw as? [String:Any]) ?? (raw as? [[String:Any]])?.first else {throw bad}
            if n==181 {return try encode(["type":"object","properties":dict.mapValues {["type":kind($0)]}] as [String:Any])}
            let fields = try dict.keys.sorted().map { key in
                let type = kind(dict[key]!)
                return "  "+(try encode(key,true))+": "+(type=="array" ? "unknown[]" : type)+";"
            }
            return "interface RecordValue {\n"+fields.joined(separator:"\n")+"\n}"
        case 185:
            guard let records = try json(s) as? [[String:Any]],!records.isEmpty else {throw bad}
            let keys = Set(records.flatMap{$0.keys}).sorted()
            let rows = try records.map {record in try keys.map{key -> String in
                guard let item = record[key] else {return ""}
                if let str = item as? String {return str};return try encode(item,true)
            }}
            return try sql([keys]+rows)
        case 187:guard let result = try json(s) as? String else {throw bad};return result
        case 188:
            guard let dict = try json(s) as? [String:Any] else {throw bad}
            var result:Any = [String:Any]()
            for (key,value) in dict {let parts = key.components(separatedBy:".");guard parts.count<64 else {throw bad};result = try nested(result,parts[...],value)}
            return try encode(result)
        case 189:_ = try json(s);return "Valid JSON"
        case 191:
            var result = try json(s)
            for key in e.replacingOccurrences(of:"[",with:".").replacingOccurrences(of:"]",with:"").split(separator:".").map(String.init) where key != "$" {
                if let i=Int(key),let array=result as? [Any],array.indices.contains(i){result=array[i]}
                else if let v = (result as? [String:Any])?[key] {result=v}
                else {throw bad}
            }
            return try encode(result)
        case 193,194,256:
            let size = min(5000,max(1,Int(s) ?? 10))
            let rows = (1...size).map{[String($0),"Person \($0)","person\($0)@example.com",String(Int.random(in:1...100))]}
            let header = ["id","name","email","score"]
            return try n==193 ? csv([header]+rows) : encode(rows.map{Dictionary(uniqueKeysWithValues:zip(header,$0))})
        default:throw bad
        }
    }
}
