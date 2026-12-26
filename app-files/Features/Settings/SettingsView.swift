import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var settings: SettingsStore
    var body: some View {
        TabView {
            PresetStudio(model: model,settings: settings,store: model.presets).tabItem { Label("Preset Studio",systemImage:"slider.horizontal.3") }
            Form {
                BackgroundSettings(model: model)
                Section("General") {
                    Picker("Interaction preset", selection: $settings.preset) {
                        ForEach(InteractionPreset.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Terminal app", selection: $settings.terminalApp) {
                        Text("Terminal").tag("com.apple.Terminal")
                        Text("iTerm2").tag("com.googlecode.iterm2")
                    }
                    Toggle("Pause drag shortcuts", isOn: $model.paused)
                    Toggle("Keep recent job history", isOn: $settings.historyEnabled)
                    Text("History saves file names locally, up to 50 jobs. File contents are never stored.").font(.caption).foregroundStyle(.secondary)
                    Button("Clear history", action: model.clearHistory)
                }
                Section("Privacy") {
                    Label("Works entirely offline", systemImage: "lock.shield")
                    Text("No account, analytics, or file uploads. Optional pack downloads contact GitHub only when requested.").foregroundStyle(.secondary)
                }
            }.formStyle(.grouped).tabItem { Label("General", systemImage: "gearshape") }
            Form {
                Section("Preset shortcuts") {
                    ForEach(InteractionPreset.allCases,id: \.self) { preset in
                        LabeledContent(preset.rawValue,value:preset.shortcut)
                    }
                    Text("Finder shortcuts depend on macOS input permissions and can overlap system shortcuts. Shift opens the selected layout.").font(.caption)
                }
                Section("During a file drag") {
                    LabeledContent("Convert", value: "⇧ Shift")
                    LabeledContent("Tools", value: "⌘ Command")
                    LabeledContent("Actions", value: "⌃ Control")
                    Text("Tap a modifier while dragging, then drop onto an option. Press Esc to dismiss.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Keyboard alternative") {
                    Text("Choose File from the menu bar. Use Tab or arrow keys to select an option, then press Return.")
                }
            }.formStyle(.grouped).tabItem { Label("Keys", systemImage: "keyboard") }
            Form {
                Section("Save new files") {
                    LabeledContent("Location", value: settings.outputFolder?.lastPathComponent ?? "Beside the original")
                    HStack {
                        Button("Choose folder…") {
                            let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false
                            if panel.runModal() == .OK { settings.outputFolder = panel.url }
                        }
                        Button("Use source folder") { settings.outputFolder = nil }.disabled(settings.outputFolder == nil)
                    }
                    Text("Original files are kept. A numeric suffix prevents overwriting existing files.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Default JPEG / HEIC quality") {
                    Slider(value: $settings.quality, in: 0.1...1) { Text("Quality") }
                    Text(settings.quality, format: .percent.precision(.fractionLength(0)))
                }
            }.formStyle(.grouped).tabItem { Label("Output", systemImage: "folder") }
            Form {
                Section("Offline conversion formats") {
                    Text("Images · JPG, PNG, WebP, HEIC, TIFF, AVIF, BMP and PDF. SVG and supported camera RAW files are input only.\n\nAudio · MP3, M4A, WAV, FLAC, OGG, Opus, AIFF and WMA. Video · MP4, MOV, MKV, WebM, AVI, WMV, GIF and audio extraction.\n\nPDF · DOCX, Pages, PPTX, XLSX, JPG, PNG, SVG, EPUB, TXT, MD and PDF/A-2b. Documents · DOCX, Pages, Markdown, TXT, EPUB, HTML, PDF and page images.\n\nPPT and PPTX · PDF, JPG and PNG. Sheets · XLSX, ODS, CSV, TSV and PDF. Subtitles · SRT, VTT and TXT. Archives · ZIP, TAR and GZIP.")
                }
                Section("Conversion notes") {
                    Text("Miracle converts files locally using macOS frameworks, FFmpeg and the optional Office pack. Native Pages export requires Apple Pages and Automation permission. PDF to SVG keeps vector content. Plain text cannot preserve page layout. PDF text extraction uses local OCR when needed.").font(.caption).foregroundStyle(.secondary)
                }
            }.formStyle(.grouped).tabItem { Label("Formats", systemImage: "doc.on.doc") }
        }.padding(DesignTokens.spacing).frame(width: 860, height: 560)
    }
}
