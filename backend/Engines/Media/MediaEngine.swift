@preconcurrency import AVFoundation

struct MediaEngine {
    #if DEBUG
    @TaskLocal static var hardwareEncoder="h264_videotoolbox"
    #else
    private static let hardwareEncoder="h264_videotoolbox"
    #endif
    static func convert(_ input: URL, to output: URL, format: String, category: FileCategory, directory: URL) async throws {
        var args = ["-nostdin", "-hide_banner", "-loglevel", "error", "-y", "-threads", "2", "-protocol_whitelist", "file,pipe,crypto", "-i", input.path, "-map_metadata", "-1"]
        if input.pathExtension.lowercased() == "gif" { args.insert(contentsOf: ["-ignore_loop","1"], at: 0) }
        if category == .image {
            args += ["-frames:v", "1", "-an"]
            switch format {
            case "webp": args += ["-c:v", "libwebp", "-lossless", "1", "-f", "webp"]
            case "avif": args += ["-c:v", "libaom-av1", "-still-picture", "1", "-cpu-used", "8", "-row-mt", "1", "-threads", "4", "-crf", "28", "-f", "avif"]
            default: args += ["-f", "image2", "-update", "1"]
            }
        } else if category == .audio || ["mp3","m4a"].contains(format) {
            args += ["-vn", "-map", "0:a:0"]
            switch format {
            case "wma": args += ["-c:a","wmav2","-ar","44100","-ac","2","-b:a","192k","-f","asf"]
            case "mp3": args += ["-c:a", "libmp3lame", "-q:a", "2", "-f", "mp3"]
            case "m4a": args += ["-c:a", "aac", "-b:a", "192k", "-f", "ipod"]
            case "wav": args += ["-c:a", "pcm_s16le", "-f", "wav"]
            case "aiff": args += ["-c:a", "pcm_s16be", "-f", "aiff"]
            case "flac": args += ["-c:a", "flac", "-f", "flac"]
            case "ogg": args += ["-c:a", "libvorbis", "-q:a", "5", "-f", "ogg"]
            case "opus": args += ["-c:a", "libopus", "-b:a", "160k", "-f", "opus"]
            default: throw AppError.unsupported("Choose a supported audio format.")
            }
        } else {
            switch format {
            case "mp4", "mov", "mkv":
                args += ["-map", "0:v:0", "-map", "0:a?", "-c:v", "libx264", "-preset", "fast", "-crf", "21", "-pix_fmt", "yuv420p", "-vf", "pad=ceil(iw/2)*2:ceil(ih/2)*2", "-c:a", "aac", "-b:a", "192k"]
                args += ["-f", format == "mkv" ? "matroska" : format]
                if format != "mkv" { args += ["-movflags", "+faststart"] }
            case "avi","wmv":
                args += ["-c:v",format == "avi" ? "mpeg4" : "wmv2","-q:v","4","-vf","pad=ceil(iw/2)*2:ceil(ih/2)*2","-c:a",format == "avi" ? "libmp3lame" : "wmav2","-ar","44100","-ac","2","-f",format == "avi" ? "avi" : "asf"]
            case "webm": args += ["-c:v", "libvpx-vp9", "-crf", "32", "-b:v", "0", "-cpu-used", "4", "-c:a", "libopus", "-f", "webm"]
            case "gif": args += ["-an", "-vf", "fps=12,scale=640:-1:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse", "-loop", "0", "-f", "gif"]
            default: throw AppError.unsupported("Choose a supported video format.")
            }
        }
        // Preserve every mapped audio track and the software path for unsupported hardware.
        if ["mp4","mov","mkv"].contains(format), let encoder=args.firstIndex(of:"libx264") {
            var accelerated=args
            accelerated.replaceSubrange(encoder...encoder+4,with:[hardwareEncoder,"-allow_sw","0","-q:v","65"])
            let candidate = directory.appendingPathComponent(UUID().uuidString+"."+format)
            defer { try? FileManager.default.removeItem(at:candidate) }
            do {
                try await ProcessRunner.run(EngineLocator.ffmpeg,arguments:accelerated+[candidate.path],directory:directory,timeout:3600)
                try Task.checkCancellation()
                try FileManager.default.moveItem(at:candidate,to:output)
                return
            } catch { try Task.checkCancellation() }
        }
        args.append(output.path)
        try await ProcessRunner.run(EngineLocator.ffmpeg, arguments: args, directory: directory, timeout: 3600)
    }
    static func export(_ session: AVAssetExportSession,output: URL,type: AVFileType) async throws {
        session.outputURL = output
        session.outputFileType = type
        let cancellation = ExportCancellation(session: session)
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            await withCheckedContinuation { continuation in
                session.exportAsynchronously { continuation.resume() }
            }
            try Task.checkCancellation()
            guard session.status == .completed else { throw session.error ?? AppError.engine("Media export failed.") }
        } onCancel: { cancellation.session.cancelExport() }
    }
}

