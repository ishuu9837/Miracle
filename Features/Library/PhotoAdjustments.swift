import SwiftUI

struct PhotoAdjustments:View {
    @Binding var recipe:ImageRecipe
    @State private var drawing=false
    @State private var image:CGImage?
    @State private var error=""
    let preview:URL?
    private func adjustment(_ name:String,_ value:Binding<Double>,_ limits:ClosedRange<Double> = -100...100)->some View {
        VStack {
            HStack {Text(name);Spacer();Text("\(Int(value.wrappedValue))").monospacedDigit().foregroundStyle(.secondary)}
            Slider(value:value,in:limits,step:1).accessibilityLabel(name)
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:16),count:4),spacing:10) {
                adjustment("Exposure",$recipe.tone.exposure)
                adjustment("Highlights",$recipe.tone.highlights)
                adjustment("Shadows",$recipe.tone.shadows)
                adjustment("Vibrance",$recipe.tone.vibrance)
                adjustment("Temperature",$recipe.tone.warmth)
                adjustment("Tint",$recipe.tone.tint)
                adjustment("Grain",$recipe.tone.grain,0...100)
                adjustment("Vignette",$recipe.tone.vignette,0...100)
                adjustment("Straighten °",$recipe.straighten,-45...45)
                Button("Reset tones"){recipe.tone=PhotoTone();recipe.straighten=0}
                Button("Add layer…") {
                    let picker=NSOpenPanel();picker.allowedContentTypes=[.image]
                    if picker.runModal() == .OK,let url=picker.url {recipe.layers.append(PhotoLayer(file:url))}
                }
                Button("Annotate…") {
                    guard let preview else {return}
                    do {image=try ImageEngine.load(preview,maxDimension:1800);drawing=true}
                    catch {self.error=error.localizedDescription}
                }.disabled(preview==nil)
            }.buttonStyle(.bordered)
            if !error.isEmpty {Text(error).foregroundStyle(.secondary)}
            ForEach($recipe.layers) { $layer in
                HStack {
                    Text(layer.file.lastPathComponent).lineLimit(1)
                    Slider(value:$layer.opacity,in:0...1){Text("Opacity")}
                    Slider(value:$layer.scale,in:0.05...2){Text("Scale")}
                    Slider(value:$layer.x,in:0...1){Text("X")}
                    Slider(value:$layer.y,in:0...1){Text("Y")}
                    Button("Remove"){recipe.layers.removeAll{$0.id==layer.id}}
                }
            }
            if !recipe.marks.isEmpty {Button("Clear annotations"){recipe.marks=[]}.buttonStyle(.bordered)}
        }.sheet(isPresented:$drawing) {
            if let image {AnnotationCanvas(image:image,margin:recipe.border+recipe.padding){recipe.marks.append(contentsOf:$0)}}
        }
    }
}

private struct AnnotationCanvas:View {
    let image:CGImage
    let margin:Double
    let save:([PhotoMark])->Void
    @State private var marks=[PhotoMark]()
    @State private var points=[CGPoint]()
    @State private var kind="Arrow"
    @State private var color=MiracleTheme.selected
    @State private var weight=1.0
    @Environment(\.dismiss) private var dismiss
    private var pending:PhotoMark {PhotoMark(kind:kind,points:points,rgb:color.rgb,weight:weight)}
    var body:some View {
        let factor=min(700/Double(image.width),390/Double(image.height))
        let width=Double(image.width)*factor,height=Double(image.height)*factor
        let inset=min(width,height)*margin/(100+2*margin)
        return VStack(spacing:12) {
            HStack {
                Picker("Mark",selection:$kind){ForEach(["Arrow","Line","Rectangle","Ellipse","Highlight","Cover","Brush","Eraser"],id:\.self){Text($0)}}
                ColorPicker("Ink",selection:$color,supportsOpacity:false)
                Slider(value:$weight,in:0.3...8){Text("Width")}
                Button("Undo"){_ = marks.popLast()}.disabled(marks.isEmpty)
            }
            Spacer()
            Image(decorative:image,scale:1).resizable().frame(width:width,height:height)
                .overlay {
                    Canvas { ctx,size in
                        ctx.withCGContext { cg in
                            cg.translateBy(x:0,y:size.height);cg.scaleBy(x:1,y:-1)
                            for m in marks+[pending] {m.draw(cg,w:size.width,h:size.height)}
                        }
                    }.padding(inset).contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance:0).onChanged { v in
                            let p=CGPoint(x:min(1,max(0,(v.location.x-inset)/(width-2*inset))),y:min(1,max(0,(v.location.y-inset)/(height-2*inset))))
                            if points.count<6000 {points.append(p)}
                        }.onEnded {_ in if points.count>1 {marks.append(pending)};points=[]})
                }
            Spacer()
            HStack {
                Text("Draw on the preview. Eraser removes marks from this session.").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel"){dismiss()}.keyboardShortcut(.cancelAction)
                Button("Apply"){save(marks);dismiss()}.disabled(marks.isEmpty).buttonStyle(.borderedProminent)
            }
        }.padding(18).frame(width:750,height:510).preferredColorScheme(.dark)
    }
}
