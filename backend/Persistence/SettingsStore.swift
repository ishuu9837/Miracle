import Foundation
import Combine

@MainActor final class SettingsStore: ObservableObject {
    @Published var preset: InteractionPreset { didSet { defaults.set(preset.rawValue, forKey: "interaction.preset") } }
    var hasOpenedBefore: Bool {
        get { defaults.bool(forKey: "onboarding.hasOpened") }
        set { defaults.set(newValue, forKey: "onboarding.hasOpened") }
    }
    @Published var historyEnabled: Bool { didSet { defaults.set(historyEnabled, forKey: "history.enabled") } }
    @Published var quality: Double { didSet { defaults.set(quality, forKey: "defaults.image.quality") } }
    @Published var terminalApp: String { didSet { defaults.set(terminalApp, forKey: "terminal.app") } }
    @Published var outputFolder: URL? {
        didSet {
            defaults.set(try? outputFolder?.bookmarkData(options: .minimalBookmark), forKey: "output.folderBookmark")
        }
    }
    @Published var showInDock: Bool {
        didSet { defaults.set(showInDock, forKey: "appearance.dock") }
    }
    @Published var wheel:WheelPreferences {
        didSet { defaults.set(try? JSONEncoder().encode(wheel),forKey:"wheel.preferences.181") }
    }
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        showInDock = defaults.object(forKey:"appearance.dock") as? Bool ?? true
        wheel=defaults.data(forKey:"wheel.preferences.181").flatMap {try? JSONDecoder().decode(WheelPreferences.self,from:$0)} ?? WheelPreferences()
        preset = InteractionPreset(rawValue: defaults.string(forKey: "interaction.preset") ?? "") ?? .wheel
        terminalApp = defaults.string(forKey: "terminal.app") == "com.googlecode.iterm2" ? "com.googlecode.iterm2" : "com.apple.Terminal"
        historyEnabled = defaults.object(forKey: "history.enabled") as? Bool ?? true
        let saved = defaults.object(forKey: "defaults.image.quality") as? Double ?? 0.8
        quality = (0.1...1).contains(saved) ? saved : 0.8
        if let data = defaults.data(forKey: "output.folderBookmark") {
            var stale = false
            outputFolder = try? URL(resolvingBookmarkData: data, options: .withoutUI, bookmarkDataIsStale: &stale)
        }
    }
}

enum DragKey:String,CaseIterable,Identifiable,Codable {
    case shift="Shift",command="Command",control="Control",option="Option"
    var id:String { rawValue }
    var symbol:String {
        switch self {case .shift:"⇧";case .command:"⌘";case .control:"⌃";case .option:"⌥"}
    }
}
struct WheelPreferences:Codable,Equatable {
    var solid=false
    var scale=1.0
    var menu=true
    var sound=false
    var haptic=false
    var revealDesktop=false
    var replace=false
    var whatsNew=true
    var shortcuts:[String:DragKey]=["Convert":.shift,"Tools":.command,"Actions":.control]
    var orders=[String:[String]]()
    var hidden=[String:Set<String>]()
    var folders=[String:URL]()
    func key(_ mode:WheelMode)->DragKey { shortcuts[mode.rawValue] ?? .shift }
    mutating func assign(_ key:DragKey,to mode:WheelMode)->Bool {
        guard !WheelMode.allCases.contains(where:{$0 != mode && self.key($0)==key}) else {return false}
        shortcuts[mode.rawValue]=key
        return true
    }
    static let families=["image","video","audio","pdf","document","slides","spreadsheet","epub","subtitle","archive"]
    static func family(_ url:URL)->String { url.pathExtension.lowercased()=="epub" ? "epub" : FileCategory.resolve(url).rawValue }
    static func defaults(_ family:String)->[String] {
        let sources=["image":["jpg","png"],"video":["mov","mp4"],"audio":["mp3","wav"],"pdf":["pdf"],"document":["docx","pages"],"slides":["pptx"],"spreadsheet":["xlsx","ods"],"epub":["epub"],"subtitle":["srt","vtt"],"archive":["zip","tar"]]
        var titles=[String]()
        for ext in sources[family] ?? [] {
            for item in CapabilityRegistry.shiftWheel([URL(fileURLWithPath:"/sample."+ext)]) where !titles.contains(item.title) { titles.append(item.title) }
        }
        return titles
    }
    func ordered(_ options:[FileOption],family:String)->[FileOption] {
        var items=options.filter { !(hidden[family] ?? []).contains($0.title) }
        if let order=orders[family] {
            items.sort { (order.firstIndex(of:$0.title) ?? Int.max) < (order.firstIndex(of:$1.title) ?? Int.max) }
        }
        return items
    }
}
