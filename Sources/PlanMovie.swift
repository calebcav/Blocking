import Foundation
import AVFoundation

// Feed compressed frames to QuickTime. A static board needs a single sample
// for its entire hold. Camera moves use the same sampler as the player.
enum PlanMovie {
    static let width=960,height=540,fps=24
    private static func sample(_ scene:Setup,start:Int64,length:Int64,moving:Bool,format:CMVideoFormatDescription)throws->CMSampleBuffer {
        let size=CGSize(width:width,height:height)
        let rect=scene.framing.ratio.fit(size)
        guard let ctx=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:0,
                                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)
        else {throw CocoaError(.fileWriteUnknown)}
        ctx.setFillColor(gray:0,alpha:1)
        ctx.fill(CGRect(origin:.zero,size:size))
        ctx.draw(scene.render(width:Int(max(rect.width,rect.height).rounded()),samples:moving ? 1:3),in:rect)
        guard let image=ctx.makeImage() else {throw CocoaError(.fileWriteUnknown)}
        let jpeg=try encodeJPEG(image)
        var block:CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator:nil,memoryBlock:nil,blockLength:jpeg.count,
            blockAllocator:kCFAllocatorDefault,customBlockSource:nil,offsetToData:0,dataLength:jpeg.count,
            flags:0,blockBufferOut:&block)==noErr,let block else {throw CocoaError(.fileWriteUnknown)}
        let status=jpeg.withUnsafeBytes{CMBlockBufferReplaceDataBytes(with:$0.baseAddress!,blockBuffer:block,
                                                                     offsetIntoDestination:0,dataLength:jpeg.count)}
        var output:CMSampleBuffer?,count=jpeg.count
        var timing=CMSampleTimingInfo(duration:CMTime(value:length,timescale:600),
                                      presentationTimeStamp:CMTime(value:start,timescale:600),decodeTimeStamp:.invalid)
        guard status==noErr,CMSampleBufferCreateReady(allocator:nil,dataBuffer:block,formatDescription:format,
            sampleCount:1,sampleTimingEntryCount:1,sampleTimingArray:&timing,sampleSizeEntryCount:1,
            sampleSizeArray:&count,sampleBufferOut:&output)==noErr,let output else {throw CocoaError(.fileWriteUnknown)}
        return output
    }

    static func write(_ sequence:ShotSequence,to url:URL,progress:(Double)->Void) async throws {
        guard sequence.duration>0 else {throw CocoaError(.fileWriteUnknown)}
        var desc:CMVideoFormatDescription?
        guard CMVideoFormatDescriptionCreate(allocator:nil,codecType:kCMVideoCodecType_JPEG,width:Int32(width),
            height:Int32(height),extensions:nil,formatDescriptionOut:&desc)==noErr,let desc else {throw CocoaError(.fileWriteUnknown)}
        let writer=try AVAssetWriter(outputURL:url,fileType:.mov)
        let input=AVAssetWriterInput(mediaType:.video,outputSettings:nil,sourceFormatHint:desc)
        input.mediaTimeScale=600
        guard writer.canAdd(input) else {throw CocoaError(.fileWriteUnknown)}
        let append:(CMSampleBuffer) async throws->Void
        let finish:()->Void
        if #available(macOS 26.0, *) {
            let receiver=writer.inputReceiver(for:input)
            try writer.start()
            append={try await receiver.append(CMReadySampleBuffer(unsafeBuffer:$0))}
            finish={receiver.finish()}
        } else {
            writer.add(input)
            guard writer.startWriting() else {throw writer.error ?? CocoaError(.fileWriteUnknown)}
            append={frame in
                while !input.isReadyForMoreMediaData {
                    guard writer.status == .writing else {throw writer.error ?? CocoaError(.fileWriteUnknown)}
                    try await Task.sleep(for:.milliseconds(10))
                }
                guard input.append(frame) else {throw writer.error ?? CocoaError(.fileWriteUnknown)}
            }
            finish={input.markAsFinished()}
        }
        writer.startSession(atSourceTime:.zero)
        defer {if writer.status == .writing {writer.cancelWriting()}}
        for clip in sequence.clips {
            let count=clip.shot.moving ? max(2,Int((clip.shot.seconds*Double(fps)).rounded())):1
            let start=Int64((clip.start*600).rounded()),ticks=Int64((clip.end*600).rounded())-start
            for i in 0..<count {
                try Task.checkCancellation()
                let offset=ticks*Int64(i)/Int64(count),next=ticks*Int64(i+1)/Int64(count)
                let frame=try autoreleasepool {
                    let scene=clip.shot.sample(Double(i)/Double(count))
                    return try sample(scene,start:start+offset,length:next-offset,moving:clip.shot.moving,format:desc)
                }
                try await append(frame)
                progress(Double(start+next)/(600*sequence.duration))
            }
        }
        finish()
        writer.endSession(atSourceTime:CMTime(value:Int64((sequence.duration*600).rounded()),timescale:600))
        await writer.finishWriting()
        guard writer.status == .completed else {throw writer.error ?? CocoaError(.fileWriteUnknown)}
    }
}
