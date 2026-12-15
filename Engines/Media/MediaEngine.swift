@preconcurrency import AVFoundation

struct MediaEngine {
    static func convert(_ input: URL, to output: URL, format: String, category: FileCategory, directory: URL) async throws {
        if category == .audio {
            let source = try AVAudioFile(forReading: input)
            let pcm = source.processingFormat
            var settings: [String: Any] = [AVSampleRateKey: pcm.sampleRate, AVNumberOfChannelsKey: pcm.channelCount]
            switch format {
            case "wav", "aiff":
                settings[AVFormatIDKey] = kAudioFormatLinearPCM
                settings[AVLinearPCMBitDepthKey] = 16
                settings[AVLinearPCMIsBigEndianKey] = format == "aiff"
                settings[AVLinearPCMIsFloatKey] = false
            case "flac": settings[AVFormatIDKey] = kAudioFormatFLAC
            case "m4a": settings[AVFormatIDKey] = kAudioFormatMPEG4AAC
            default: throw AppError.unsupported("Unsupported audio export.")
            }
            let dest = try AVAudioFile(forWriting: output, settings: settings)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: pcm, frameCapacity: 8192) else { throw AppError.engine("Cannot allocate audio buffer.") }
            var written = false
            while source.framePosition < source.length {
                try Task.checkCancellation()
                try source.read(into: buffer, frameCount: AVAudioFrameCount(min(8192, source.length - source.framePosition)))
                if buffer.frameLength == 0 { break }
                try dest.write(from: buffer)
                written = true
            }
            guard written else { throw AppError.input("No readable audio.") }
            return
        }
        let asset = AVURLAsset(url: input)
        let preset = format == "m4a" ? AVAssetExportPresetAppleM4A : AVAssetExportPresetHighestQuality
        guard ["mp4","mov","m4a"].contains(format), let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            throw AppError.unsupported("This video codec is unavailable on this Mac.")
        }
        let type: AVFileType = format == "m4a" ? .m4a : format == "mp4" ? .mp4 : .mov
        guard session.supportedFileTypes.contains(type) else { throw AppError.unsupported("Unsupported media format.") }
        try await export(session,output:output,type:type)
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
