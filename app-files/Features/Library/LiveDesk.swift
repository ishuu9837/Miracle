import SwiftUI
import AVFoundation

struct LiveDesk:View {
    nonisolated static let ids:Set<Int> = [253,405,406,426,432,455,460,469,525,532,534]
    let id:Int
    #if DEBUG
    var onMounted:((LiveDesk)->Void)?
    var testReadout:(TimeInterval,Bool,String) { (seconds,running,message) }
    func setTestInput(_ value:String) { text=value }
    func focusInspector() {focus=true}
    #endif
    @State private var text=""
    @State private var message=""
    @State private var task:Task<Void,Never>?
    @State private var seconds=0.0
    @State private var running=false
    @State private var monitor:Any?
    @State private var focus=false
    @State private var player:AVAudioPlayer?
    @State private var temp:URL?
    @Environment(\.scenePhase) var phase
    var audio:Bool {[460,469,525,532,534].contains(id)}
    var prompt:String {
        switch id {
        case 253:return "Only keys pressed in this window are shown. No keyboard history is saved."
        case 405:return "Target ISO 8601 instant, for example 2027-01-01T00:00:00Z"
        case 406:return "Countdown duration in seconds"
        case 426:return "Beats per minute, 30 to 240"
        case 432:return "Focus duration in minutes, default 25"
        case 455:return "Elapsed time"
        case 469:return "Enter white, pink or brown. Duration is 5 seconds."
        case 525:return "Left Hz, right Hz and duration in seconds. Example 200 206 10"
        case 532:return "Enter up to 120 phone keypad characters."
        case 534:return "Start Hz, end Hz and duration in seconds. Example 200 1500 5"
        default:return "Frequency, 1 and duration in seconds. Example 440 1 5"
        }
    }
    var body:some View {
        VStack(spacing:22) {
            Text(prompt).foregroundStyle(.secondary)
            if ![253,455].contains(id) {TextField("Value",text:$text).textFieldStyle(.roundedBorder).frame(maxWidth:400)}
            if !audio && id != 253 {Text(String(format:"%02d:%02d:%02d",Int(seconds)/3600,Int(seconds)/60%60,Int(seconds)%60)).font(.system(size:60,weight:.medium,design:.monospaced))}
            Text(message).font(.title3)
            if id == 253 {
                Text("Click here, then press a key").padding().background(.white.opacity(0.08),in:Capsule()).focusable().onTapGesture {focus=true}
            } else if audio {
                HStack {
                    Button("Preview") {generate(false)}
                    Button("Stop") {stop()}
                    Button("Export WAV…") {generate(true)}
                }
            } else {
                HStack {
                    Button(running ? "Pause":"Start") {if running {stop()} else {start()}}
                    Button("Reset") {reset()}
                }
            }
        }.buttonStyle(.bordered).frame(maxWidth:.infinity,maxHeight:.infinity)
        .onAppear {
            #if DEBUG
            onMounted?(self)
            #endif
            if id==253 {
                monitor=NSEvent.addLocalMonitorForEvents(matching:.keyDown) { event in
                    MainActor.assumeIsolated {
                        if focus,event.window?.title=="Miracle" {message="Key code \(event.keyCode) · "+(event.charactersIgnoringModifiers ?? "")}
                    }
                    return event
                }
            }
        }
        .onChange(of:text){_ in stop();seconds=0}
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.didMiniaturizeNotification)) {_ in stop()}
        .onDisappear {stop(); if let monitor {NSEvent.removeMonitor(monitor);self.monitor=nil}}
    }
    func reset() {stop();seconds=0;message=""}
    func stop() {
        task?.cancel();task=nil;running=false
        player?.stop();player=nil
        if let temp {try? FileManager.default.removeItem(at:temp);self.temp=nil}
    }
    static func timerSettings(_ id:Int,_ text:String,now:Date) -> (Double,Bool)? {
        var amount=Double(text) ?? (id==432 ? 25 : 60)
        if id==432 {amount *= 60}
        if id==405 {amount=ISO8601DateFormatter().date(from:text)?.timeIntervalSince(now) ?? -1}
        guard amount>0,amount<1e10 else {return nil}
        return (amount,id==455 || id==426)
    }
    func start() {
        guard let (amount,countUp)=Self.timerSettings(id,text,now:Date()) else {message="Check duration.";return}
        let base = countUp ? seconds : (seconds>0 && id != 405 ? seconds:amount)
        let start=Date()
        running=true;message=""
        task=Task {
            while !Task.isCancelled {
                let elapsed=Date().timeIntervalSince(start)
                seconds=max(0,base+(countUp ? elapsed : -elapsed))
                if id==426 {NSSound.beep()}
                if !countUp && seconds<=0 {message="Complete";running=false;NSSound.beep();return}
                try? await Task.sleep(for:.seconds(id==426 ? 60/min(240,max(30,amount)) : 0.25))
            }
        }
    }
    func generate(_ export:Bool) {
        stop()
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".wav")
        let tool=id, args=text
        temp=url;message="Rendering…"
        task=Task {
            do {
                try await Task.detached {try AudioLab.tone(tool,args,url)}.value
                if Task.isCancelled {try? FileManager.default.removeItem(at:url);return}
                if export {
                    let panel=NSSavePanel();panel.allowedContentTypes=[.wav];panel.nameFieldStringValue="Miracle.wav"
                    if panel.runModal() == .OK,let dest=panel.url {try Data(contentsOf:url).write(to:dest,options:.atomic)}
                    stop()
                } else {
                    player=try AVAudioPlayer(contentsOf:url);player?.play()
                }
                message=""
            } catch {stop();message=error.localizedDescription}
        }
    }
}