// Only cancelExport may be called concurrently. Configuration is complete before publishing.
private struct ExportCancellation: @unchecked Sendable {
    let session: AVAssetExportSession
}

extension MediaEngine {
    static func edit(_ id:Int,input:URL,value:String,target:URL) async throws -> URL {
        let parts=value.split(separator:" ").map(String.init)
        let root=target.deletingLastPathComponent()
        let output=target.appendingPathExtension(id==701 ? "zip" : id==702 ? "mp4":"wav")
        var args=["-nostdin","-v","error","-xerror","-protocol_whitelist","file,pipe","-i",input.path,"-map_metadata","-1"]
        switch id {
        case 701:
            guard let interval=Int(value),(1...3600).contains(interval) else { throw AppError.input("Enter an interval of 1 to 3600 seconds.") }
            try FileManager.default.createDirectory(at:target,withIntermediateDirectories:false)
            args += ["-map","0:v:0","-map","0:a:0?","-c:v","libx264","-c:a","aac","-forced-idr","1","-segment_time_delta","0.05","-force_key_frames","expr:gte(t,n_forced*\(interval))","-f","segment","-segment_time",value,"-reset_timestamps","1",target.appendingPathComponent("clip-%05d.mp4").path]
        case 702:
            let box=parts.compactMap(Int.init)
            guard parts.count==4,box.count==4,box.allSatisfy({(0...32768).contains($0)}),box[2]>0,box[3]>0 else {throw AppError.input("Enter left, top, width and height in pixels.")}
            let frame=target.appendingPathExtension("png")
            try await ProcessRunner.run(EngineLocator.ffmpeg,arguments:args+["-frames:v","1","-update","1",frame.path],directory:root)
            let size=try ImageEngine.load(frame)
            guard box[0]+box[2]<=size.width,box[1]+box[3]<=size.height else {throw AppError.input("Choose a rectangle within the video frame.")}
            args += ["-map","0:v:0","-map","0:a:0?","-vf","drawbox=\(box[0]):\(box[1]):\(box[2]):\(box[3]):black:fill","-c:v","libx264","-c:a","aac",output.path]
        case 703:
            guard parts.count==2,let start=Double(parts[0]),let length=Double(parts[1]),start>=0,length>0,(start+length).isFinite else {throw AppError.input("Enter a start time and a positive duration.")}
            args += ["-map","0:a:0","-af","aeval=if(between(t\\,\(start)\\,\(start+length))\\,0.18*sin(2*PI*880*t)\\,val(ch)):c=same","-c:a","pcm_s16le",output.path]
        default: throw AppError.input("Unknown edit.")
        }
        try await ProcessRunner.run(EngineLocator.ffmpeg,arguments:args,directory:root,timeout:3600)
        if id==701 {try ArchiveEngine.zipDirectory(target,to:output)}
        return output
    }
}
