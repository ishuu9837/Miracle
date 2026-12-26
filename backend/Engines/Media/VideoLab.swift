@preconcurrency import AVFoundation

enum VideoLab {
    static let notes=[529:"Speed multiplier between 0.25 and 4.",531:"Crop rectangle x y width height in display pixels, origin at top left.",540:"Target width and height, even numbers up to 4096.",542:"Enter 90, 180, 270, horizontal or vertical.",547:"Frame time in seconds, starting at zero."]
    static func run(_ n:Int,_ url:URL,_ value:String,_ target:URL) async throws -> URL {
        let source=AVURLAsset(url:url)
        let bad=AppError.input("Check video codec, dimensions and options.")
        let duration=try await source.load(.duration)
        guard duration.seconds.isFinite,duration.seconds>0 else {throw bad}
        if n==547 {
            guard let time=Double(value.isEmpty ? "0":value),time>=0,time<duration.seconds else {throw bad}
            let generator=AVAssetImageGenerator(asset:source);generator.appliesPreferredTrackTransform=true
            let frame=try await generator.image(at:CMTime(seconds:time,preferredTimescale:600)).image
            let result=target.appendingPathExtension("png")
            try ImageEngine.write(frame,to:result,format:"png",quality:1)
            return result
        }
        guard let track=try await source.loadTracks(withMediaType:.video).first else {throw bad}
        let mix=AVMutableComposition()
        try await mix.insertTimeRange(CMTimeRange(start:.zero,duration:duration),of:source,at:.zero)
        guard let dest=try await mix.loadTracks(withMediaType:.video).first else {throw bad}
        let (natural,preferred,fps)=try await track.load(.naturalSize,.preferredTransform,.nominalFrameRate)
        let original=CGRect(origin:.zero,size:natural).applying(preferred).standardized
        guard original.width>0,original.height>0 else {throw bad}
        var transform=preferred.concatenating(CGAffineTransform(translationX:-original.minX,y:-original.minY))
        var size=original.size
        let nums=value.split(whereSeparator:{$0.isWhitespace}).compactMap{Double($0)}.filter{$0.isFinite && abs($0)<65536}
        if n==529 {
            guard let speed=nums.first,(0.25...4).contains(speed) else {throw bad}
            mix.scaleTimeRange(CMTimeRange(start:.zero,duration:duration),toDuration:CMTimeMultiplyByFloat64(duration,multiplier:1/speed))
        } else if n==542 {
            let op:CGAffineTransform
            switch value.lowercased() {
            case "90","180","270":op=CGAffineTransform(rotationAngle:(Double(value) ?? 90)*Double.pi/180)
            case "horizontal":op=CGAffineTransform(scaleX:-1,y:1)
            case "vertical":op=CGAffineTransform(scaleX:1,y:-1)
            default:throw bad
            }
            let rect=CGRect(origin:.zero,size:size).applying(op).standardized
            transform=transform.concatenating(op).concatenating(CGAffineTransform(translationX:-rect.minX,y:-rect.minY))
            size=CGSize(width:rect.width.rounded(),height:rect.height.rounded())
        } else if n==531 {
            guard nums.count==4,nums[0]>=0,nums[1]>=0,nums[0]+nums[2]<=size.width,nums[1]+nums[3]<=size.height else {throw bad}
            transform=transform.concatenating(CGAffineTransform(translationX:-nums[0],y:-nums[1]))
            size=CGSize(width:nums[2],height:nums[3])
        } else {
            guard nums.count==2,nums.allSatisfy({$0>=2 && $0<=4096}) else {throw bad}
            transform=transform.concatenating(CGAffineTransform(scaleX:nums[0]/size.width,y:nums[1]/size.height))
            size=CGSize(width:nums[0],height:nums[1])
        }
        guard size.width>=2,size.height>=2,size.width<=8192,size.height<=8192 else {throw bad}
        let video=AVMutableVideoComposition()
        video.frameDuration=CMTime(value:1,timescale:fps.isFinite && fps>=1 ? Int32(min(fps.rounded(),60)):30)
        video.renderSize=size
        let instruction=AVMutableVideoCompositionInstruction()
        instruction.timeRange=CMTimeRange(start:.zero,duration:try await mix.load(.duration))
        let layer=AVMutableVideoCompositionLayerInstruction(assetTrack:dest)
        layer.setTransform(transform,at:.zero)
        instruction.layerInstructions=[layer];video.instructions=[instruction]
        guard let session=AVAssetExportSession(asset:mix,presetName:AVAssetExportPresetHighestQuality) else {throw bad}
        session.videoComposition=video
        let result=target.appendingPathExtension("mp4")
        try await MediaEngine.export(session,output:result,type:.mp4)
        return result
    }
}
