import Foundation
import CryptoKit

enum CodeLab {
    static let hints = [
        25:"Enter a CSS dot color. Extra sets the grid spacing in pixels.",
        200:"Flat YAML mappings with plain keys or JSON. JSON output is also valid YAML flow syntax.",
        309:"Flat YAML mapping or JSON object. Values use JSON-compatible flow syntax.",
        218:"Simple CSS blocks. Check output before use.",219:"Compact simple CSS. Preserves quoted strings.",
        239:"Indent simple HTML tags. Avoid raw scripts and preformatted content.",240:"Remove whitespace between HTML tags. Check inline spacing.",
        221:"Simple curl URL or curl -X METHOD URL. Generates fetch code offline.",
        246:"Enter two IPv4 addresses separated by a space.",
        247:"IPv6 address with prefix, e.g. 2001:db8::1/64.",
        280:"Format basic SQL clauses without comments.",283:"Compact basic SQL without comments.",
        284:"Generate an Ed25519 OpenSSH key pair. The private key is unencrypted. Keep it private.",
        285:"IPv4 address with prefix, e.g. 192.168.2.7/24.",
        286:"IPv4 CIDR block. Enter a longer prefix in Extra, up to 4096 subnets.",
        364:"SVG noise texture as CSS. Enter a frequency between 0 and 1.",
        449:"Arithmetic, powers, pi, sqrt, log, ln and trigonometry in radians.",
        450:"Arithmetic, powers, pi, sqrt, log, ln and trigonometry. Enter deg in Extra for degrees.",
        461:"Enter a number and two units, e.g. 12 mi km. Supports mm cm m km in ft yd mi mg g kg oz lb s min h d ml l gal C F K."
    ]
    static let bad = AppError.input("Check the input format and supported options.")
    static func run(_ n:Int,_ s:String,_ e:String)throws -> String {
        let t=s.trimmingCharacters(in:.whitespacesAndNewlines)
        let a=t.split(whereSeparator:\.isWhitespace).map(String.init)
        switch n {
        case 25:
            let size=min(200,max(4,Int(e) ?? 18))
            return "background: radial-gradient(\(t.isEmpty ? "#FFA94D":t) 1.5px, transparent 1.6px) 0 0 / \(size)px \(size)px;"
        case 364:
            let f=min(1,max(0.01,Double(t) ?? 0.7))
            let svg="<svg xmlns='http://www.w3.org/2000/svg' width='160' height='160'><filter id='n'><feTurbulence type='fractalNoise' baseFrequency='\(f)' numOctaves='3'/></filter><rect width='100%' height='100%' filter='url(#n)'/></svg>"
            return "background-image: url(data:image/svg+xml;base64,\(Data(svg.utf8).base64EncodedString()));"
        case 200,309:
            var dict=[String:Any]()
            if let json=try? JSONSerialization.jsonObject(with:Data(t.utf8)) as? [String:Any] {dict=json}
            else {
                for line in t.split(whereSeparator:\.isNewline) where !line.hasPrefix("#") {
                    let parts=line.split(separator:":",maxSplits:1,omittingEmptySubsequences:false)
                    guard parts.count==2,line.first?.isWhitespace==false else {throw bad}
                    let key=parts[0].trimmingCharacters(in:.whitespaces),v=parts[1].trimmingCharacters(in:.whitespaces)
                    guard !key.isEmpty,dict[key]==nil,!v.isEmpty else {throw bad}
                    dict[key]=(try? JSONSerialization.jsonObject(with:Data(v.utf8),options:.fragmentsAllowed)) ?? v
                }
            }
            func encode(_ x:Any)throws->String {String(decoding:try JSONSerialization.data(withJSONObject:x,options:[.sortedKeys,.fragmentsAllowed,.prettyPrinted]),as:UTF8.self)}
            if n==200 && !t.hasPrefix("{") {return try encode(dict)}
            return try dict.keys.sorted().map {try encode($0)+": "+encode(dict[$0]!)}.joined(separator:"\n")
        case 221:
            guard a.first=="curl",a.count==2 || (a.count==4 && a[1]=="-X"),let url=a.last,["https","http"].contains(URL(string:url)?.scheme ?? "") else {throw bad}
            let method=a.count==2 ? "GET":a[2]
            func literal(_ x:String)throws->String {String(decoding:try JSONEncoder().encode(x),as:UTF8.self)}
            return try "fetch("+literal(url)+", {method: "+literal(method)+"})"
        case 239,240:
            let compact=t.replacingOccurrences(of:">\\s+<",with:"><",options:.regularExpression)
            if n==240 {return compact}
            var depth=0
            return compact.replacingOccurrences(of:"><",with:">\n<").components(separatedBy:"\n").map { line in
                if line.hasPrefix("</") {depth=max(0,depth-1)}
                let result=String(repeating:"  ",count:depth)+line
                if line.hasPrefix("<"),!line.contains("</"),!line.hasSuffix("/>"),!line.hasPrefix("<!") {depth=min(16,depth+1)}
                return result
            }.joined(separator:"\n")
        case 218,219,280,283:
            guard !t.contains("/*"),n<280 || !t.contains("--") else {throw bad}
            let re=try NSRegularExpression(pattern:#"'(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*"|\w+|\s+|."#)
            var result="",space=false,depth=0
            for m in re.matches(in:t,range:NSRange(t.startIndex...,in:t)) {
                let v=(t as NSString).substring(with:m.range)
                if v.first?.isWhitespace==true {space=true;continue}
                if n==280 && ["FROM","WHERE","JOIN","GROUP","ORDER","HAVING","LIMIT","VALUES","SET","UNION"].contains(v.uppercased()) {result+="\n";space=false}
                if n==218 && v=="}" {depth=max(0,depth-1);if !result.hasSuffix("\n"){result+="\n"}}
                if result.hasSuffix("\n") {result+=String(repeating:"  ",count:depth)}
                else if space {result+=" "}
                result+=v;space=false
                if n==218 && ["{","}",";"].contains(v) {result+="\n";if v=="{" {depth=min(16,depth+1)}}
            }
            return result
        case 246,247,285,286:return try network(n,t,e)
        case 284:
            func word(_ v:UInt32)->Data {withUnsafeBytes(of:v.bigEndian){Data($0)}}
            func field(_ v:Data)->Data {word(UInt32(v.count))+v}
            let k=Curve25519.Signing.PrivateKey(),p=k.publicKey.rawRepresentation
            let kind=field(Data("ssh-ed25519".utf8)),pub=kind+field(p)
            let check=word(UInt32.random(in:0 ... .max))
            var body=check+check+pub+field(k.rawRepresentation+p)+word(0)
            var i:UInt8=1
            while body.count%8 != 0 {body.append(i);i+=1}
            let none=field(Data("none".utf8))
            let header=Data("openssh-key-v1\0".utf8)+none+none+word(0)+word(1)
            let secret=(header+field(pub)+field(body)).base64EncodedString(options:[.lineLength64Characters,.endLineWithLineFeed])
            return "ssh-ed25519 \(pub.base64EncodedString())\n\n-----BEGIN OPENSSH PRIVATE KEY-----\n\(secret)\n-----END OPENSSH PRIVATE KEY-----\n"
        case 449,450:
            guard t.count<512 else {throw bad}
            var parser=Formula(chars:Array(t.lowercased()),degrees:n==450 && e=="deg")
            let value=try parser.parse(0)
            guard parser.peek==nil,value.isFinite else {throw bad}
            return String(format:"%.14g",value)
        case 461:
            guard a.count==3,let v=Double(a[0]),v.isFinite else {throw bad}
            let x=a[1].lowercased(),y=a[2].lowercased()
            let groups:[[String:Double]]=[["mm":0.001,"cm":0.01,"m":1,"km":1000,"in":0.0254,"ft":0.3048,"yd":0.9144,"mi":1609.344],["mg":0.001,"g":1,"kg":1000,"oz":28.349523125,"lb":453.59237],["s":1,"min":60,"h":3600,"d":86400],["ml":1,"l":1000,"gal":3785.411784]]
            for group in groups {if let f=group[x],let g=group[y] {return String(format:"%.12g",v*f/g)+" "+a[2]}}
            guard [x,y].allSatisfy({["c","f","k"].contains($0)}) else {throw bad}
            let c=x=="f" ? (v-32)*5/9 : x=="k" ? v-273.15:v
            return String(format:"%.12g",y=="f" ? c*9/5+32:y=="k" ? c+273.15:c)+" "+a[2]
        default:throw bad
        }
    }
    struct Formula {
        let chars:[Character],degrees:Bool
        var index=0
        var peek:Character? {mutating get {while index<chars.count && chars[index].isWhitespace {index+=1};return index<chars.count ? chars[index]:nil}}
        mutating func parse(_ minPower:Int)throws->Double {
            guard let c=peek else {throw bad}
            var value:Double
            if c=="-" || c=="+" {index+=1;value=try parse(3)*(c=="-" ? -1:1)}
            else if c.isNumber || c=="." {
                let start=index
                while index<chars.count && (chars[index].isNumber || chars[index]==".") {index+=1}
                guard let d=Double(String(chars[start..<index])) else {throw bad};value=d
            } else {
                let start=index
                while index<chars.count && chars[index].isLetter {index+=1}
                let name=String(chars[start..<index])
                if name=="pi" || name=="π" {value = .pi}
                else {
                    guard peek=="(" else {throw bad};index+=1
                    let x=try parse(0);guard peek==")" else {throw bad};index+=1
                    let rad=degrees ? x * .pi/180:x
                    switch name {
                    case "":value=x
                    case "sqrt":value=sqrt(x)
                    case "ln":value=log(x)
                    case "log":value=log10(x)
                    case "sin":value=sin(rad)
                    case "cos":value=cos(rad)
                    case "tan":value=tan(rad)
                    case "abs":value=abs(x)
                    default:throw bad
                    }
                }
            }
            while let op=peek,let power=["+":1,"-":1,"*":2,"/":2,"^":3][String(op)],power>=minPower {
                index+=1
                let rhs=try parse(power+(op=="^" ? 0:1))
                switch op {case "+":value+=rhs;case "-":value-=rhs;case "*":value*=rhs;case "/":value/=rhs;default:value=pow(value,rhs)}
            }
            return value
        }
    }
    static func network(_ n:Int,_ t:String,_ e:String)throws->String {
        let parts=t.split(whereSeparator:{$0=="/" || $0.isWhitespace}).map(String.init)
        guard parts.count==2 else {throw bad}
        if n==247 {
            var bytes=[UInt8](repeating:0,count:16)
            guard inet_pton(AF_INET6,parts[0],&bytes)==1,let p=Int(parts[1]),(0...128).contains(p) else {throw bad}
            for bit in p..<128 {bytes[bit/8] &= ~(128 >> (bit%8))}
            var buffer=[CChar](repeating:0,count:46)
            guard inet_ntop(AF_INET6,&bytes,&buffer,46) != nil else {throw bad}
            return String(decoding:buffer.prefix{$0 != 0}.map{UInt8(bitPattern:$0)},as:UTF8.self)+"/\(p)\nHost bits \(128-p)"
        }
        func ip(_ s:String)throws->UInt64 {var v:UInt32=0;guard inet_pton(AF_INET,s,&v)==1 else {throw bad};return UInt64(v.bigEndian)}
        func label(_ x:UInt64)->String {[24,16,8,0].map{String((x >> $0)&255)}.joined(separator:".")}
        var lo=try ip(parts[0])
        var rows=[String]()
        if n==246 {
            let hi=try ip(parts[1]);guard lo<=hi else {throw bad}
            while lo<=hi {
                let bits=min(lo.trailingZeroBitCount,63-(hi-lo+1).leadingZeroBitCount)
                rows.append(label(lo)+"/\(32-bits)");lo+=1<<bits
            }
        } else {
            guard let p=Int(parts[1]),(0...32).contains(p) else {throw bad}
            let size:UInt64=1<<(32-p)
            lo=lo/size*size
            if n==285 {return "\(label(lo))/\(p)\nLast \(label(lo+size-1))\nMask \(label((1<<32)-size))\nAddresses \(size)"}
            guard let q=Int(e),q>p,q<=32,q-p<=12 else {throw bad}
            for i in 0..<(1<<(q-p)) {rows.append(label(lo+(UInt64(i)<<(32-q)))+"/\(q)")}
        }
        return rows.joined(separator:"\n")
    }
}
