import SwiftUI

struct OptionProfile:Decodable,Identifiable,Sendable {
    let id,tool:Int
    let title,purpose:String
    let listing:Bool
    let options:[String]
    static let all:[OptionProfile] = {
        #if SWIFT_PACKAGE
        let bundle=Bundle.main.url(forResource:"OptionProfiles",withExtension:"json")==nil ? Bundle.module:Bundle.main
        #else
        let bundle=Bundle.main
        #endif
        guard let url=bundle.url(forResource:"OptionProfiles",withExtension:"json"),
              let data=try? Data(contentsOf:url) else {return []}
        return (try? JSONDecoder().decode([OptionProfile].self,from:data)) ?? []
    }()
    static let byTool=Dictionary(grouping:all,by:\.tool)
    func matches(_ query:String)->Bool {
        query.isEmpty || title.localizedCaseInsensitiveContains(query) || purpose.localizedCaseInsensitiveContains(query) || options.contains{$0.localizedCaseInsensitiveContains(query)}
    }
}

struct OptionReference:View {
    let current:Int
    let open:(ToolEntry)->Void
    @State private var search=""
    @State private var showAll=false
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        let source=showAll ? OptionProfile.all:OptionProfile.byTool[current,default:[]]
        let results=source.filter{$0.matches(search)}
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text("Options reference").font(.title2.bold())
                Spacer()
                Button("Done"){dismiss()}.keyboardShortcut(.cancelAction)
            }
            Text("These are the reference site's specifications. Some controls are still missing in Miracle.").foregroundStyle(.secondary)
            HStack {
                TextField("Search option descriptions",text:$search)
                Picker("Scope",selection:$showAll){Text("This tool").tag(false);Text("All tools").tag(true)}.labelsHidden().pickerStyle(.segmented).frame(width:190)
            }
            ScrollView {
                LazyVStack(alignment:.leading,spacing:12) {
                    if results.isEmpty {Text("No matching reference entries.")}
                    ForEach(results){entry in
                        VStack(alignment:.leading,spacing:9) {
                            HStack {
                                Text(entry.title).font(.headline)
                                if entry.listing {Text("Listing only").font(.caption).foregroundStyle(.secondary)}
                                Spacer()
                                if entry.tool != current,let tool=ToolEntry.available.first(where:{$0.id==entry.tool}) {
                                    Button("Open tool"){dismiss();open(tool)}
                                }
                            }
                            Text(entry.purpose).foregroundStyle(.secondary)
                            ForEach(Array(entry.options.enumerated()),id:\.offset){_,item in
                                HStack(alignment:.firstTextBaseline){Text("•");Text(item)}
                            }
                            if entry.options.isEmpty {Text("The source lists no individual options.").italic()}
                        }.padding(14).frame(maxWidth:.infinity,alignment:.leading).panel().textSelection(.enabled)
                    }
                }
            }.id(search+String(showAll))
        }.padding(22).frame(width:650,height:460).background(MiracleTheme.canvas).tint(MiracleTheme.selected).preferredColorScheme(.dark)
    }
}
