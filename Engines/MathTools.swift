import Foundation
enum MathTools {
    static let hints:[Int:String] = [
        195:"Values, then percentile in Extra (default 50)",197:"Values for population standard deviation",198:"List of values",202:"Pixel size to snap to the nearest 8 pt",217:"Minimum size, maximum size, minimum viewport, maximum viewport in px",231:"Length",263:"Pixels, root font size",305:"Pixels, viewport width",360:"Width, height",365:"Pixel width, pixel height, DPI",373:"Minimum size, maximum size, minimum viewport, maximum viewport in px",375:"Base spacing",380:"Base type size, scale factor",
        395:"Whole amount for a cheque",396:"Square metres",397:"Values",399:"Weight in kg, height in cm",400:"Bytes",401:"Initial value, final value, years",402:"Weight in kg, height in cm, age, activity factor. Mifflin–St Jeor estimates for both equations.",403:"Principal, annual rate %, years, compounds per year",408:"Number of six-sided dice (1–100)",409:"Price, discount %",410:"Seconds",412:"Watts, hours per day, cost per kWh, days",413:"Principal, annual interest %, months",414:"Base, exponent",415:"Whole number 0–170",416:"Numerator, denominator",417:"Distance km, km per litre, cost per litre",418:"Two positive integers",419:"Hourly rate, hours per week, weeks per year",421:"Amount, inflation %, years",423:"Metres",424:"Principal, annual interest %, months",425:"Number, logarithm base",427:"Dividend, divisor",428:"Loan amount, annual rate %, months",429:"Number",430:"Part, total",431:"Old value, new value",433:"Integer up to 1 trillion",434:"A B C for A/B = C/X",436:"Quadratic coefficients a b c",439:"Minimum and maximum integers",441:"Two positive integers",443:"Width and height in pixels",444:"Investment cost, final value",446:"Annual growth %",447:"Distance in km, minutes",448:"Savings goal, saved so far, months left",451:"Principal, annual rate %, years",452:"Monthly deposit, annual rate %, months (beginning of month)",453:"Metres per second",454:"Total bill, number of people",456:"Celsius",457:"Hours, minutes, seconds",459:"Bill, tip %",462:"Cost, quantity",464:"Net amount, tax rate %",465:"Litres",467:"Kilograms",468:"Value and weight pairs",473:"Fixed costs, unit price, unit variable cost",474:"Sales, commission %, base earnings",475:"Conversions, visitors",476:"Cost, clicks",477:"Cost, impressions",479:"Clicks, impressions",481:"Target annual income, expenses, billable hours per year, tax %",484:"Cost, markup %",486:"Revenue, cost",491:"Price, units sold, monthly growth %, months",492:"Revenue, advertising cost"
    ]
    static func run(_ n:Int,_ s:String,_ e:String)throws ->String {
        let bad = AppError.input("Check the numbers and units shown above.")
        let v = try s.split(whereSeparator:{$0.isWhitespace || $0 == "," || $0 == ";"}).map { str -> Double in
            guard let x = Double(str),x.isFinite,abs(x)<=1e15 else {throw bad};return x
        }
        guard let x = v.first else {throw bad}
        let minimum:Int
        switch n {
        case 217,373,402,403,412:minimum=4
        case 365,401,413,417,419,421,424,428,434,436,448,451,452,457,473,481:minimum=3
        case 195,197,198,202,231,375,395,396,397,400,408,410,415,423,429,433,446,453,456,465,467:minimum=1
        default:minimum=2
        }
        guard v.count>=minimum else {throw bad}
        let y = v.count>1 ? v[1] : 0,z = v.count>2 ? v[2] : 0,d = v.count>3 ? v[3] : 0
        func f(_ x:Double)->String {x.isFinite ? String(format:"%.10g",x) : "undefined"}
        func pct(_ x:Double)->String {f(100*x)+"%"}
        func gcd(_ a:Int,_ b:Int)->Int {var i=a,j=b;while j != 0 {(i,j)=(j,i%j)};return i}
        switch n {
        case 195,197,198,397:
            let a=v.sorted(),mean=v.reduce(0,+)/Double(v.count)
            let variance=v.reduce(0){$0+($1-mean)*($1-mean)}/Double(v.count)
            let p = n == 195 ? Double(e) ?? 50 : 50
            guard (0...100).contains(p) else {throw bad}
            let i = p/100*Double(a.count-1),lo=Int(i),hi=Int(ceil(i))
            return "Count \(v.count)\nMean \(f(mean))\nP\(f(p)) \(f(a[lo]+(i-Double(lo))*(a[hi]-a[lo])))\nMinimum \(f(a[0]))\nMaximum \(f(a[a.count-1]))\nPopulation standard deviation \(f(sqrt(variance)))"
        case 202:return f((x/8).rounded()*8)+" px"
        case 217,373:
            guard d>z else {throw bad};let m=(y-x)/(d-z)
            return "clamp(\(f(x))px, calc(\(f(x-m*z))px + \(f(m*100))vw), \(f(y))px)"
        case 231:return f(x*1.61803398875)+" / "+f(x/1.61803398875)
        case 263:return f(x/y)+" rem"
        case 305:return f(100*x/y)+"vw"
        case 360,441,416,418:
            guard x>=0,y>0,x.rounded()==x,y.rounded()==y else {throw bad}
            let g=gcd(Int(x),Int(y))
            if n==418 {return "GCD \(g)\nLCM \(f(x/Double(g)*y))"}
            return String(Int(x)/g)+(n==416 ? "/" : ":")+String(Int(y)/g)
        case 365:return "\(f(x/z)) × \(f(y/z)) inches"
        case 375,380:return (-2...8).map {i in "\(i)   \(f(n==375 ? x*pow(2,Double(i)) : x*pow(y,Double(i)))) px"}.joined(separator:"\n")
        case 395,429:
            let fmt=NumberFormatter();fmt.numberStyle = .spellOut;fmt.locale=Locale(identifier:"en_IN")
            return (fmt.string(from:NSNumber(value:x)) ?? "")+(n==395 ? " only":"")
        case 396:return "\(f(x*10.7639104)) ft²\n\(f(x/4046.8564224)) acres\n\(f(x/10000)) hectares"
        case 399:guard x>0,y>0 else {throw bad};return f(10000*x/y/y)+" kg/m²"
        case 400:return "\(f(x/1024)) KiB\n\(f(x/1048576)) MiB\n\(f(x/1073741824)) GiB\n\(f(x/1000000)) MB"
        case 401:return pct(pow(y/x,1/z)-1)
        case 402:let base = 10*x+6.25*y-5*z;return "Estimated kcal/day\nMale \(f((base+5)*d))\nFemale \(f((base-161)*d))"
        case 403:guard d>0 else {throw bad};return f(x*pow(1+y/100/d,z*d))
        case 408:return (0..<max(1,min(100,Int(x)))).map{_ in String(Int.random(in:1...6))}.joined(separator:", ")+"\n"+(Bool.random() ? "Heads":"Tails")
        case 409:return "Discount \(f(x*y/100))\nNet \(f(x*(1-y/100)))"
        case 410:return "\(Int(x)/3600)h \(Int(x)%3600/60)m \(Int(x)%60)s"
        case 412:return f(x/1000*y*z*d)
        case 413,424,428:
            guard x>0,z>0,y>=0 else {throw bad}
            let rate=y/1200,payment=rate==0 ? x/z : x*rate/(1-pow(1+rate,-z))
            return "Monthly payment \(f(payment))\nTotal \(f(payment*z))\nInterest \(f(payment*z-x))"
        case 414:return "Power \(f(pow(x,y)))\nRoot \(f(pow(x,1/y)))"
        case 415:guard (0...170).contains(x),x.rounded()==x else {throw bad};return f((0..<Int(x)).reduce(1.0){$0*Double($1+1)})
        case 417:return f(x/y*z)
        case 419:return f(x*y*z)+" annually"
        case 421:return f(x*pow(1+y/100,z))
        case 423:return "\(f(x/1000)) km\n\(f(x/0.3048)) ft\n\(f(x/1609.344)) mi\n\(f(x/0.0254)) in"
        case 425:return f(log(x)/log(y))
        case 427:return f(x.truncatingRemainder(dividingBy:y))
        case 430,475,479:return pct(x/y)
        case 431:return pct((y-x)/x)
        case 433:
            guard x>=0,x<=1e12,x.rounded()==x else {throw bad}
            var i=2
            while i*i<=Int(x) {if Int(x)%i==0 {return "Composite, divisible by \(i)"};i+=1}
            return x>=2 ? "Prime":"Not prime"
        case 434:return f(y*z/x)
        case 436:
            guard x != 0 else {throw bad}
            let delta = y*y-4*x*z
            return delta<0 ? "\(f(-y/(2*x))) ± \(f(sqrt(-delta)/abs(2*x)))i" : "\(f((-y+sqrt(delta))/(2*x))), \(f((-y-sqrt(delta))/(2*x)))"
        case 439:guard x<=y else {throw bad};return String(Int.random(in:Int(x)...Int(y)))
        case 443:return "\(f(x*y/1e6)) megapixels\n\(f(hypot(x,y))) diagonal pixels"
        case 444:return pct((y-x)/x)
        case 484:return "Selling price "+f(x*(1+y/100))+"\nMarkup "+f(x*y/100)
        case 446:return f(72/x)+" years"
        case 447:return f(y/x)+" min/km"
        case 448:return f((x-y)/z)+" per month"
        case 451:return f(x*y*z/100)
        case 452:let r=y/1200;return f(r==0 ? x*z : x*(pow(1+r,z)-1)/r*(1+r))
        case 453:return "\(f(x*3.6)) km/h\n\(f(x/0.44704)) mph"
        case 454,462,476,492:return f(x/y)
        case 456:return "\(f(32+x*1.8)) °F\n\(f(x+273.15)) K"
        case 457:return f(x*3600+y*60+z)+" seconds"
        case 459,464:return "Added \(f(x*y/100))\nTotal \(f(x*(1+y/100)))"
        case 465:return "\(f(x*1000)) mL\n\(f(x/3.785411784)) US gallons"
        case 467:return "\(f(x*1000)) g\n\(f(x/0.45359237)) lb"
        case 468:
            guard v.count%2==0 else {throw bad}
            var total=0.0,weights=0.0
            for i in stride(from:0,to:v.count,by:2){total+=v[i]*v[i+1];weights+=v[i+1]}
            return f(total/weights)
        case 473:guard y>z else {throw bad};let units=ceil(x/(y-z));return "Units "+f(units)+"\nRevenue "+f(units*y)+" units"
        case 474:return "Commission "+f(x*y/100)+"\nTotal earnings "+f(z+x*y/100)
        case 477:return f(1000*x/y)
        case 481:
            guard z>0,d>=0,d<100 else {throw bad}
            let rate=(x/(1-d/100)+y)/z
            return "Hourly rate "+f(rate)+"\nDay rate (8 hours) "+f(rate*8)
        case 486:
            guard x>0,y>0 else {throw bad}
            return "Profit "+f(x-y)+"\nMargin "+pct((x-y)/x)+"\nMarkup "+pct((x-y)/y)
        case 491:
            guard d>=0,d<=1200,d.rounded()==d,z >= -100 else {throw bad}
            return "Current revenue "+f(x*y)+"\nProjected revenue "+f(x*y*pow(1+z/100,d))
        default:throw bad
        }
    }
}
