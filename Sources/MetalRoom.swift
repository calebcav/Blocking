import Foundation
import Metal

enum MotionMode:String,CaseIterable,Sendable {
    case automatic="Automatic",cpu="CPU · 464 px",sharp="CPU · 928 px",metal="Metal · 928 px"
    var edge:Double {self == .cpu ? 464:928}
}

struct GPUFrame {
    let rgba:[UInt8]
    let owners:[Int32]
}

enum GPUError:LocalizedError {
    case unavailable,missingShader,failed(String)
    var errorDescription:String? {
        switch self {
        case .unavailable:return "No Metal device available."
        case .missingShader:return "The room shader is missing."
        case .failed(let message):return message
        }
    }
}

// The pipeline and command queue are immutable. Each call owns its buffers.
final class MetalRoom:@unchecked Sendable {
    static let shared=Result {try MetalRoom(url:Bundle.main.url(forResource:"Room",withExtension:"metal"))}
    private let device:MTLDevice,queue:MTLCommandQueue,pipeline:MTLComputePipelineState
    var name:String {device.name}
    init(url:URL?) throws {
        guard let device=MTLCreateSystemDefaultDevice(),let queue=device.makeCommandQueue() else {throw GPUError.unavailable}
        guard let url else {throw GPUError.missingShader}
        let source=try String(contentsOf:url,encoding:.utf8)
        let library=try device.makeLibrary(source:source,options:nil)
        guard let function=library.makeFunction(name:"blockingPreview") else {throw GPUError.missingShader}
        self.device=device;self.queue=queue
        pipeline=try device.makeComputePipelineState(function:function)
    }
    func draw(_ input:RoomInput,readOwners:Bool=false)throws->GPUFrame {
        try autoreleasepool {
            let w=input.width,h=input.height
            let failed=GPUError.failed("Could not allocate Metal preview buffers.")
            guard w>0,h>0,w<=4096,h<=4096,input.count>0,
                  let scene=blockingMakeScene(input.args,input.rows,input.count,Int32(w),Int32(h)) else {throw failed}
            defer {blockingFreeScene(scene)}
            var buffers=[MTLBuffer]()
            for index in 0..<7 {
                var bytes:Int32=0
                let src=blockingSceneBuffer(scene,Int32(index),&bytes)
                let buffer:MTLBuffer?
                if let src,bytes>0 {
                    buffer=device.makeBuffer(bytes:src,length:Int(bytes),options:.storageModeShared)
                } else {
                    // Unused arrays still need a valid binding.
                    buffer=device.makeBuffer(length:128,options:.storageModeShared)
                }
                guard let buffer else {throw failed}
                buffers.append(buffer)
            }
            guard let pixels=device.makeBuffer(length:w*h*4,options:.storageModeShared),
                  let ids=device.makeBuffer(length:w*h*4,options:.storageModeShared),
                  let command=queue.makeCommandBuffer(),let encoder=command.makeComputeCommandEncoder() else {throw failed}
            encoder.setComputePipelineState(pipeline)
            for (index,buffer) in (buffers+[pixels,ids]).enumerated() {encoder.setBuffer(buffer,offset:0,index:index)}
            let x=pipeline.threadExecutionWidth
            let y=max(1,min(8,pipeline.maxTotalThreadsPerThreadgroup/x))
            encoder.dispatchThreadgroups(MTLSize(width:(w+x-1)/x,height:(h+y-1)/y,depth:1),
                                         threadsPerThreadgroup:MTLSize(width:x,height:y,depth:1))
            encoder.endEncoding()
            command.commit()
            command.waitUntilCompleted()
            guard command.status == .completed else {
                throw GPUError.failed(command.error?.localizedDescription ?? "Metal did not complete a frame.")
            }
            let owners=ids.contents().assumingMemoryBound(to:Int32.self)
            let colors=pixels.contents().assumingMemoryBound(to:UInt8.self)
            blockingOutline(Int32(input.selected),Int32(w),Int32(h),owners,colors)
            return GPUFrame(rgba:Array(UnsafeBufferPointer(start:colors,count:w*h*4)),
                            owners:readOwners ? Array(UnsafeBufferPointer(start:owners,count:w*h)):[])
        }
    }
}

