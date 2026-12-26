import SwiftUI

struct CalculatorDesk:View {
    let tool:ToolEntry
    @State private var fields=["","","",""]
    @State private var result=""
    @State private var value="50"
    @State private var error=""
    private var labels:[String] {
        switch tool.id {
        case 195,197,198,397:return ["Values separated by spaces or commas"]
        case 418,441:return ["First integer","Second integer"]
        case 434:return ["A","B","C"]
        case 436:return ["a","b","c"]
        case 439:return ["Minimum","Maximum"]
        case 443:return ["Width in pixels","Height in pixels"]
        case 468:return ["Value and weight pairs"]
        default:return (MathTools.hints[tool.id] ?? "").components(separatedBy:", ").prefix(4).map{$0.prefix(1).uppercased()+$0.dropFirst()}
        }
    }
    private func recalculate() {
        error="";result=""
        guard fields.prefix(labels.count).allSatisfy({!$0.isEmpty}) else {return}
        do {result=try MathTools.run(tool.id,fields.prefix(labels.count).joined(separator:" "),value)}
        catch {self.error=error.localizedDescription}
    }
    var body:some View {
        HStack(alignment:.top,spacing:18) {
            ScrollView {
                VStack(alignment:.leading,spacing:14) {
                    ForEach(labels.indices,id:\.self){ i in
                        Text(labels[i]).font(.headline)
                        TextField("Enter value",text:$fields[i]).controlSize(.large)
                    }
                    if tool.id==195 {TextField("Percentile",text:$value)}
                    if tool.id==408 || tool.id==439 {Button("Generate",action:recalculate).buttonStyle(.borderedProminent)}
                    Button("Clear"){fields=["","","",""];value="50"}.buttonStyle(.bordered)
                }.padding(18).panel()
            }.frame(width:320)
            VStack(alignment:.leading,spacing:16) {
                HStack {
                    Text("Result").font(.title2.bold())
                    Spacer()
                    Button("Copy"){NSPasteboard.general.clearContents();NSPasteboard.general.setString(result,forType:.string)}.disabled(result.isEmpty)
                    Button("Save…") {
                        let panel=NSSavePanel();panel.nameFieldStringValue=tool.title+".txt"
                        if panel.runModal()==(.OK),let url=panel.url {
                            do {try result.write(to:url,atomically:true,encoding:.utf8)} catch {self.error=error.localizedDescription}
                        }
                    }.disabled(result.isEmpty)
                }.buttonStyle(.bordered)
                if !error.isEmpty {Text(error)}
                ScrollView {
                    Text(result.isEmpty ? "Enter the values to see a result.":result).font(.title3.monospacedDigit()).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
                }
            }.padding(20).panel()
        }.onChange(of:fields){_ in recalculate()}.onChange(of:value){_ in recalculate()}
    }
}

