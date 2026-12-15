import SwiftUI

struct EditorControls:View {
    let id:Int
    @Binding var options:EditorOptions
    func menu(_ label:String,_ selection:Binding<String>,_ choices:[String])->some View {
        Picker(label,selection:selection){ForEach(choices,id:\.self){Text($0).tag($0)}}.fixedSize()
    }
    @ViewBuilder var find:some View {
        TextField("Find",text:$options.search)
        TextField("Replace with",text:$options.replace)
        Toggle("Regex",isOn:$options.regex)
        Toggle("Ignore case",isOn:$options.fold)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            if EditorOptions.jsonIDs.contains(id) {
                HStack {
                    menu("Mode",$options.action,["Format","Minify","Validate","Explore","Convert"])
                    if options.action=="Format" || options.action=="Explore" {menu("Indent",$options.indent,["2 spaces","4 spaces","Tabs"])}
                    Toggle("Sort keys",isOn:$options.sorted)
                    Toggle("JSON Lines",isOn:$options.lines)
                }
                if options.action=="Explore" {TextField("JSON path, e.g. $.items[0].name",text:$options.search)}
                if options.action=="Convert" {Text("Flatten nested JSON into dot-separated paths.").foregroundStyle(.secondary)}
            } else if EditorOptions.csvIDs.contains(id) {
                HStack {
                    menu("Mode",$options.action,["Format","Clean","Sort","Duplicates"])
                    menu("Separator",$options.separator,["Comma","Tab","Semicolon","Pipe"])
                    Toggle("Quote all",isOn:$options.quote)
                    Toggle("CRLF",isOn:$options.crlf)
                    Toggle("Trim cells",isOn:$options.trim)
                }
                HStack {
                    TextField("Column name",text:$options.column)
                    if options.action=="Clean" {TextField("Rename to",text:$options.rename)}
                    else {TextField("Filter rows",text:$options.search)}
                    if options.action=="Sort" {Toggle("Descending",isOn:$options.descending)}
                    if options.action != "Duplicates" {Toggle("Deduplicate",isOn:$options.dedup)}
                    Toggle("Skip empty rows",isOn:$options.empty)
                }
                if options.action=="Clean" {HStack {find;Toggle("Whole cell",isOn:$options.whole)}}
            } else {
                HStack {
                    switch id {
                    case 232:
                        menu("Algorithm",$options.action,["Hashes","HMAC SHA-256","HMAC SHA-384","HMAC SHA-512"])
                        if options.action != "Hashes" {SecureField("Secret key",text:$options.key)}
                    case 304:
                        menu("Type",$options.idKind,["UUID v4","UUID v7","Nano ID","Inspect"])
                        if options.idKind != "Inspect" {
                            Text("Count")
                            TextField("Count",value:$options.count,format:.number.grouping(.never)).frame(width:66)
                            if options.idKind=="Nano ID" {Stepper("Length \(options.length)",value:$options.length,in:4...64)}
                            else {
                                Toggle("Uppercase",isOn:$options.uppercase)
                                Toggle("No hyphens",isOn:$options.plain)
                                Toggle("Braces",isOn:$options.braces)
                            }
                        }
                    case 326:find
                    case 356:
                        Toggle("Email",isOn:$options.addresses);Toggle("Phone",isOn:$options.phones);Toggle("Card numbers",isOn:$options.cards)
                        TextField("Names or phrases, separated by commas",text:$options.search)
                    case 341,350:
                        Toggle("Trim lines",isOn:$options.trim)
                        if id==350 {Toggle("Descending",isOn:$options.descending)}
                        else {Toggle("Ignore case",isOn:$options.fold)}
                    case 340,353:Stepper("Reading speed \(options.speed) words/min",value:$options.speed,in:50...800,step:10)
                    case 514...517:
                        Stepper("Length \(options.length) \(id>=516 ? "bytes":"characters")",value:$options.length,in:1...4096)
                        if id>=516 {menu("Encoding",$options.encoding,["Base64","Base64URL","Hex"])}
                        if id==514 {Text("Estimated entropy  \(Int(Double(options.length)*log2(72))) bits").foregroundStyle(.secondary)}
                    default:EmptyView()
                    }
                }
            }
        }.textFieldStyle(.roundedBorder).toggleStyle(.checkbox).padding(10).frame(maxWidth:.infinity,alignment:.leading).panel()
    }
}
