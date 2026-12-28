import SwiftUI

struct FileControls:View {
    let id:Int
    @Binding var option:String
    @State private var fields=["0","0","640","480"]
    @State private var text=""
    @State private var amount=1.0
    @State private var second=1.0
    static let sliders:[Int:(String,Double,Double,Double,Double)] = [
        605:("Maximum MB",1,512,1,10),623:("Part size · MB",1,512,1,10),641:("Side · px",32,2048,1,480),701:("Clip seconds",1,3600,1,30),536:("Peak %",1,100,1,98),549:("Grid thumbnails",2,36,1,9),519:("Fade in · seconds",0,20,0.1,1),526:("Playback speed",0.25,4,0.05,1),
        527:("Volume multiplier",0,5,0.05,1),528:("Tempo",0.25,4,0.05,1),
        529:("Playback speed",0.25,4,0.05,1),537:("Semitones",-12,12,1,2),
        539:("Silence threshold",0,0.25,0.001,0.01),103:("Margin · pt",0,200,1,20),
        110:("Crop · pt",0,200,1,12),135:("Page",1,5000,1,1),547:("Time · seconds",0,3600,0.1,0)]
    static let choices=[608:["2","3"],621:["type","date"],530:["Medium","Low","720p","1080p"],544:["Mono","Stereo","Swap","Left","Right"],138:["rotate","reverse","duplicate","clean","flatten"],542:["90","180","270","horizontal","vertical"],20:["1","2","3"],21:["1","2","3"]]
    static let boxes=[702:["Left","Top","Width","Height"],703:["Start (sec)","Duration (sec)"],15:["Left","Bottom","Width","Height"],84:["Left","Bottom","Width","Height"],149:["Left","Bottom","Width","Height"],531:["Left","Top","Width","Height"],540:["Width","Height"],154:["Width","Height"],128:["Left","Bottom"]]
    static func issue(_ id:Int,_ value:String)->String? {
        let parts=value.split(whereSeparator:\.isWhitespace)
        if let c=sliders[id] {
            guard let first=parts.first,let n=Double(first),n.isFinite,(c.1...c.2).contains(n),
                  c.3 != 1 || Int(first) != nil else {return "Enter \(c.0) between \(c.1.formatted()) and \(c.2.formatted())."}
        }
        switch id {
        case 610 where value.count != 64 || !value.allSatisfy(\.isHexDigit):return "Paste the 64 hexadecimal characters of the expected SHA-256 checksum."
        case 615,616: if value.isEmpty {return "Enter the exact header of the key column, for example id."}
        case 617,643:
            let sep:Character=id==617 ? ",":"|"
            if value.split(separator:sep,omittingEmptySubsequences:false).count != 2 {return "Fill both fields without an extra separator."}
            if id==617 && value.split(separator:sep).count != 2 {return "Choose two column names."}
        case 637 where value.isEmpty || value.count>=500:return "Enter a question of 1–499 characters."
        case 638 where parts.count != 2:return "Enter two installed language codes, for example en es."
        case 702:
            let b=parts.compactMap{Int($0)}
            guard b.count==4,b.allSatisfy({(0...32768).contains($0)}),b[2]>0,b[3]>0 else {return "Use whole pixels, nonnegative offsets and positive dimensions."}
        case 703:
            guard parts.count==2,let start=Double(parts[0]),let duration=Double(parts[1]),start>=0,duration>0,(start+duration).isFinite else {return "Enter a nonnegative start and a positive duration in seconds."}
        default: break
        }
        return nil
    }
    private func update() {
        if let separator=[617:",",643:"|",638:" ",639:" "][id] {
            option=fields.prefix(2).joined(separator:separator)
        } else if let config=Self.sliders[id] {
            option=config.3==1 ? String(Int(amount)):String(amount)
            if id==519 {option+=" "+String(second)}
        } else if let labels=Self.boxes[id] {
            option=fields.prefix(labels.count).joined(separator:" ")+(id==128 ? " "+text:"")
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            if let config=Self.sliders[id] {
                HStack {
                    Text(config.0).frame(width:145,alignment:.leading)
                    Slider(value:$amount,in:config.1...config.2,step:config.3)
                    Text(amount.formatted(.number.precision(.fractionLength(0...3)))).monospacedDigit().frame(width:76)
                    Stepper(config.0,value:$amount,in:config.1...config.2,step:config.3).labelsHidden()
                }
                if id==519 {
                    HStack {
                        Text("Fade out · seconds").frame(width:145,alignment:.leading)
                        Slider(value:$second,in:0...20,step:0.1)
                        TextField("Seconds",value:$second,format:.number.grouping(.never)).frame(width:76)
                    }
                }
            } else if let list=Self.choices[id] {
                Picker("Mode",selection:$option){ForEach(list,id:\.self){choice in
                    Text(id==608 ? choice+"×" : ["1":"Protanopia","2":"Deuteranopia","3":"Tritanopia"][choice] ?? choice.capitalized).tag(choice)
                }}.pickerStyle(.segmented)
            } else if let labels=Self.boxes[id] {
                HStack {
                    ForEach(labels.indices,id:\.self) { i in
                        VStack(alignment:.leading){Text(labels[i]);TextField(labels[i],text:$fields[i])}
                    }
                    if id==128 {TextField("Text",text:$text)}
                }
            } else if id==617 || id==643 || id==638 || id==639 {
                HStack {
                    TextField([617:"Row column",643:"Artist",638:"From (en)",639:"Locale (en-US)"][id]!,text:$fields[0])
                    if id==639 {
                        Picker("Format",selection:$fields[1]){Text("SRT").tag("srt");Text("VTT").tag("vtt")}
                    } else {TextField([617:"Column header",643:"Description",638:"To (es)"][id] ?? "",text:$fields[1])}
                }
            } else if id==602 {
                Text("Enter one field per line, for example Name=Sam")
                TextEditor(text:$option).frame(height:75)
            } else if [107,155,161].contains(id) {SecureField("Password",text:$option)}
            else {TextField([610:"Expected SHA-256",615:"Key column",616:"Shared key column",624:"Original extension, e.g. pdf",633:"Four corner pairs in pixels",635:"Message to embed, blank to extract",637:"Question about the PDF",102:"Date prefix",104:"Page prefix",105:"Watermark",106:"Bates prefix",124:"Note",130:"Header or footer",158:"Signature",88:"Window title"][id] ?? (ToolEntry.all.first{$0.id==id}?.title ?? "Tool")+" settings",text:$option)}
        }.padding(10).panel()
        .onAppear {
            if let config=Self.sliders[id] {amount=config.4}
            if let list=Self.choices[id] {option=list[0]}
            if [617,643,638,639].contains(id) {fields=id==639 ? ["en-US","srt"] : ["",""]}
            if id==703 {fields=["0","1","0","0"]}
            if [540,154].contains(id) {fields=["1280","720","0","0"]}
            update()
        }
        .onChange(of:amount){_ in update()}.onChange(of:second){_ in update()}
        .onChange(of:fields){_ in update()}.onChange(of:text){_ in update()}
    }
}
