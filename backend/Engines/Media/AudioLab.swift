import AVFoundation
import CoreGraphics

enum AudioLab {
    static let notes:[Int:String] = [
        519:"Fade-in and fade-out duration in seconds, default 1 second each.",
        521:"Choose audio files with matching sample rates and channel counts.",
        522:"First 30 seconds, mono spectrum below 8 kHz.",
        526:"Speed multiplier 0.25–4. Pitch changes with playback speed.",
        527:"Gain multiplier, e.g. 0.5 for half amplitude.",
        528:"Tempo multiplier 0.25–4. Exports WAV with pitch preserved.",
        537:"Pitch shift in semitones, −12 to 12.",
        539:"Remove quiet blocks below the given amplitude, default 0.01.",
        541:"Reverse the audio, preserving channel order.",
        552:"Render a waveform PNG."
    ]
    static func run(_ n:Int,_ file:URL,_ files:[URL],_ option:String,_ target:URL)throws->URL {
        let bad=AppError.input("Choose valid audio and a value in the specified range.")
        let first=try AVAudioFile(forReading:file)
        let fmt=first.processingFormat
        let channels=Int(fmt.channelCount)
        guard (1...2).contains(channels),first.length>0 else {throw bad}
        let values=option.split(separator:" ").compactMap{Double($0)}
        let amount=values.first ?? (n==539 ? 0.01 : n==537 ? 2 : 1)
        guard amount.isFinite,abs(amount)<=100 else {throw bad}
        let fadeOut=values.dropFirst().first ?? amount
        if n==519 && (!(0...100).contains(fadeOut) || amount<0) {throw bad}
        if n==522 || n==552 {return try plot(n,first,target)}
        let output=target.appendingPathExtension("wav")
        if [526,528,537].contains(n) {
            guard n==537 ? abs(amount)<=12 : (0.25...4).contains(amount) else {throw bad}
            let engine=AVAudioEngine(),player=AVAudioPlayerNode()
            let effect:AVAudioUnit
            if n==526 {let unit=AVAudioUnitVarispeed();unit.rate=Float(amount);effect=unit}
            else {
                let unit=AVAudioUnitTimePitch()
                if n==537 {unit.pitch=Float(amount*100)} else {unit.rate=Float(amount)}
                effect=unit
            }
            engine.attach(player);engine.attach(effect)
            engine.connect(player,to:effect,format:fmt)
            engine.connect(effect,to:engine.mainMixerNode,format:fmt)
            try engine.enableManualRenderingMode(.offline,format:fmt,maximumFrameCount:4096)
            let writer=try AVAudioFile(forWriting:output,settings:fmt.settings)
            guard let buffer=AVAudioPCMBuffer(pcmFormat:fmt,frameCapacity:4096) else {throw bad}
            player.scheduleFile(first,at:nil)
            try engine.start();player.play()
            defer {player.stop();engine.stop()}
            let end=Int64(Double(first.length)/(n==537 ? 1 : amount))
            var stalls=0
            while engine.manualRenderingSampleTime<end {
                try Task.checkCancellation()
                let requested=AVAudioFrameCount(min(4096,end-engine.manualRenderingSampleTime))
                let status=try engine.renderOffline(requested,to:buffer)
                if status == .success && buffer.frameLength>0 {try writer.write(from:buffer);stalls=0}
                else {stalls+=1;if stalls>8 {throw bad}}
            }
            return output
        }
        let writer=try AVAudioFile(forWriting:output,settings:fmt.settings)
        guard let buffer=AVAudioPCMBuffer(pcmFormat:fmt,frameCapacity:4096),let planes=buffer.floatChannelData else {throw bad}
        var written:Int64=0
        for url in (n==521 ? files:[file]) {
            let reader=try AVAudioFile(forReading:url)
            guard reader.processingFormat==fmt else {throw bad}
            var position:Int64=0
            let frames=reader.length
            while position<frames {
                try Task.checkCancellation()
                let count=min(frames-position,n==539 ? 512 : 4096)
                if n==541 {reader.framePosition=frames-position-count}
                try reader.read(into:buffer,frameCount:AVAudioFrameCount(count))
                let actual=Int(buffer.frameLength)
                guard actual>0 else {throw bad}
                var peak:Float=0
                for channel in 0..<channels {
                    let samples=planes[channel]
                    if n==541 {var block=UnsafeMutableBufferPointer(start:samples,count:actual);block.reverse()}
                    if n==521 || n==541 {continue}
                    for i in 0..<actual {
                        let p=position+Int64(i)
                        if n==519 {
                            let start=amount==0 ? 1:Double(p)/(amount*fmt.sampleRate)
                            let end=fadeOut==0 ? 1:Double(frames-p-1)/(fadeOut*fmt.sampleRate)
                            samples[i] *= Float(min(1,start,end))
                        }
                        if n==527 {samples[i]=min(1,max(-1,samples[i]*Float(amount)))}
                        peak=max(peak,abs(samples[i]))
                    }
                }
                if n != 539 || peak>Float(amount) {try writer.write(from:buffer);written+=Int64(actual)}
                position+=Int64(actual)
            }
        }
        guard written>0 else {throw bad}
        return output
    }
    static func plot(_ n:Int,_ reader:AVAudioFile,_ target:URL)throws->URL {
        let c=try PictureTools.canvas(1200,480),fmt=reader.processingFormat
        c.setFillColor(CGColor(gray:0.05,alpha:1));c.fill(CGRect(x:0,y:0,width:1200,height:480))
        guard let buffer=AVAudioPCMBuffer(pcmFormat:fmt,frameCapacity:1024),let samples=buffer.floatChannelData?[0] else {throw AppError.input("Unreadable samples.")}
        let end=n==522 ? min(reader.length,Int64(fmt.sampleRate*30)) : reader.length
        for x in 0..<1200 {
            try Task.checkCancellation()
            reader.framePosition=end*Int64(x)/1200
            try reader.read(into:buffer,frameCount:AVAudioFrameCount(min(1024,end-reader.framePosition)))
            let len=Int(buffer.frameLength)
            if n==552 {
                var peak:Float=0
                for i in 0..<len {peak=max(peak,abs(samples[i]))}
                let height=CGFloat(peak)*230
                c.setFillColor(CGColor(red:1,green:0.66,blue:0.3,alpha:1))
                c.fill(CGRect(x:CGFloat(x),y:240-height,width:1,height:2*height+1))
            } else {
                for bin in 0..<120 {
                    let f=2*cos(2*Double.pi*Double(bin)*min(8000,fmt.sampleRate/2)/120/fmt.sampleRate)
                    var u=0.0,v=0.0
                    for i in 0..<len {let q=Double(samples[i])+f*u-v;v=u;u=q}
                    let strength=min(1,log10(1+max(0,u*u+v*v-f*u*v))/5)
                    c.setFillColor(CGColor(red:strength,green:strength*strength,blue:0.17,alpha:1))
                    c.fill(CGRect(x:x,y:bin*4,width:1,height:4))
                }
            }
        }
        guard let image=c.makeImage() else {throw AppError.engine("Plot failed.")}
        let result=target.appendingPathExtension("png")
        try ImageEngine.write(image,to:result,format:"png",quality:1);return result
    }
    static func tone(_ n:Int,_ text:String,_ url:URL)throws {
        let values=text.split(whereSeparator:{$0.isWhitespace}).compactMap{Double($0)}.filter{$0.isFinite && $0>0 && $0<=20000}
        let rate=44100.0
        let keys=Array("123A456B789C*0#D")
        let sequence=text.uppercased().compactMap{keys.firstIndex(of:$0)}
        if n==532 && (sequence.isEmpty || sequence.count>120) {throw AppError.input("Enter up to 120 keypad digits.")}
        let duration=n==532 ? Double(sequence.count)*0.3 : min(60,values.count>2 ? values[2]:5)
        let length=Int(duration*rate)
        guard let fmt=AVAudioFormat(standardFormatWithSampleRate:rate,channels:2),let buffer=AVAudioPCMBuffer(pcmFormat:fmt,frameCapacity:4096),let data=buffer.floatChannelData else {throw AppError.engine("Audio buffer failed.")}
        let writer=try AVAudioFile(forWriting:url,settings:fmt.settings)
        let freq=values.first ?? 440,second=values.count>1 ? values[1] : (n==525 ? freq+6:1800)
        var previous=0.0
        for start in stride(from:0,to:length,by:4096) {
            try Task.checkCancellation()
            let count=min(4096,length-start)
            buffer.frameLength=AVAudioFrameCount(count)
            for i in 0..<count {
                let t=Double(start+i)/rate,k=2*Double.pi*t
                var a=sin(freq*k),b=a
                if n==525 {b=sin(second*k)}
                if n==534 {a=sin((freq+(second-freq)*t/(2*duration))*k);b=a}
                if n==469 {
                    let x=Double.random(in:-1...1)
                    let coeff=text.lowercased()=="brown" ? 0.98 : text.lowercased()=="pink" ? 0.7 : 0
                    previous=previous*coeff+x*(1-coeff);a=previous;b=a
                }
                if n==532 {
                    let key=sequence[min(sequence.count-1,Int(t/0.3))]
                    let low=[697.0,770,852,941][key/4],high=[1209.0,1336,1477,1633][key%4]
                    a=t.truncatingRemainder(dividingBy:0.3)<0.22 ? (sin(low*k)+sin(high*k))/2 : 0;b=a
                }
                data[0][i]=Float(a*0.18);data[1][i]=Float(b*0.18)
            }
            try writer.write(from:buffer)
        }
    }
}
