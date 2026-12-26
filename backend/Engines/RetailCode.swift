import CoreGraphics
enum RetailCode {
    static func bars(_ raw:String,upc:Bool)throws -> (String,String) {
        let input=(upc ? "0":"")+raw
        let invalid=AppError.input("Check the digit count and check digit.")
        guard [12,13].contains(input.count),input.allSatisfy({$0.isASCII && $0.isNumber}) else {throw invalid}
        var digits=input.prefix(12).compactMap{$0.wholeNumberValue}
        var sum=0
        for (i,x) in digits.enumerated() {sum += i%2==0 ? x : 3*x}
        let check=(10-sum%10)%10
        if input.count==13 && input.last?.wholeNumberValue != check {throw invalid}
        digits.append(check)
        let parity=Array(["LLLLLL","LLGLGG","LLGGLG","LLGGGL","LGLLGG","LGGLLG","LGGGLL","LGLGLG","LGLGGL","LGGLGL"][digits[0]])
        let left=["0001101","0011001","0010011","0111101","0100011","0110001","0101111","0111011","0110111","0001011"]
        func inverse(_ v:String)->String {String(v.map{$0=="1" ? Character("0") : Character("1")})}
        var code="101"
        for i in 1...6 {
            let part=left[digits[i]]
            code += parity[i-1]=="L" ? part:String(inverse(part).reversed())
        }
        code+="01010"
        for i in 7...12 {code+=inverse(left[digits[i]])}
        return (code+"101",digits.dropFirst(upc ? 1:0).map(String.init).joined())
    }
    static func render(_ raw:String,upc:Bool)throws -> (CGImage,String) {
        let (code,label)=try bars(raw,upc:upc)
        let c=try PictureTools.canvas(714,420)
        c.setFillColor(CGColor(gray:1,alpha:1));c.fill(CGRect(x:0,y:0,width:714,height:420))
        c.setFillColor(CGColor(gray:0,alpha:1))
        for (i,ch) in code.enumerated() where ch=="1" {c.fill(CGRect(x:72+i*6,y:10,width:6,height:400))}
        guard let image=c.makeImage() else {throw AppError.engine("Barcode failed.")};return (image,label)
    }
}