struct BillDraft {
    static let ids:Set<Int>=[478,480,483,485,487,488,489,490,493,494]
    struct Row:Identifiable {
        let id=UUID()
        var label="",quantity="1",rate="0"
    }
    var rows=[Row()]
    var sender="",client="",number="",currency="INR",tax="0",discount="0",notes=""
    var issued=Date(),validUntil=Date()
    func document(_ tool:ToolEntry)throws->String {
        func positive(_ text:String)throws->Decimal {
            let clean=text.trimmingCharacters(in:.whitespaces)
            guard clean.range(of:#"^\d{1,12}(\.\d{1,4})?$"#,options:.regularExpression) != nil,
                  let number=Decimal(string:clean,locale:Locale(identifier:"en_US_POSIX")) else {throw AppError.input("Enter positive amounts with up to four decimal places.")}
            return number
        }
        func rounded(_ amount:Decimal)->Decimal {var x=amount,y=Decimal();NSDecimalRound(&y,&x,2,.plain);return y}
        let packing=tool.id==485
        let formatter=NumberFormatter()
        formatter.locale=Locale(identifier:"en_US_POSIX")
        formatter.minimumFractionDigits=2;formatter.maximumFractionDigits=2
        func money(_ amount:Decimal)->String {currency+" "+(formatter.string(from:amount as NSDecimalNumber) ?? "\(amount)")}
        var lines=[tool.title.replacingOccurrences(of:" Generator",with:"").uppercased()+"   "+number,issued.formatted(date:.abbreviated,time:.omitted)]
        if tool.id==489 {lines.append("Valid through "+validUntil.formatted(date:.abbreviated,time:.omitted))}
        lines+=["","From  "+sender,"To  "+client,""]
        var subtotal=Decimal()
        for (i,row) in rows.enumerated() {
            let quantity=try positive(row.quantity)
            var line="\(i+1).  \(row.label)    \(quantity)"+(tool.id==494 ? " hours":"")
            if !packing {
                let rate=try positive(row.rate)
                let amount=rounded(rate*quantity)
                subtotal+=amount
                line+=" × "+money(rate)+"     "+money(amount)
            }
            lines.append(line)
        }
        if !packing {
            let d=try positive(discount),t=try positive(tax)
            guard d<=100,t<=100 else {throw AppError.input("Percentages must be 0–100.")}
            let reduction=rounded(subtotal*d/100),charge=rounded((subtotal-reduction)*t/100)
            lines+=["","Subtotal   "+money(subtotal),"Discount (\(d)%)   −"+money(reduction),"Tax (\(t)%)   "+money(charge),"Total   "+money(subtotal-reduction+charge)]
        }
        return (lines+["",notes]).joined(separator:"\n")
    }
}

struct BillDesk:View {
    let tool:ToolEntry
    @State private var draft=BillDraft()
    @State private var error=""
    private func save(_ value:String,pdf:Bool) {
        let panel=NSSavePanel();panel.nameFieldStringValue=tool.title+(pdf ? ".pdf":".txt")
        guard panel.runModal() == .OK,let url=panel.url else {return}
        do {
            if pdf {
                let temp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".pdf")
                defer {try? FileManager.default.removeItem(at:temp)}
                try DocumentEngine.render(value,to:temp)
                try Data(contentsOf:temp).write(to:url,options:.atomic)
            } else {try value.write(to:url,atomically:true,encoding:.utf8)}
            error=""
        } catch {self.error=error.localizedDescription}
    }
    var body:some View {
        HStack(spacing:18) {
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    TextField("Document number",text:$draft.number)
                    DatePicker("Issue date",selection:$draft.issued,displayedComponents:.date)
                    if tool.id==489 {DatePicker("Valid through",selection:$draft.validUntil,displayedComponents:.date)}
                    TextField("From",text:$draft.sender)
                    TextField("To",text:$draft.client)
                    Divider()
                    Text(tool.id==494 ? "Description  ·  Hours  ·  Rate":tool.id==485 ? "Item  ·  Quantity":"Item  ·  Quantity  ·  Price").bold()
                    ForEach($draft.rows){ $row in
                        HStack {
                            TextField("Description",text:$row.label)
                            TextField("Qty",text:$row.quantity).frame(width:50)
                            if tool.id != 485 {TextField("Price",text:$row.rate).frame(width:74)}
                            Button {draft.rows.removeAll{$0.id==row.id}} label:{Image(systemName:"minus.circle")}.disabled(draft.rows.count<2)
                        }
                    }
                    Button("Add item"){draft.rows.append(.init())}.buttonStyle(.bordered)
                    if tool.id != 485 {
                        TextField("Currency",text:$draft.currency)
                        HStack {Text("Discount %");TextField("0",text:$draft.discount);Text("Tax %");TextField("0",text:$draft.tax)}
                    }
                    TextField("Notes or terms",text:$draft.notes,axis:.vertical)
                    Button("Reset"){draft=BillDraft()}.buttonStyle(.bordered)
                }.padding(16).panel()
            }.frame(minWidth:345,maxWidth:450)
            VStack {
                if let text=try? draft.document(tool) {
                    ScrollView {Text(text).font(.body.monospacedDigit()).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).padding(20)}.panel()
                    HStack {
                        Button("Copy"){NSPasteboard.general.clearContents();NSPasteboard.general.setString(text,forType:.string)}
                        Button("Save text…"){save(text,pdf:false)}
                        Button("Export PDF…"){save(text,pdf:true)}.buttonStyle(.borderedProminent)
                    }.buttonStyle(.bordered)
                } else {Text("Check quantities, rates and percentages.").frame(maxWidth:.infinity)}
                if !error.isEmpty {Text(error)}
            }
        }
    }
}
