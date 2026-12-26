@preconcurrency import AVFoundation
import ImageIO
import UniformTypeIdentifiers

enum MediaTools {
    static func run(_ id: String,input: URL,target: URL,params: JobParameters) async throws -> URL {
        if ["aud_mono","aud_normalize"].contains(id) {
            let output = target.appendingPathExtension("wav")
            let mode=params.toolValue
            let channels=mode=="Stereo" || mode=="Swap" ? 2:params.channels
            let peak=Float(mode) ?? 98
            try pcm(input,output,normalize:id=="aud_normalize",channels:channels,mode:mode,level:min(1,max(0.01,peak/100)))
            return output
        }
        if id=="aud_trim",params.toolValue=="wav" {
            let file=try AVAudioFile(forReading:input)
            let rate=file.processingFormat.sampleRate
            guard params.start.isFinite,params.duration.isFinite,params.start>=0,params.duration>0,rate>0,
                  params.start<Double(file.length)/rate else {throw AppError.input("Choose a start within the recording and a positive duration.")}
            let first=AVAudioFramePosition((params.start*rate).rounded(.down))
            var remain=AVAudioFramePosition(min(Double(file.length-first),params.duration*rate).rounded(.down))
            guard remain>0,let buffer=AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:8192) else {throw AppError.input("Select a longer interval.")}
            let result=target.appendingPathExtension("wav")
            let dest=try AVAudioFile(forWriting:result,settings:file.processingFormat.settings)
            file.framePosition=first
            while remain>0 {
                try Task.checkCancellation()
                try file.read(into:buffer,frameCount:AVAudioFrameCount(min(8192,remain)))
                guard buffer.frameLength>0 else {throw AppError.input("Unexpected end of audio.")}
                try dest.write(from:buffer)
                remain-=AVAudioFramePosition(buffer.frameLength)
            }
            return result
        }
        let asset = AVURLAsset(url:input)
        let duration = try await asset.load(.duration)
        guard duration.seconds.isFinite,duration.seconds > 0 else { throw AppError.input("Media duration unavailable.") }
        if id=="vid_frames",let count=Int(params.toolValue),(2...36).contains(count) {
            let columns=Int(ceil(sqrt(Double(count))))
            let rows=(count+columns-1)/columns
            let canvas=try PictureTools.canvas(columns*360,rows*210)
            canvas.setFillColor(CGColor(gray:0.05,alpha:1));canvas.fill(CGRect(x:0,y:0,width:canvas.width,height:canvas.height))
            let generator=AVAssetImageGenerator(asset:asset)
            generator.appliesPreferredTrackTransform=true
            generator.maximumSize=CGSize(width:720,height:720)
            for i in 0..<count {
                try Task.checkCancellation()
                let time=CMTime(seconds:duration.seconds*(Double(i)+0.5)/Double(count),preferredTimescale:600)
                let frame=try await generator.image(at:time).image
                let scale=min(354.0/Double(frame.width),204.0/Double(frame.height))
                let w=scale*Double(frame.width),h=scale*Double(frame.height)
                canvas.draw(frame,in:CGRect(x:Double(i%columns*360)+(360-w)/2,y:Double((rows-i/columns-1)*210)+(210-h)/2,width:w,height:h))
            }
            guard let result=canvas.makeImage() else {throw AppError.engine("Cannot create the contact sheet.")}
            let url=target.appendingPathExtension("png")
            try ImageEngine.write(result,to:url,format:"png",quality:1)
            return url
        }
        if id == "vid_frames" || id == "vid_gif" {
            let gif = id == "vid_gif"
            guard !gif || duration.seconds <= 30 else { throw AppError.input("Trim the video to 30 seconds before GIF export.") }
            let url = target.appendingPathExtension(gif ? "gif" : "jpg")
            let generator = AVAssetImageGenerator(asset:asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: gif ? 480 : 1280,height:gif ? 480 : 1280)
            let count = gif ? max(1,Int(ceil(duration.seconds*10))) : 1
            guard let writer = CGImageDestinationCreateWithURL(url as CFURL,(gif ? UTType.gif : UTType.jpeg).identifier as CFString,count,nil) else { throw AppError.engine("Cannot create image.") }
            for i in 0..<count {
                try Task.checkCancellation()
                let time = CMTime(seconds:gif ? Double(i)/10 : duration.seconds/2,preferredTimescale:600)
                let frame = try await generator.image(at:time).image
                let options = [kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:0.1]]
                CGImageDestinationAddImage(writer,frame,gif ? options as CFDictionary : nil)
            }
            guard CGImageDestinationFinalize(writer) else { throw AppError.engine("Frame export failed.") }
            return url
        }
        let audio = id == "aud_trim"
        let source: AVAsset
        if id == "vid_mute" {
            let composition = AVMutableComposition()
            guard let video = try await asset.loadTracks(withMediaType:.video).first,
                  let dest = composition.addMutableTrack(withMediaType:.video,preferredTrackID:kCMPersistentTrackID_Invalid) else { throw AppError.input("Missing video track.") }
            dest.preferredTransform = try await video.load(.preferredTransform)
            try dest.insertTimeRange(try await video.load(.timeRange),of:video,at:.zero)
            source = composition
        } else { source = asset }
        let compression=["Low":AVAssetExportPresetLowQuality,"Medium":AVAssetExportPresetMediumQuality,"720p":AVAssetExportPreset1280x720,"1080p":AVAssetExportPreset1920x1080]
        let preset = audio ? AVAssetExportPresetAppleM4A : id == "vid_compress" ? (compression[params.toolValue] ?? AVAssetExportPresetMediumQuality) : AVAssetExportPresetHighestQuality
        guard let session = AVAssetExportSession(asset:source,presetName:preset) else { throw AppError.unsupported("Unsupported codec.") }
        if id.hasSuffix("_trim") {
            guard params.start >= 0,params.start < duration.seconds,params.duration.isFinite,params.duration > 0 else { throw AppError.input("Check trim times.") }
            session.timeRange = CMTimeRange(start:CMTime(seconds:params.start,preferredTimescale:600),duration:CMTime(seconds:min(duration.seconds-params.start,params.duration),preferredTimescale:600))
        }
        let output = target.appendingPathExtension(audio ? "m4a" : "mp4")
        try await MediaEngine.export(session,output:output,type:audio ? .m4a : .mp4)
        return output
    }
    static func pcm(_ input: URL,_ output: URL,normalize: Bool,channels: Int,mode:String="",level:Float=0.98) throws {
        let file = try AVAudioFile(forReading:input)
        let fmt = file.processingFormat
        let n = Int(fmt.channelCount), m = normalize ? n : channels
        guard (1...2).contains(m),(1...2).contains(n),
              let dest = AVAudioFormat(standardFormatWithSampleRate:fmt.sampleRate,channels:AVAudioChannelCount(m)),
              let samples = AVAudioPCMBuffer(pcmFormat:fmt,frameCapacity:8192),
              let result = AVAudioPCMBuffer(pcmFormat:dest,frameCapacity:8192),
              let src = samples.floatChannelData,let dst = result.floatChannelData else { throw AppError.input("Choose mono or stereo audio.") }
        if n==1 && ["Swap","Right"].contains(mode) {throw AppError.input("Choose stereo audio for this operation.")}
        func read() throws -> Int {
            try Task.checkCancellation()
            guard file.framePosition < file.length else { return 0 }
            try file.read(into:samples,frameCount:AVAudioFrameCount(min(file.length-file.framePosition,8192)))
            return Int(samples.frameLength)
        }
        var gain: Float = 1
        if normalize {
            var peak: Float = 0
            while true {
                let frames = try read()
                if frames == 0 { break }
                for c in 0..<n { for i in 0..<frames { peak = max(peak,abs(src[c][i])) } }
            }
            if peak > 0 { gain = level/peak }
            file.framePosition = 0
        }
        let sink = try AVAudioFile(forWriting:output,settings:dest.settings)
        while true {
            let frames = try read()
            if frames == 0 { break }
            result.frameLength = samples.frameLength
            for c in 0..<m { for i in 0..<frames {
                if mode=="Swap" {dst[c][i]=src[1-c][i]}
                else if mode=="Left" || mode=="Right" {dst[c][i]=src[mode=="Left" ? 0:1][i]}
                else {dst[c][i] = m == 1 && n == 2 ? (src[0][i]+src[1][i])/2 : src[min(c,n-1)][i]*gain}
            } }
            try sink.write(from:result)
        }
    }
}
