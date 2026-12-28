import SwiftUI
@preconcurrency import AVFoundation

struct CaptureDesk:View {
    nonisolated static let ids:Set<Int>=[98,543,551,553,640]
    let id:Int
    @StateObject private var capture=CaptureController()
    @State private var mic=false
    private var camera:Bool { id==98 || id==553 }
    @State private var fullscreen:NSWindow?
    #if DEBUG
    var onMounted:((CaptureDesk)->Void)?
    var previewController:CaptureController {capture}
    var expandedWindow:NSWindow? {fullscreen}
    #endif
    func expand() {
        guard fullscreen==nil,let screen=NSApp.keyWindow?.screen ?? NSScreen.main else {return}
        let window=CameraWindow(contentRect:screen.frame,styleMask:.borderless,backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        window.backgroundColor = .black
        window.level = .mainMenu + 1
        window.collectionBehavior=[.fullScreenAuxiliary,.moveToActiveSpace]
        window.contentView=NSHostingView(rootView:CameraStage(id:id,capture:capture,mic:$mic,expanded:true) { [weak window] in window?.close() })
        fullscreen=window
        window.makeKeyAndOrderFront(nil)
    }
    var body:some View {
        Group {
            if camera {
                CameraStage(id:id,capture:capture,mic:$mic,expanded:false) {
                    expand()
                }
                .clipShape(RoundedRectangle(cornerRadius:18))
                .task {await capture.preview()}
            } else {
                VStack(spacing:18) {
                    Image(systemName:id==551 ? "mic.fill":"display").font(.system(size:54)).foregroundStyle(capture.active ? Color.red:MiracleTheme.selected)
                    Text(id==551 ? "Record from the default microphone." : "Records the entire main display. System audio is excluded.")
                    CaptureButtons(id:id,capture:capture,mic:$mic)
                    Text(capture.message).foregroundStyle(.secondary).textSelection(.enabled)
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }
        #if DEBUG
        .onAppear {onMounted?(self)}
        #endif
        .onDisappear {fullscreen?.close();capture.shutdown()}
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.willCloseNotification)) { note in
            if let window=note.object as? NSWindow,window === fullscreen {fullscreen=nil}
            if note.object is LibraryWindow {fullscreen?.close();capture.shutdown()}
        }
    }
}

private final class CameraWindow:NSWindow {
    override var canBecomeKey:Bool {true}
    override func cancelOperation(_ sender:Any?) {close()}
    override func keyDown(with event:NSEvent) {
        if event.keyCode==53 {close()} else {super.keyDown(with:event)}
    }
}

struct CameraFeed:NSViewRepresentable {
    let session:AVCaptureSession
    func makeNSView(context:Context)->NSView {
        let view=NSView()
        let layer=AVCaptureVideoPreviewLayer(session:session)
        layer.videoGravity = .resizeAspect
        if let connection=layer.connection,connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring=false
            connection.isVideoMirrored=false
        }
        view.layer=layer
        view.wantsLayer=true
        return view
    }
    func updateNSView(_ view:NSView,context:Context) {
        if let layer=view.layer as? AVCaptureVideoPreviewLayer,layer.session !== session {layer.session=session}
    }
    static func dismantleNSView(_ view:NSView,coordinator:()) {
        (view.layer as? AVCaptureVideoPreviewLayer)?.session=nil
    }
}

