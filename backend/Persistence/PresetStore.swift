import SwiftUI

enum MiracleTheme {
    static var version: String {
        guard Bundle.main.bundleIdentifier == "local.miracle.converter",
              let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        else { return "2.0.9" }
        return version
    }
    @MainActor static let logo:NSImage = {
        #if SWIFT_PACKAGE
        if let url=Bundle.module.url(forResource:"BrandLogo",withExtension:"png"),let image=NSImage(contentsOf:url) {return image}
        #endif
        return NSImage(named:"BrandLogo") ?? NSApp.applicationIconImage
    }()
    static let canvas = Color(rgb:0x000000)
    static let glass = Color(rgb:0x101010)
    static let selected = Color(rgb:0x5468FF)
    static let text = Color(rgb:0xF5F5F7)
}

struct PresetStyle: Codable, Equatable {
    enum Mask: String, CaseIterable, Codable { case pill, squircle, softCircle, compact }
    var mask = Mask.squircle
    var radius = 26.0, outer = 164.0, inner = 42.0, padding = 12.0, gap = 10.0
    var sizeLevel:Double {
        get { min(5,max(-5,((scale-1)*20).rounded())) }
        set { scale = 1 + min(5,max(-5,newValue.rounded()))/20 }
    }
    var scale = 1.0, expansion = 400.0, slots = 6.0
    var highlight = 0x4864FF, tint = 0x101010
    var opacity = 0.79, glow = 0.65, border = 0.45, contrast = 0.95
    // Retain legacy colour fields for Codable compatibility only.
    static let selection = Color(white: 0.94)
    static let selectionText = Color.black
    var active: Color { Self.selection }
    var onActive: Color { Self.selectionText }
    var corner: Double {
        switch mask {
        case .pill: 300
        case .softCircle: radius * 2
        case .compact: radius * 0.65
        case .squircle: radius
        }
    }
    var valid: Bool {
        (12...40).contains(radius) && (140...180).contains(outer) && (34...62).contains(inner)
        && (6...20).contains(padding) && (4...14).contains(gap) && (0.75...1.25).contains(scale)
        && (350...490).contains(expansion) && (4...8).contains(slots)
        && [opacity, glow, border, contrast].allSatisfy { (0...1).contains($0) }
    }
}
extension Color {
    init(rgb: Int) {
        self.init(.sRGB, red: Double(rgb >> 16 & 255)/255, green: Double(rgb >> 8 & 255)/255, blue: Double(rgb & 255)/255)
    }
    var rgb: Int {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return 0x4864FF }
        return [c.redComponent,c.greenComponent,c.blueComponent].reduce(0) { $0 * 256 + Int((min(1,max(0,$1))*255).rounded()) }
    }
}

@MainActor final class PresetStore: ObservableObject {
    @Published private(set) var styles: [String:PresetStyle] = [:]
    @Published var error: String?
    let file: URL
    init(file: URL = URL.applicationSupportDirectory.appending(path: "Miracle/presets.json")) {
        self.file = file
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            let data = try Data(contentsOf: file)
            guard data.count < 50000 else { throw AppError.input("Preset file exceeds 50 KB.") }
            let saved = try JSONDecoder().decode([String:PresetStyle].self, from: data)
            styles = saved.filter { InteractionPreset(rawValue: $0.key) != nil && $0.value.valid }.mapValues { original in
                var style = original
                if style.highlight == 0xC51E3A || style.highlight == 0xFFA94D || style.highlight == 0xD97757 {style.highlight = 0x4864FF}
                if style.tint == 0x141418 {style.tint = 0x101010}
                return style
            }
        } catch { self.error = error.localizedDescription }
    }
    func style(_ preset: InteractionPreset) -> PresetStyle { styles[preset.rawValue] ?? PresetStyle() }
    func save(_ style: PresetStyle, for preset: InteractionPreset) {
        do {
            var next = styles
            next[preset.rawValue] = style
            let data = try JSONEncoder().encode(next)
            guard style.valid, data.count < 50000 else { throw AppError.input("Invalid preset geometry or size.") }
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
            styles = next
            error = nil
        } catch { self.error = error.localizedDescription }
    }
}
