import Foundation
import CryptoKit
import CommonCrypto
import Security

enum ExtraTools {
    static let ids = Set<Int>([25, 200, 201, 205, 214, 216, 218, 219, 221, 228, 239, 240, 242, 243, 245, 246, 247, 250, 252, 257, 269, 273, 280, 283, 284, 285, 286, 291, 295, 301, 309, 315, 317, 327, 348, 358, 361, 362, 363, 364, 366, 368, 369, 370, 371, 372, 374, 379, 393, 394, 407, 422, 437, 438, 440, 442, 445, 449, 450, 458, 461, 466, 471, 472, 513]) // registered
    static let hints:[Int:String] = [
        201:"Enter a Base32 secret. Produces the current six-digit SHA-1 code for a 30-second interval.",205:"Text to encode, or Base32 input with decode in Extra.",214:"Two hex colors, for example #ffffff #121212",216:"Five fields: minute hour day month weekday.",245:"Dotted IPv4 address or decimal integer.",250:"Enter a JSON payload. Use Extra for an HS256 key of at least 32 bytes.",257:"English text to encode. Use decode in Extra to reverse.",291:"Unix seconds or ISO 8601 timestamp.",315:"Base64 encrypted text. Provide the password in Extra.",317:"Plain text. Provide at least 12 password characters in Extra.",361:"Radius in px",362:"CSS fill color",363:"Button background color",368:"Glass tint in CSS format",369:"Two CSS colors separated by a space",370:"Fill color",371:"Fill color",374:"CSS shadow color",379:"CSS shadow color",393:"YYYY-MM-DD and a signed number of days in Extra.",394:"Date of birth YYYY-MM-DD.",407:"YYYY-MM-DD and second date in Extra.",422:"YYYY-MM-DD or Unix seconds.",438:"One name per line",440:"One option per line",442:"YYYY-MM-DD",445:"Enter a Roman numeral or a number 1 to 3999.",458:"ISO 8601 timestamp. Extra is the destination time zone, for example Asia/Kolkata.",466:"YYYY-MM-DD",471:"YYYY-MM-DD and end date in Extra. Counts weekdays before the end.",472:"Enter time zone IDs separated by spaces, or leave empty for defaults."
    ]
    static func base32(_ bytes:Data) -> String {
        let alphabet=Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        var bits=0,buffer=0,out=""
        for b in bytes {
            buffer=(buffer<<8)|Int(b);bits+=8
            while bits>=5 {bits-=5;out.append(alphabet[(buffer>>bits)&31])}
        }
        if bits>0 {out.append(alphabet[(buffer<<(5-bits))&31])}
        return out
    }
    static func unbase(_ s:String)throws -> Data {
        let a=Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        var bits=0,buffer=0,data=Data()
        for c in s.uppercased() where c != "=" && !c.isWhitespace {
            guard let digit=a.firstIndex(of:c) else {throw AppError.input("Invalid Base32.")}
            buffer=(buffer<<5)|digit;bits+=5
            if bits>=8 {bits-=8;data.append(UInt8((buffer>>bits)&255))}
        }
        guard !data.isEmpty else {throw AppError.input("Empty code.")};return data
    }
    static func run(_ n:Int,_ s:String,_ e:String)throws -> String {
        let bad = AppError.input("Enter valid input and check the options.")
        let t = s.trimmingCharacters(in:.whitespacesAndNewlines)
        let words = t.split(whereSeparator:{$0.isWhitespace}).map(String.init)
        let date = DateFormatter(); date.locale=Locale(identifier:"en_US_POSIX");date.dateFormat="yyyy-MM-dd"
        let iso = ISO8601DateFormatter()
        let cal = Calendar.current
        func parsed(_ input:String)throws->Date {
            if input.isEmpty {return Date()}
            if let seconds=Double(input),seconds.isFinite,abs(seconds)<3e11 {return Date(timeIntervalSince1970:seconds)}
            guard let d=iso.date(from:input) ?? date.date(from:input) else {throw bad};return d
        }
        func color()->String {String(format:"#%06X",Int.random(in:0...0xFFFFFF))}
        let fill=t.isEmpty ? "#FFA94D":t
        switch n {
        case 201:
            let key = SymmetricKey(data:try unbase(t))
            var counter=UInt64(Date().timeIntervalSince1970/30).bigEndian
            let h = Array(HMAC<Insecure.SHA1>.authenticationCode(for:Data(bytes:&counter,count:8),using:key))
            let offset=Int(h[19]&15)
            let number=h[offset...offset+3].reduce(UInt32(0)){($0<<8)|UInt32($1)} & 0x7fffffff
            return String(format:"%06d",number%1000000)
        case 205:return try e=="decode" ? String(decoding:unbase(s),as:UTF8.self) : base32(Data(s.utf8))
        case 214:
            func lum(_ x:String)throws->Double {
                let hex=x.trimmingCharacters(in:CharacterSet(charactersIn:"#"))
                guard hex.count==6,let code=Int(hex,radix:16) else {throw bad}
                let values=[16,8,0].map {bit -> Double in
                    let c=Double((code>>bit)&255)/255
                    return c<=0.04045 ? c/12.92 : pow((c+0.055)/1.055,2.4)
                }
                return values[0]*0.2126+values[1]*0.7152+values[2]*0.0722
            }
            guard words.count==2 else {throw bad}
            let a=try lum(words[0]),b=try lum(words[1]),ratio=(max(a,b)+0.05)/(min(a,b)+0.05)
            return String(format:"%.2f:1",ratio)+(ratio>=4.5 ? " · AA for regular text":" · Below AA for regular text")
        case 216:
            guard words.count==5 else {throw bad}
            return zip(["Minute","Hour","Day of month","Month","Day of week"],words).map {label,token in label+" · "+(token=="*" ? "every value" : token.hasPrefix("*/") ? "every "+token.dropFirst(2) : token)}.joined(separator:"\n")
        case 228:return "git status    Show changes\ngit diff    Inspect unstaged changes\ngit branch    List branches\ngit log --oneline    Review commits\ngit switch -c <branch>    Create branch\ngit add <path>    Stage a file\ngit commit -m <message>    Commit staged changes\ngit fetch    Fetch references"
        case 242:return "Accept    Preferred media types\nAuthorization    Authentication information\nCache-Control    Caching directives\nContent-Type    Body format\nContent-Length    Body size in bytes\nETag    Representation identifier\nLocation    Redirect or resource URL\nUser-Agent    Client description"
        case 243:
            let values=["200":"OK","201":"Created","204":"No Content","301":"Moved Permanently","302":"Found","304":"Not Modified","400":"Bad Request","401":"Unauthorized","403":"Forbidden","404":"Not Found","405":"Method Not Allowed","409":"Conflict","413":"Content Too Large","422":"Unprocessable Content","429":"Too Many Requests","500":"Internal Server Error","502":"Bad Gateway","503":"Service Unavailable","504":"Gateway Timeout"]
            return values.sorted{$0.key<$1.key}.map{$0.key+"  "+$0.value}.filter{t.isEmpty || $0.localizedCaseInsensitiveContains(t)}.joined(separator:"\n")
        case 245:
            if let i=UInt32(t){return [24,16,8,0].map{String((i>>$0)&255)}.joined(separator:".")}
            let a=t.components(separatedBy:".").compactMap{UInt8($0)}
            guard a.count==4 else {throw bad};return String(a.reduce(UInt32(0)){($0<<8)|UInt32($1)})
        case 250:
            guard e.utf8.count>=32,try JSONSerialization.jsonObject(with:Data(t.utf8)) is [String:Any] else {throw bad}
            func b64(_ d:Data)->String {d.base64EncodedString().replacingOccurrences(of:"=",with:"").replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"/",with:"_")}
            let payload=b64(Data(#"{"alg":"HS256","typ":"JWT"}"#.utf8))+"."+b64(Data(t.utf8))
            let sig=HMAC<SHA256>.authenticationCode(for:Data(payload.utf8),using:SymmetricKey(data:Data(e.utf8)))
            return payload+"."+b64(Data(sig))
        case 252:
            let key=P256.Signing.PrivateKey()
            return key.publicKey.pemRepresentation+"\n\n"+key.pemRepresentation
        case 257:
            let codes=".- -... -.-. -.. . ..-. --. .... .. .--- -.- .-.. -- -. --- .--. --.- .-. ... - ..- ...- .-- -..- -.-- --.. ----- .---- ..--- ...-- ....- ..... -.... --... ---.. ----. /".components(separatedBy:" ")
            let chars=Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 ")
            if e=="decode" {return String(words.map{codes.firstIndex(of:$0).map{chars[$0]} ?? "?"})}
            return t.uppercased().map{chars.firstIndex(of:$0).map{codes[$0]} ?? "?"}.joined(separator:" ")
        case 269:return "Digits   [0-9]+\nWords   \\b\\w+\\b\nHex color   #[a-fA-F0-9]{6}\\b\nISO date   \\d{4}-\\d{2}-\\d{2}\nWhitespace   \\s+"
        case 273:
            let attributes:[String:Any]=[kSecAttrKeyType as String:kSecAttrKeyTypeRSA,kSecAttrKeySizeInBits as String:3072]
            guard let key=SecKeyCreateRandomKey(attributes as CFDictionary,nil),let pub=SecKeyCopyPublicKey(key),let a=SecKeyCopyExternalRepresentation(key,nil) as Data?,let b=SecKeyCopyExternalRepresentation(pub,nil) as Data? else {throw bad}
            let opts:Data.Base64EncodingOptions=[.lineLength64Characters,.endLineWithLineFeed]
            return "-----BEGIN RSA PUBLIC KEY-----\n"+b.base64EncodedString(options:opts)+"\n-----END RSA PUBLIC KEY-----\n\n-----BEGIN RSA PRIVATE KEY-----\n"+a.base64EncodedString(options:opts)+"\n-----END RSA PRIVATE KEY-----"
        case 291,295,422:
            let d=try parsed(t)
            return n==295 ? String(Int(d.timeIntervalSince1970)) : iso.string(from:d)+"\n"+String(Int(d.timeIntervalSince1970))
        case 301:
            let regex=try NSRegularExpression(pattern:"[A-Za-z0-9_.-]+/[0-9.]+")
            return regex.matches(in:t,range:NSRange(t.startIndex...,in:t)).compactMap{Range($0.range,in:t).map{String(t[$0])}}.joined(separator:"\n")
        case 315,317:
            guard e.count>=12 else {throw AppError.input("Provide a password with at least 12 characters.")}
            var salt=(0..<16).map{_ in UInt8.random(in:0...255)},key=[UInt8](repeating:0,count:32)
            let bytes=Data(base64Encoded:t) ?? Data()
            if n==315 {guard bytes.count>=44 else {throw bad};salt=Array(bytes.prefix(16))}
            guard e.withCString({ CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),$0,e.utf8.count,salt,16,CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),600000,&key,32) })==kCCSuccess else {throw bad}
            let k=SymmetricKey(data:Data(key))
            if n==315 {return String(decoding:try AES.GCM.open(AES.GCM.SealedBox(combined:bytes.dropFirst(16)),using:k),as:UTF8.self)}
            guard let box=try AES.GCM.seal(Data(s.utf8),using:k).combined else {throw bad}
            return (Data(salt)+box).base64EncodedString()
        case 327:
            var value=s
            for (tag,mark) in [("strong","**"),("em","*"),("b","**"),("i","*"),("code","" + String(UnicodeScalar(96)))] {
                value=value.replacingOccurrences(of:"<"+tag+">",with:mark).replacingOccurrences(of:"</"+tag+">",with:mark)
            }
            for i in 1...6 {value=value.replacingOccurrences(of:"<h\(i)>",with:String(repeating:"#",count:i)+" ").replacingOccurrences(of:"</h\(i)>",with:"\n\n")}
            return try TextTools.run(352,value.replacingOccurrences(of:"</p>",with:"\n\n"),"")
        case 348,358:
            let src=Array("abcdefghijklmnopqrstuvwxyz")
            let out=Array(n==348 ? "ᴀʙᴄᴅᴇꜰɢʜɪᴊᴋʟᴍɴᴏᴘqʀꜱᴛᴜᴠᴡxʏᴢ":"ɐqɔpǝɟƃɥᴉɾʞןɯuodbɹsʇnʌʍxʎz")
            let mapped=s.lowercased().map{c in src.firstIndex(of:c).map{out[$0]} ?? c}
            return n==348 ? String(mapped) : String(mapped.reversed())
        case 361:return "border-radius: \(Int(t) ?? 18)px;"
        case 362:return "background: \(fill);\nborder-radius: 64% 36% 42% 58% / 40% 65% 35% 60%;"
        case 363:return ".button { padding: 12px 22px; border: 0; border-radius: 16px; color: #151515; background: \(fill); }"
        case 366:return "Heading: \(t.isEmpty ? "Georgia":t)\nBody: \(e.isEmpty ? "Helvetica Neue":e)\n\nh1 {font: 600 2rem '\(t.isEmpty ? "Georgia":t)', serif;}\np {font: 400 1rem/1.6 '\(e.isEmpty ? "Helvetica Neue":e)', sans-serif;}"
        case 368:return "background: color-mix(in srgb, \(fill) 18%, transparent);\nbackdrop-filter: blur(22px);\nborder: 1px solid #ffffff40;\nborder-radius: 24px;"
        case 369:return "background: linear-gradient(135deg, "+(words.count>=2 ? words.joined(separator:", ") : color()+", "+color())+");"
        case 370:return "background: \(fill);\nborder: 3px solid black;\nbox-shadow: 6px 6px 0 black;"
        case 371:return "background: \(fill);\nborder-radius: 24px;\nbox-shadow: 8px 8px 16px #0003, -8px -8px 16px #fff5;"
        case 372:return (0..<6).map{_ in color()}.joined(separator:"\n")
        case 374,379:return (n==374 ? "box-shadow: 0px 12px 32px ":"text-shadow: 0px 2px 5px ")+fill+";"
        case 393:
            guard let days=Int(e),abs(Double(days))<365000,let result=cal.date(byAdding:.day,value:days,to:try parsed(t)) else {throw bad};return date.string(from:result)
        case 394:
            let delta=cal.dateComponents([.year,.month,.day],from:try parsed(t),to:Date())
            return "\(delta.year ?? 0) years, \(delta.month ?? 0) months, \(delta.day ?? 0) days"
        case 407,471:
            let a=try parsed(t),b=try parsed(e)
            let days=cal.dateComponents([.day],from:a,to:b).day ?? 0
            if n==407 {return "\(days) days"}
            guard (0...365000).contains(days) else {throw bad}
            return String((0..<days).filter {i in !cal.isDateInWeekend(cal.date(byAdding:.day,value:i,to:a) ?? a)}.count)
        case 437:return color()
        case 438,440:guard let value=s.split(whereSeparator:{$0.isNewline}).randomElement() else {throw bad};return String(value)
        case 442:return RelativeDateTimeFormatter().localizedString(for:try parsed(t),relativeTo:Date())
        case 445:
            let roman=[(1000,"M"),(900,"CM"),(500,"D"),(400,"CD"),(100,"C"),(90,"XC"),(50,"L"),(40,"XL"),(10,"X"),(9,"IX"),(5,"V"),(4,"IV"),(1,"I")]
            if var number=Int(t),(1...3999).contains(number) {
                var result=""
                for (value,symbol) in roman {while number>=value {result+=symbol;number-=value}}
                return result
            }
            var rest=t.uppercased(),result=0
            for (value,symbol) in roman {while rest.hasPrefix(symbol) {result+=value;rest.removeFirst(symbol.count)}}
            guard rest.isEmpty,result>0,result<=3999 else {throw bad}
            return String(result)
        case 458,472:
            let zones = n==458 ? [e] : words.isEmpty ? ["Asia/Kolkata","Europe/London","America/New_York","Asia/Tokyo"] : words
            let instant = n==458 ? try parsed(t):Date()
            date.dateFormat="yyyy-MM-dd HH:mm:ss Z"
            return try zones.map { zone in guard let tz=TimeZone(identifier:zone) else {throw bad};date.timeZone=tz;return zone+"    "+date.string(from:instant)}.joined(separator:"\n")
        case 466:return String(Calendar(identifier:.iso8601).component(.weekOfYear,from:try parsed(t)))
        case 513:
            let pool="amber coral pearl lake wood rose sail cloud sun mint water moss oak pine fox river stone fern gold bird leaf tree star dusk wolf hill rain salt wind ash sky moon".split(separator:" ")
            return (0..<16).compactMap{_ in pool.randomElement()}.joined(separator:"-")
        case 25,200,218,219,221,239,240,246,247,280,283,284,285,286,309,364,449,450,461:return try CodeLab.run(n,s,e)
        default:throw bad
        }
    }
}
