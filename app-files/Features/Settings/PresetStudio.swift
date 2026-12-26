import SwiftUI

struct PresetStudio: View {
    @ObservedObject var model: AppModel
    @ObservedObject var settings: SettingsStore
    @ObservedObject var store: PresetStore
    @State private var draft = PresetStyle()
    @State private var saved = false
    private var preset: InteractionPreset { settings.preset }
    var body: some View {
        HStack(spacing: 16) {
            VStack(spacing: 14) {
                HStack {
                    Text("Preset Studio").font(.title2.bold())
                    Spacer()
                    Text(preset.shortcut).foregroundStyle(draft.active)
                }
                Picker("Layout",selection: $settings.preset) {
                    ForEach(InteractionPreset.allCases,id: \.self) { Text($0.rawValue).tag($0) }
                }.labelsHidden().frame(maxWidth: .infinity)
                GeometryReader { proxy in
                    let available = proxy.size
                    let ratio = min(available.width/730,available.height/500)
                    PresetPanel(model: model,preset: preset,style: draft,sample: true,hardware: preset == .notch,cameraClearance: preset == .notch ? 32/draft.scale : 0,dismiss: {})
                        .id(preset).fixedSize().scaleEffect(ratio*draft.scale)
                        .position(x: available.width/2,y:available.height/2)
                }
                Label("Sample.png",systemImage: "photo").padding(.horizontal,16).padding(.vertical,9)
                    .background(.white.opacity(0.12),in: Capsule(style:.continuous))
                    .onDrag { NSItemProvider(object: URL(fileURLWithPath: "/Sample.png") as NSURL) }
                Text("Drag the sample over an action to test its highlight.").font(.caption).foregroundStyle(.secondary)
            }.padding(20).frame(maxHeight:.infinity)
                .background(RadialGradient(colors:[draft.active.opacity(0.15),.black.opacity(0.75)],center:.center,startRadius:5,endRadius:300),in:RoundedRectangle(cornerRadius:24,style:.continuous))
            VStack {
                ScrollView {
                    VStack(spacing: 12) {
                        slider("Size",$draft.sizeLevel,-5...5)
                        Text("−5 smaller   ·   0 default   ·   +5 larger").font(.caption).foregroundStyle(.secondary)
                        color("Active highlight",$draft.highlight)
                        DisclosureGroup("Advanced styling") {
                        Picker("Shape",selection:$draft.mask) {
                            ForEach(PresetStyle.Mask.allCases,id:\.self) { Text($0.rawValue.capitalized).tag($0) }
                        }
                        slider("Corners",$draft.radius,12...40)
                        slider("Slots",$draft.slots,4...8)
                        if preset == .wheel {
                            slider("Inner radius",$draft.inner,34...62)
                            slider("Outer radius",$draft.outer,140...180)
                        } else {
                            slider("Padding",$draft.padding,6...20)
                            slider("Spacing",$draft.gap,4...14)
                        }
                        if preset == .notch { slider("Expansion",$draft.expansion,350...490) }
                        Divider()
                        color("Glass tint",$draft.tint)
                        slider("Opacity",$draft.opacity,0.45...1,0.01)
                        slider("Glow",$draft.glow,0...1,0.05)
                        slider("Border",$draft.border,0...1,0.05)
                        slider("Contrast",$draft.contrast,0.5...1,0.05)
                        }
                    }.padding(8)
                }
                if let error = store.error { Text(error).foregroundStyle(.red).font(.caption) }
                HStack {
                    Button("Reset") { draft = PresetStyle(); store.save(draft,for:preset) }
                    Spacer()
                    Button(saved ? "Saved" : "Save preset") { store.save(draft,for:preset); saved = store.error == nil }
                        .buttonStyle(.borderedProminent).tint(draft.active)
                }
            }.frame(width: 280)
        }.padding(14)
        .onAppear { draft = store.style(preset) }
        .onChange(of:preset) { next in draft = store.style(next); saved = false }
        .onChange(of:draft) { _ in saved = false }
    }
    func slider(_ label: String,_ value: Binding<Double>,_ range: ClosedRange<Double>,_ step: Double = 1) -> some View {
        HStack {
            Text(label).frame(width:86,alignment:.leading)
            Slider(value:value,in:range,step:step).accessibilityLabel(label)
            Text(value.wrappedValue.formatted(.number.precision(.fractionLength(0...2)))).monospacedDigit().frame(width:36)
        }.font(.caption)
    }
    func color(_ label: String,_ value: Binding<Int>) -> some View {
        ColorPicker(label,selection: Binding(get: { Color(rgb:value.wrappedValue) },set: { value.wrappedValue = $0.rgb }),supportsOpacity:false)
    }
}
