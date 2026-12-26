import AppKit
import SwiftUI

@MainActor final class AppModel: ObservableObject {
    @Published var selected: [URL] = [] { didSet { cachedOptions = nil } }
    @Published var mode: WheelMode = .convert { didSet { cachedOptions = nil } }
    @Published var paused = false
    @Published var running = false
    @Published var progress = 0.0
    @Published var message = "Ready when you are"
    @Published var detail = "Your files stay on your Mac."
    @Published var failed = false
    @Published var sizeSummary = ""
    @Published var outputs: [URL] = []
    @Published var shelf: [URL] = []
    @Published var history: [HistoryEntry] = []
    @Published var pendingOption: FileOption?
    let settings: SettingsStore
    let presets = PresetStore()
    let queue: JobQueue
    private var recovering = false
    private var queuedJob: CheckedContinuation<Void, Never>?
    var historyStore: HistoryStore?
    var task: Task<Void, Never>?
    var wheelController: WheelController?
    var showHUD: (() -> Void)?
    var finishHUD: (() -> Void)?
    var dismissHUD: (() -> Void)?
    var showShelf: (() -> Void)?
    var pinShelf: (() -> Void)?
    struct EditorRequest:Identifiable {
        let id=UUID()
        let tool:ToolEntry
        let files:[URL]
    }
    @Published var editorRequest:EditorRequest?
    var showLibrary:(()->Void)?
    var showTool: (() -> Void)?
    private var lastOption: FileOption?
    private var lastParameters = JobParameters()
    private var lastInputs: [URL] = []

    init(historyLocation: URL? = nil, settings: SettingsStore = SettingsStore(),
         queue: JobQueue = JobQueue()) {
        self.queue = queue
        self.settings = settings
        do { historyStore = try HistoryStore(location: historyLocation); try refreshHistory() }
        catch { message = "History is unavailable"; detail = error.localizedDescription; failed = true }
    }
    private var cachedOptions: [FileOption]?
    var options: [FileOption] {
        if let cachedOptions { return cachedOptions }
        let options = ContextActionEngine.options(selected,mode:mode)
        cachedOptions = options
        return options
    }
    func chooseFiles() {
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = true; panel.canChooseDirectories = true
        panel.message = "Choose files to convert, edit, or use in a file action."
        guard panel.runModal() == .OK else { return }
        selected = panel.urls
        wheelController?.show(at: NSEvent.mouseLocation, drag: false)
    }
    func select(_ option: FileOption) {
        if let reason = option.unavailableReason { fail(AppError.unsupported(reason)); showHUD?(); return }
        wheelController?.hide()
        if let id=option.editorID {
            guard let tool=ToolEntry.available.first(where:{$0.id==id}) else {
                fail(AppError.unsupported("This editor is unavailable on this version of macOS.")); showHUD?(); return
            }
            editorRequest=EditorRequest(tool:tool,files:selected)
            showLibrary?()
            return
        }
        if option.needsPanel { pendingOption = option; showTool?(); return }
        run(option)
    }
    // MainActor serializes registration, cancellation and completion. The running
    // guard allows a single waiter. A cancelled job never cancels recovery.
    func beginLaunchRecovery() { recovering = true }
    func endLaunchRecovery() {
        recovering = false
        resumeQueuedJob()
    }
    private func resumeQueuedJob() {
        let waiter = queuedJob
        queuedJob = nil
        waiter?.resume()
    }

    func run(_ option: FileOption, parameters: JobParameters? = nil) {
        guard !running, !selected.isEmpty else { return }
        var params = parameters ?? JobParameters(quality: settings.quality)
        params.outputFolder = settings.outputFolder
        lastOption = option; lastParameters = params; lastParameters.secret = ""; lastParameters.toolValue = ""; lastInputs = selected
        failed = false; outputs = []; sizeSummary = ""; message = option.title; detail = selected.count == 1 ? selected[0].lastPathComponent : "\(selected.count) files"
        progress = 0
        running = true
        showHUD?()
        if option.id.hasPrefix("action.") {
            let inputs = selected
            running = true
            task = Task {
                defer { running = false; finishHUD?() }
                do {
                    if option.kind == .float {
                        for url in inputs where !shelf.contains(url) { shelf.append(url) }
                        showShelf?()
                    } else { try await ActionService.perform(option.kind, urls: inputs, anchor: nil, terminalBundleIdentifier: settings.terminalApp) }
                    message = option.kind == .airDrop ? "AirDrop opened" : "\(option.title.replacingOccurrences(of: "…", with: "")) complete"
                    if option.kind == .airDrop { detail = "Choose a recipient in AirDrop to send your files." }
                    record(option, status: "succeeded", inputs: inputs)
                } catch is CancellationError { message = "Cancelled"; detail = "No action was taken." }
                catch { fail(error); record(option, status: "failed", inputs: inputs) }
            }
            return
        }
        running = true
        let inputs = selected
        task = Task {
            defer { running = false; finishHUD?() }
            do {
                if recovering {
                    try Task.checkCancellation()
                    let originalDetail = detail
                    detail = "Waiting for interrupted conversions to be checked…"
                    await withCheckedContinuation { queuedJob = $0 }
                    try Task.checkCancellation()
                    detail = originalDetail
                }
                outputs = try await queue.run(option: option, inputs: inputs, parameters: params) { value in
                    await MainActor.run { self.progress = value }
                }
                let results=outputs
                sizeSummary = await Task.detached {
                    func total(_ files:[URL])->String? {
                        var bytes:Int64=0
                        for url in files {
                            guard let values=try? url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey]), values.isRegularFile==true,let size=values.fileSize else {return nil}
                            bytes+=Int64(size)
                        }
                        return ByteCountFormatter.string(fromByteCount:bytes,countStyle:.file)
                    }
                    guard let before=total(inputs),let after=total(results) else {return ""}
                    return "\(before) → \(after)"
                }.value
                running = false; message = "All done"; detail = "\(outputs.count) file\(outputs.count == 1 ? "" : "s") saved. Originals kept."
                record(option, status: "succeeded", inputs: inputs)
            } catch is CancellationError {
                running = false; message = "Cancelled"; detail = "Created outputs were removed. Originals kept."
                record(option, status: "cancelled", inputs: inputs)
            } catch {
                running = false; fail(error); record(option, status: "failed", inputs: inputs)
            }
        }
    }
    func retry() { if let lastOption { selected = lastInputs; if lastOption.needsPanel { select(lastOption) } else { run(lastOption, parameters: lastParameters) } } }
    func cancel() {
        task?.cancel()
        resumeQueuedJob()
    }
    func fail(_ error: Error) {
        failed = true; message = "Couldn’t finish"
        if let error = error as? AppError { detail = error.localizedDescription }
        else { detail = "The file could not be processed. Check that it is readable and the output folder is writable." }
    }
    func refreshHistory() throws { history = try historyStore?.recent() ?? [] }
    func clearHistory() {
        do { try historyStore?.clear(); try refreshHistory() } catch { fail(error) }
    }
    private func record(_ option: FileOption, status: String, inputs: [URL]) {
        guard settings.historyEnabled else { return }
        do {
            try historyStore?.add(operation: option.title, name: inputs.first?.lastPathComponent ?? "Files", status: status)
            try refreshHistory()
        } catch { detail += " History could not be saved." }
    }
}