struct FrameTimes:Sendable {
    let median:Double,p95:Double
    init(_ values:[Double]){
        let sorted=values.sorted(),n=values.count
        median=(sorted[n/2]+sorted[(n-1)/2])/2
        p95=sorted[Int(ceil(Double(n)*0.95))-1]
    }
    var summary:String {String(format:"%.2f  /  %.2f ms",median,p95)}
}

struct RenderReport:Sendable {
    var baseline:FrameTimes?,cpu:FrameTimes?,gpuBase:FrameTimes?,gpu:FrameTimes?
    var sharpMS:Double?
    var gpuName:String?,note:String?
    var compared=0,picks=0,misses=0,maxChannelDelta=0
    var maxMean=0.0,maxSilhouette=0.0,maxOutliers=0.0
    var matches:Bool {
        compared>=7 && picks>0 && misses==0 && maxMean<1.0 && maxSilhouette<0.002 && maxOutliers<0.006
    }
    var metalReady:Bool {gpu != nil && matches && note==nil}
    var recommended:MotionMode {
        guard let cpu else {return .cpu}
        if metalReady,let gpu,gpu.p95<=16.7,(gpu.median<cpu.median || cpu.p95>16.7) {return .metal}
        return cpu.p95<=16.7 ? .sharp:.cpu
    }
    func resolve(_ mode:MotionMode)->MotionMode {
        if mode == .automatic {return recommended}
        if mode == .metal && !metalReady {return .cpu}
        return mode
    }
    var comparison:String {
        String(format:"%d views · %d/%d picks · %.3f mean byte error · %.3f%% silhouette mismatch",compared,picks-misses,picks,maxMean,maxSilhouette*100)
    }
    var summary:String {
        var lines=["Blocking · Example apartment · 24 frames · median / 95th percentile",
                   "CPU 464 px    "+(baseline?.summary ?? "—"),"CPU 928 px    "+(cpu?.summary ?? "—")]
        if let sharpMS {lines.append(String(format:"CPU sharp    %.1f ms",sharpMS))}
        if let gpuName {lines.append(gpuName)}
        if compared>0 {
            lines.append(comparison)
            lines.append(String(format:"Maximum channel difference %d · %.3f%% outliers",maxChannelDelta,maxOutliers*100))
        }
        if let gpuBase,let gpu {
            lines.append("Metal 464 px    "+gpuBase.summary)
            lines.append("Metal 928 px    "+gpu.summary)
        }
        if let note {lines.append(note)}
        lines.append("Automatic choice    "+recommended.rawValue)
        return lines.joined(separator:"\n")
    }
    static func now()->Double {ProcessInfo.processInfo.systemUptime*1000}
    // Include geometry, uploads, readback, outlines and CGImage creation. UI
    // scheduling and presentation are outside these wall-clock measurements.
    static func measure(_ s:Setup,edge:Double,gpu:MetalRoom?)throws->FrameTimes {
        var times=[Double]()
        for i in -2..<24 {
            try Task.checkCancellation()
            let start=now()
            let view=RoomView(s,Orbit(yaw:Double(i)*15+6,elevation:36,lit:i%2 != 0),CGSize(width:960,height:640))
            let input=s.roomInput(view,selection:s.actor.id,resolution:edge/960)
            let pixels=try gpu?.draw(input).rgba ?? input.cpu(1)
            let image=s.makeImage(pixels,input.width,input.height)
            let elapsed=withExtendedLifetime(image){now()-start}
            if i>=0 {times.append(elapsed)}
        }
        return FrameTimes(times)
    }
    mutating func check(_ s:Setup,orbit:Orbit,draw:(RoomInput)throws->GPUFrame)throws {
        let view=RoomView(s,orbit,CGSize(width:464,height:310))
        let input=s.roomInput(view,selection:s.actor.id,resolution:1)
        let cpu=input.cpu(1),metal=try draw(input)
        let n=input.width*input.height
        var sum=0,silhouette=0,outliers=0
        for i in 0..<n {
            let k=i*4
            if cpu[k+3] != metal.rgba[k+3] {silhouette+=1}
            var biggest=0
            for c in k..<(k+3){
                let delta=abs(Int(cpu[c])-Int(metal.rgba[c]))
                sum+=delta;biggest=max(biggest,delta)
            }
            maxChannelDelta=max(maxChannelDelta,biggest)
            if biggest>16 {outliers+=1}
        }
        maxMean=max(maxMean,Double(sum)/Double(n*3))
        maxSilhouette=max(maxSilhouette,Double(silhouette)/Double(n))
        maxOutliers=max(maxOutliers,Double(outliers)/Double(n))
        // Only sample points well inside each projected object, avoiding
        // ambiguous ownership at a one-pixel seam.
        var seen=Set<Int32>()
        for y in stride(from:2,to:input.height-2,by:3) {
            for x in stride(from:2,to:input.width-2,by:3) {
                let i=y*input.width+x,owner=metal.owners[i]
                guard owner>=0,!seen.contains(owner),
                      [i-1,i+1,i-input.width,i+input.width].allSatisfy({metal.owners[$0]==owner}) else {continue}
                let ray=view.rayOrigin(CGPoint(x:Double(x)+0.5,y:Double(y)+0.5))
                let picked=blockingPick(ray.map{Float($0)},input.rows,input.count)
                if picked != owner {misses+=1}
                picks+=1;seen.insert(owner)
            }
        }
        if seen.isEmpty {throw GPUError.failed("Metal produced no selectable objects in a reference view.")}
        compared+=1
    }
    mutating func validate(_ s:Setup,draw:(RoomInput)throws->GPUFrame)throws {
        for orbit in [Orbit(),Orbit(yaw:137,elevation:55),Orbit(yaw:-61,elevation:28,walls:false),
                      Orbit(lit:true),Orbit(yaw:-123,elevation:45,lit:true)] {
            try Task.checkCancellation()
            try check(s,orbit:orbit,draw:draw)
        }
        // Existing projects can have decorative-only lamps. Include
        // a real lit panel and lamp in the comparison as well.
        var practical=s
        practical.items.append(practical.placed(.wallTV,at:P(0,4.5),snap:false))
        _=practical.addKey()
        practical.items.append(Item(.lamp,s.actor.p.x+2,s.actor.p.z+1))
        try check(practical,orbit:Orbit(yaw:55,elevation:36,lit:true),draw:draw)
        // Exercise the same secondary lighting buffers on GPU-equipped Macs.
        var lab=Setup()
        lab.environment.bounce=68
        lab.environment.sun.enabled=true
        lab.environment.sun.minute=18*60+45
        lab.environment.fog=8
        lab.items[1].fixture.loss=1
        for i in lab.items.indices where lab.items[i].kind == .window {
            lab.items[i].treatment = .blinds
            lab.environment.sun.planBearing=(lab.environment.sun.position.azimuth+lab.mountedWindow(lab.items[i]).yaw+360).truncatingRemainder(dividingBy:360)
        }
        lab.items.append(Item(.reflector,11,6,90))
        try check(lab,orbit:Orbit(yaw:27,elevation:36,lit:true),draw:draw)
    }
    static func run(url:URL?,gpu:Result<MetalRoom,Error>)->RenderReport {
        var report=RenderReport()
        do {
            guard let url else {throw CocoaError(.fileNoSuchFile)}
            let s=try Project.read(Data(contentsOf:url)).live
            report.baseline=try measure(s,edge:464,gpu:nil)
            report.cpu=try measure(s,edge:928,gpu:nil)
            let view=RoomView(s,Orbit(yaw:36,elevation:36),CGSize(width:960,height:640))
            let t=now()
            _=s.dollhouse(view,selection:nil,resolution:1350/960.0,samples:12)
            report.sharpMS=now()-t
            let device=try gpu.get()
            report.gpuName=device.name
            try report.validate(s){try device.draw($0,readOwners:true)}
            guard report.matches else {report.note="Metal differed from the CPU reference. CPU rendering is active.";return report}
            report.gpuBase=try measure(s,edge:464,gpu:device)
            report.gpu=try measure(s,edge:928,gpu:device)
        } catch {report.note=error.localizedDescription}
        return report
    }
}
