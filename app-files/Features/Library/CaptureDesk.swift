import SwiftUI
@preconcurrency import AVFoundation

struct CaptureDesk:View {
    nonisolated static let ids:Set<Int>=[98,543,551,553,640]
    let id:Int
    @StateObject private var capture=CaptureController()
    @State private var mic=false
    var body:some View {
        VStack(spacing:18) {
            Image(systemName:id==551 ? "mic.fill":[543,640].contains(id) ? "display":"camera").font(.system(size:54)).foregroundStyle(capture.active ? Color.red:MiracleTheme.selected)
            Text([543,640].contains(id) ? "Records the entire main display. System audio is excluded." : id==551 ? "Record from the default microphone." : "Use the default camera.")
            if [543,553].contains(id) {Toggle("Include microphone",isOn:$mic).disabled(capture.active)}
            if capture.active {
                Button("Stop and finish") {capture.stop()}.tint(.red)
            } else {
                Button(id==98 ? "Take photo…" : "Start recording…") {
                    capture.start(id,mic:mic)
                }.disabled(capture.busy)
            }
            Text(capture.message).foregroundStyle(.secondary).textSelection(.enabled)
        }.buttonStyle(.borderedProminent).frame(maxWidth:.infinity,maxHeight:.infinity)
        .onDisappear {capture.stop()}
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.willCloseNotification)) { note in
            if (note.object as? NSWindow) is LibraryWindow {capture.stop()}
        }
    }
}

@MainActor final class CaptureController:NSObject,ObservableObject,AVCaptureFileOutputRecordingDelegate,AVCapturePhotoCaptureDelegate {
    @Published var message=""
    @Published var active=false
    @Published var busy=false
    private var pending:Task<Void,Never>?
    private var session:AVCaptureSession?
    private var recorder:AVCaptureFileOutput?
    private var destination:URL?
    private var retaining:CaptureController?
    func start(_ id:Int,mic:Bool) {
        guard !busy else {return}
        let panel=NSSavePanel()
        panel.nameFieldStringValue=id==640 ? "Recording.gif":id==98 ? "Photo.jpg" : id==551 ? "Voice.m4a":"Recording.mov"
        panel.allowedContentTypes=id==640 ? [.gif]:id==98 ? [.jpeg] : id==551 ? [.mpeg4Audio]:[.quickTimeMovie]
        guard panel.runModal() == .OK,let url=panel.url else {return}
        start(id,mic:mic,destination:url)
    }
    func start(_ id:Int,mic:Bool,destination url:URL) {
        guard !busy, CaptureDesk.ids.contains(id) else {return}
        guard !FileManager.default.fileExists(atPath:url.path) else {message="Choose a new filename.";return}
        destination=url;busy=true;message="Preparing capture…"
        pending=Task {
            do {
                let session=AVCaptureSession()
                let unavailable=AppError.input("Device unavailable or permission denied.")
                if id==543 || id==640 {
                    guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess(),let input=AVCaptureScreenInput(displayID:CGMainDisplayID()),session.canAddInput(input) else {throw unavailable}
                    session.addInput(input)
                }
                var devices:[AVMediaType]=[]
                if id==98 || id==553 {devices.append(.video)}
                if mic || id==551 {devices.append(.audio)}
                for type in devices {
                    guard await AVCaptureDevice.requestAccess(for:type),let device=AVCaptureDevice.default(for:type) else {throw unavailable}
                    try Task.checkCancellation()
                    let input=try AVCaptureDeviceInput(device:device)
                    guard session.canAddInput(input) else {throw unavailable}
                    session.addInput(input)
                }
                try Task.checkCancellation()
                self.session=session
                if id==98 {
                    let photo=AVCapturePhotoOutput()
                    guard session.canAddOutput(photo) else {throw unavailable}
                    session.addOutput(photo);session.startRunning()
                    guard session.isRunning else {throw unavailable}
                    retaining=self
                    photo.capturePhoto(with:AVCapturePhotoSettings(format:[AVVideoCodecKey:AVVideoCodecType.jpeg]),delegate:self)
                } else {
                    let output:AVCaptureFileOutput=id==551 ? AVCaptureAudioFileOutput():AVCaptureMovieFileOutput()
                    guard session.canAddOutput(output) else {throw unavailable}
                    session.addOutput(output);session.startRunning()
                    guard session.isRunning else {throw unavailable}
                    retaining=self;recorder=output;message="Starting recording…"
                    if let voice=output as? AVCaptureAudioFileOutput {voice.startRecording(to:url,outputFileType:.m4a,recordingDelegate:self)}
                    else if id==640 {
                        output.maxRecordedDuration=CMTime(seconds:25,preferredTimescale:600)
                        output.startRecording(to:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".mov"),recordingDelegate:self)
                    } else {output.startRecording(to:url,recordingDelegate:self)}
                }
            } catch {finish(error.localizedDescription)}
        }
    }
    func stop() {
        pending?.cancel()
        if let recorder {recorder.stopRecording();active=false;message="Finishing…"}
        else if !busy {session?.stopRunning()}
    }
    private func finish(_ result:String) {
        session?.stopRunning();recorder=nil;session=nil;message=result;active=false;busy=false;retaining=nil
    }
    nonisolated func fileOutput(_ output:AVCaptureFileOutput,didStartRecordingTo fileURL:URL,from connections:[AVCaptureConnection]) {
        Task { @MainActor in
            guard self.busy, self.recorder != nil, self.pending?.isCancelled != true else {return}
            self.active=true
            self.message="Recording to " + (self.destination ?? fileURL).lastPathComponent
        }
    }
    nonisolated func fileOutput(_ output:AVCaptureFileOutput,didFinishRecordingTo outputFileURL:URL,from connections:[AVCaptureConnection],error:Error?) {
        let status=error?.localizedDescription ?? "Saved \(outputFileURL.lastPathComponent)"
        let succeeded=error==nil || (error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool == true
        Task { @MainActor in
            guard let dest=self.destination,dest.pathExtension.lowercased()=="gif" else {self.finish(status);return}
            defer {try? FileManager.default.removeItem(at:outputFileURL)}
            guard succeeded else {self.finish(status);return}
            self.session?.stopRunning();self.active=false;self.message="Encoding GIF…"
            do {
                let out=try await MediaTools.run("vid_gif",input:outputFileURL,target:outputFileURL.deletingPathExtension(),params:JobParameters())
                defer {try? FileManager.default.removeItem(at:out)}
                try FileManager.default.copyItem(at:out,to:dest)
                self.finish("Saved "+dest.lastPathComponent)
            } catch {self.finish(error.localizedDescription)}
        }
    }
    nonisolated func photoOutput(_ output:AVCapturePhotoOutput,didFinishProcessingPhoto photo:AVCapturePhoto,error:Error?) {
        let data=photo.fileDataRepresentation(),failure=error?.localizedDescription
        Task { @MainActor in
            guard let data,let url=destination else {finish(failure ?? "Photo unavailable.");return}
            do {try data.write(to:url,options:.withoutOverwriting);finish("Saved \(url.lastPathComponent)")} catch {finish(error.localizedDescription)}
        }
    }
}