private struct CameraStage:View {
    let id:Int
    @ObservedObject var capture:CaptureController
    @Binding var mic:Bool
    let expanded:Bool
    let toggle:()->Void
    var body:some View {
        ZStack {
            Color.black
            if let session=capture.cameraSession {
                CameraFeed(session:session).accessibilityLabel("Live camera preview")
            } else if capture.previewError.isEmpty {
                ProgressView("Starting camera…")
            } else {
                VStack(spacing:14) {
                    Text(capture.previewError)
                    HStack {
                        Button("Try again"){Task {await capture.preview()}}
                        Link("Camera settings",destination:URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
                    }
                }
            }
        }.contentShape(Rectangle()).onTapGesture(count:2,perform:toggle)
        .overlay(alignment:.topTrailing) {
            Button(action:toggle) {
                Image(systemName:expanded ? "arrow.down.right.and.arrow.up.left":"arrow.up.left.and.arrow.down.right")
                    .padding(12).background(MiracleSurface(shape: Circle())).shadow(radius: 2)
            }.buttonStyle(.plain).accessibilityLabel(expanded ? "Exit full screen":"Full screen")
                .help(expanded ? "Exit full screen (Esc)":"Full screen").padding(18)
        }
        .overlay(alignment:.bottom) {
            if capture.cameraSession != nil {
                VStack(spacing:8) {
                    if !capture.message.isEmpty {Text(capture.message).lineLimit(2).font(.callout)}
                    HStack(spacing:16){CaptureButtons(id:id,capture:capture,mic:$mic)}
                }.padding(16).background(.black.opacity(0.35),in:RoundedRectangle(cornerRadius:20)).materialPanel(20).padding(20)
            }
        }.preferredColorScheme(.dark).foregroundStyle(.white)
    }
}

private struct CaptureButtons:View {
    let id:Int
    @ObservedObject var capture:CaptureController
    @Binding var mic:Bool
    var body:some View {
        Group {
            if [543,553].contains(id) {Toggle("Include microphone",isOn:$mic).disabled(capture.busy)}
            if capture.active {
                Button("Stop and finish") {capture.stop()}.tint(.red)
            } else {
                Button(id==98 ? "Take photo…" : "Start recording…") {capture.start(id,mic:mic)}.disabled(capture.busy)
            }
        }.buttonStyle(.borderedProminent)
    }
}

@MainActor final class CaptureController:NSObject,ObservableObject,AVCaptureFileOutputRecordingDelegate,AVCapturePhotoCaptureDelegate {
    @Published var message=""
    @Published var active=false
    @Published var busy=false
    @Published private(set) var cameraSession:AVCaptureSession?
    @Published private(set) var previewError=""
    private var generation=0
    func preview() async {
        guard cameraSession==nil else {return}
        generation+=1
        let current=generation
        previewError=""
        let granted=await AVCaptureDevice.requestAccess(for:.video)
        guard generation==current,!Task.isCancelled else {return}
        guard granted else {previewError="Allow camera access in System Settings, then try again.";return}
        let camera=AVCaptureSession()
        guard let device=AVCaptureDevice.default(for:.video),let input=try? AVCaptureDeviceInput(device:device),camera.canAddInput(input) else {
            previewError="Connect a camera and close any app using it.";return
        }
        camera.addInput(input)
        await Task.detached { camera.startRunning() }.value
        guard generation==current,!Task.isCancelled else {camera.stopRunning();return}
        guard camera.isRunning else {previewError="The camera could not start.";return}
        cameraSession=camera
    }
    func shutdown() {
        generation+=1
        let current=cameraSession
        cameraSession=nil
        stop()
        if current !== session {current?.stopRunning()}
    }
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
        if let window=NSApp.keyWindow as? CameraWindow {
            panel.beginSheetModal(for:window) { [weak self] response in
                if response == .OK,let url=panel.url,self?.cameraSession != nil {
                    self?.start(id,mic:mic,destination:url)
                }
            }
            return
        }
        guard panel.runModal() == .OK,let url=panel.url else {return}
        start(id,mic:mic,destination:url)
    }
    func start(_ id:Int,mic:Bool,destination url:URL) {
        guard !busy, CaptureDesk.ids.contains(id) else {return}
        guard !FileManager.default.fileExists(atPath:url.path) else {message="Choose a new filename.";return}
        destination=url;busy=true;message="Preparing capture…"
        pending=Task {
            do {
                let session=cameraSession ?? AVCaptureSession()
                let unavailable=AppError.input("Device unavailable or permission denied.")
                if id==543 || id==640 {
                    guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess(),let input=AVCaptureScreenInput(displayID:CGMainDisplayID()),session.canAddInput(input) else {throw unavailable}
                    session.addInput(input)
                }
                var devices:[AVMediaType]=[]
                if (id==98 || id==553) && cameraSession==nil {devices.append(.video)}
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
                    session.addOutput(photo);if !session.isRunning {session.startRunning()}
                    guard session.isRunning else {throw unavailable}
                    retaining=self
                    photo.capturePhoto(with:AVCapturePhotoSettings(format:[AVVideoCodecKey:AVVideoCodecType.jpeg]),delegate:self)
                } else {
                    let output:AVCaptureFileOutput=id==551 ? AVCaptureAudioFileOutput():AVCaptureMovieFileOutput()
                    guard session.canAddOutput(output) else {throw unavailable}
                    session.addOutput(output);if !session.isRunning {session.startRunning()}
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
        if let session,session === cameraSession {
            session.beginConfiguration()
            for output in session.outputs {session.removeOutput(output)}
            for input in session.inputs where input.ports.contains(where:{$0.mediaType == .audio}) {session.removeInput(input)}
            session.commitConfiguration()
        } else {session?.stopRunning()}
        recorder=nil;session=nil;message=result;active=false;busy=false;retaining=nil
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
